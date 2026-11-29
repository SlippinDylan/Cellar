import SwiftUI

struct AppRootView: View {
    @FocusedValue(\.discoverToolbar) private var discoverToolbar
    @FocusedValue(\.libraryTabs) private var libraryTabs
    @StateObject private var uninstall: LibraryUninstallModel
    @StateObject private var libraryUpdates: PackageUpdatesModel
    @StateObject private var discoverSearch: DiscoverSearchModel
    @StateObject private var discoverInstallation: DiscoverInstallationModel
    @StateObject private var discoverUpdates: PackageUpdatesModel
    @State private var parentWindowHeight: CGFloat?
    @ObservedObject var model: AppModel
    @ObservedObject private var operationStore: OperationStore
    private let updateController: ApplicationUpdateController
    @FocusState private var focusedSidebarDestination: AppDestination?
    @State private var libraryQuery = ""
    @State private var librarySearchFocusRequest: UUID?
    @State private var discoverScope = DiscoverSearchScope.all
    @State private var discoverQuery = ""
    @StateObject private var maintenanceToolbar = MaintenanceToolbarState()

    init(model: AppModel, updateController: ApplicationUpdateController) {
        self.init(model: model, updateController: updateController, uninstall: LibraryUninstallModel(model: model))
    }

    init(model: AppModel, updateController: ApplicationUpdateController, uninstall: LibraryUninstallModel) {
        self.model = model
        _uninstall = StateObject(wrappedValue: uninstall)
        _libraryUpdates = StateObject(wrappedValue: PackageUpdatesModel(model: model))
        _discoverSearch = StateObject(wrappedValue: DiscoverSearchModel(dependencies: .live(service: model.service), operationStore: model.operationStore))
        _discoverInstallation = StateObject(wrappedValue: DiscoverInstallationModel(model: model))
        _discoverUpdates = StateObject(wrappedValue: PackageUpdatesModel(model: model))
        self.updateController = updateController
        operationStore = model.operationStore
    }

    var body: some View {
        NavigationSplitView {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(AppDestination.primaryDestinations) { destination in
                        sidebarRow(destination)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
            }
            .safeAreaBar(edge: .bottom, alignment: .leading, spacing: 0) {
                VStack(spacing: 2) {
                    ForEach(AppDestination.bottomDestinations) { destination in
                        sidebarRow(destination)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
        } detail: {
            destinationContent
                .buttonStyle(.glass)
                .navigationTitle(model.selectedDestination.title)
                .toolbar {
                    if model.selectedDestination == .home || model.selectedDestination == .maintenance {
                        ToolbarItem(id: "page-title", placement: .navigation) {
                            Text(model.selectedDestination.title)
                                .font(AppLayout.pageTitleFont)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.leading, 12)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                    if model.selectedDestination == .environment {
                        if let subpage = model.maintenanceSubpage {
                            ToolbarItem(id: "maintenance-back", placement: .navigation) {
                                HStack(spacing: 10) {
                                    ToolbarBackButton {
                                        model.maintenanceSubpage = nil
                                    }
                                    .disabled(model.isBusy)
                                    ToolbarTitleStack(subpage.title, subtitle: maintenanceSubpageSubtitle)
                                        .accessibilityAddTraits(.isHeader)
                                }
                                .padding(.leading, 8)
                            }
                            .sharedBackgroundVisibility(.hidden)
                        } else {
                            ToolbarItem(id: "page-title", placement: .navigation) {
                                Text(model.selectedDestination.title)
                                    .font(AppLayout.pageTitleFont)
                                    .accessibilityAddTraits(.isHeader)
                                    .padding(.leading, 12)
                            }
                            .sharedBackgroundVisibility(.hidden)
                        }
                    }
                    if model.selectedDestination == .settings {
                        ToolbarItem(id: "settings-categories", placement: .navigation) {
                            ToolbarCategoryPicker(selection: $model.selectedSettingsCategory,
                                                  label: LocalizedStringResource("Settings"), title: { $0.title })
                        }
                    }
                    if model.selectedDestination == .library, let libraryTabs {
                        ToolbarItem(id: "library-tabs", placement: .navigation) {
                            CatalogToolbarScopeTabs(actions: libraryTabs)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                    if model.selectedDestination == .discover, let discoverToolbar {
                        ToolbarItem(id: "discover-scopes", placement: .navigation) {
                            DiscoverToolbarScopes(selection: discoverToolbar.scope)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                    if model.selectedDestination == .discover, let discoverToolbar {
                        ToolbarItem(id: "discover-search", placement: .primaryAction) {
                            toolbarSearchField(
                                text: discoverToolbar.query,
                                focusRequest: discoverToolbar.focusRequest,
                                prompt: LocalizedStringResource("Search Software"),
                                onSubmit: discoverToolbar.submit
                            )
                        }
                        .sharedBackgroundVisibility(.hidden)
                        ToolbarSpacer(.fixed, placement: .primaryAction)
                    }
                    if model.selectedDestination == .library {
                        ToolbarItem(id: "library-actions-search", placement: .primaryAction) {
                            HStack(spacing: 8) {
                                toolbarSearchField(
                                    text: $libraryQuery,
                                    focusRequest: librarySearchFocusRequest,
                                    prompt: LocalizedStringResource("Search Installed Software")
                                )
                                RefreshToolbarButton(model: model)
                                    .frame(width: 36, height: 36)
                                    .glassEffect(.regular, in: Circle())
                                    .overlay { refreshSpinnerOverlay }
                            }
                        }
                        .sharedBackgroundVisibility(.hidden)
                    } else if model.selectedDestination == .discover, let discoverToolbar {
                        ToolbarItem(id: "discover-actions", placement: .primaryAction) {
                            ControlGroup {
                                Button {
                                    discoverToolbar.openBatchInstall()
                                } label: {
                                    Label("Batch Install", systemImage: "square.stack.3d.up")
                                        .labelStyle(.iconOnly)
                                }
                                .help("Batch Install")
                                .disabled(!discoverToolbar.canBatchInstall)

                                RefreshToolbarButton(model: model)
                            }
                            .controlGroupStyle(.navigation)
                            .overlay(alignment: .trailing) { refreshSpinnerOverlay }
                        }
                    } else if model.selectedDestination == .environment, let subpage = model.maintenanceSubpage {
                        switch subpage {
                        case .homebrewTaps:
                            ToolbarItem(id: "maintenance-taps-actions", placement: .primaryAction) {
                                ControlGroup {
                                    Button {
                                        maintenanceToolbar.addTapAction?()
                                    } label: {
                                        Label("Add Tap", systemImage: "plus")
                                            .labelStyle(.iconOnly)
                                    }
                                    .help("Add Tap")
                                    .disabled(!canMutateTapsInToolbar)

                                    RefreshToolbarButton(
                                        model: model,
                                        help: model.homebrew?.isInstalled == true
                                            ? LocalizedStringResource("Update Homebrew Metadata")
                                            : LocalizedStringResource("Refresh Local Environment (⌘R)")
                                    ) {
                                        if model.homebrew?.isInstalled == true {
                                            await model.performHomebrewMetadataUpdate()
                                        } else {
                                            await model.performShellAction(.refresh)
                                        }
                                    }
                                }
                                .controlGroupStyle(.navigation)
                                .overlay(alignment: .trailing) { refreshSpinnerOverlay }
                            }
                        case .terminalThemes:
                            if model.shell?.ohMyZshInstalled == true {
                                ToolbarItem(id: "maintenance-themes-search", placement: .primaryAction) {
                                    toolbarSearchField(
                                        text: $maintenanceToolbar.themeSearchText,
                                        focusRequest: nil,
                                        prompt: LocalizedStringResource("Search Themes")
                                    )
                                }
                                .sharedBackgroundVisibility(.hidden)
                                ToolbarSpacer(.fixed, placement: .primaryAction)
                            }
                            defaultRefreshToolbarItem
                        case .terminalPlugins:
                            if model.shell?.ohMyZshInstalled == true {
                                ToolbarItem(id: "maintenance-plugins-search", placement: .primaryAction) {
                                    toolbarSearchField(
                                        text: $maintenanceToolbar.pluginSearchText,
                                        focusRequest: nil,
                                        prompt: LocalizedStringResource("Search Plugins")
                                    )
                                }
                                .sharedBackgroundVisibility(.hidden)
                                ToolbarSpacer(.fixed, placement: .primaryAction)
                                ToolbarItem(id: "maintenance-plugins-actions", placement: .primaryAction) {
                                    ControlGroup {
                                        Button {
                                            maintenanceToolbar.installPluginAction?()
                                        } label: {
                                            Label("Install from GitHub", systemImage: "plus")
                                                .labelStyle(.iconOnly)
                                        }
                                        .help("Install from GitHub")
                                        .disabled(model.isBusy || maintenanceToolbar.installPluginAction == nil)

                                        if maintenanceToolbar.pluginsHasChanges {
                                            Button {
                                                maintenanceToolbar.applyPluginsAction?()
                                            } label: {
                                                Label("Apply", systemImage: "checkmark")
                                                    .labelStyle(.iconOnly)
                                            }
                                            .help("Apply")
                                            .disabled(model.isBusy || maintenanceToolbar.applyPluginsAction == nil)
                                        }

                                        RefreshToolbarButton(model: model)
                                    }
                                    .controlGroupStyle(.navigation)
                                    .overlay(alignment: .trailing) { refreshSpinnerOverlay }
                                }
                            } else {
                                defaultRefreshToolbarItem
                            }
                        }
                    } else {
                        defaultRefreshToolbarItem
                    }

                }
                .toolbar(removing: .title)
        }
        .navigationSplitViewStyle(.prominentDetail)
        .windowDismissBehavior(operationStore.hasActiveOperations ? .disabled : .automatic)
        .background(LibraryWindowHeightReader { height in
            if parentWindowHeight != height { parentWindowHeight = height }
        })
        .sheet(isPresented: Binding(get: { uninstall.presentedItem != nil && parentWindowHeight != nil }, set: { if !$0 { uninstall.dismissConfirmation() } })) {
            if let parentWindowHeight {
                LibraryUninstallConfirmation(uninstall: uninstall, maximumHeight: parentWindowHeight * 0.7)
                    .onAppear { model.beginModalPresentation() }
                    .onDisappear { model.endModalPresentation() }
            }
        }
        .onChange(of: model.selectedDestination) { previous, current in
            if previous == .library && current != .library {
                libraryQuery = ""
                librarySearchFocusRequest = nil
            }
            if previous == .environment && current != .environment {
                model.maintenanceSubpage = nil
                maintenanceToolbar.reset()
            }
        }
        .onChange(of: model.maintenanceSubpage) { _, current in
            if current != nil {
                maintenanceToolbar.resetSearch()
            }
        }
        .onChange(of: model.discoverContext) { _, context in
            if discoverSearch.resultContext != nil, discoverSearch.resultContext?.npm != context.npm {
                discoverSearch.invalidate()
            }
        }
        .task(id: model.refreshedAt == nil) {
            guard model.refreshedAt == nil && !model.isRefreshing else { return }
            await model.refreshOnLaunch()
        }
        .alert("Operation in Progress", isPresented: Binding(
            get: { operationStore.terminationBlockedNotice },
            set: { if !$0 { operationStore.dismissTerminationBlockedNotice() } }
        )) {
            Button("Got It", role: .cancel) {
                operationStore.dismissTerminationBlockedNotice()
            }
        } message: {
            Text("Wait for the current task to finish before quitting Cellar.")
        }
        .alert("Operation Failed", isPresented: Binding(
            get: { globalFailureAlertMessage != nil },
            set: { if !$0 { dismissGlobalFailureAlert() } }
        )) {
            Button("Got It", role: .cancel) { dismissGlobalFailureAlert() }
        } message: {
            Text(verbatim: globalFailureAlertMessage ?? "")
        }
    }

    private var globalFailureAlertMessage: String? {
        var errors: [String] = []
        if uninstall.presentedItem == nil, let error = uninstall.error {
            if let reason = uninstall.failureReason {
                errors.append("\(String(localized: error.libraryMessage))\n\(String(localized: reason.message))")
            } else {
                errors.append(String(localized: error.libraryMessage))
            }
        }
        if !errors.isEmpty || (!model.isBusy && model.activeModalCount == 0) {
            if let message = model.queuedBatchFailureMessage { errors.append(message) }
        }
        if !model.isBusy,
           model.activeModalCount == 0,
           model.nodePlan == nil,
           model.homebrewPlan == nil,
           model.shellPlan == nil,
           model.terminalConfigurationPlan == nil,
           model.selectedDestination != .home {
            errors += [model.nodeOperationError, model.homebrewOperationError, model.shellOperationError].compactMap { $0 }
        }
        errors.removeAll { $0.isEmpty }
        return errors.isEmpty ? nil : Array(Set(errors)).sorted().joined(separator: "\n")
    }

    private func dismissGlobalFailureAlert() {
        model.dismissQueuedBatchFailure()
        if uninstall.presentedItem == nil && uninstall.error != nil {
            uninstall.dismissError()
        }
        model.dismissNodeFeedback()
        model.dismissHomebrewFeedback()
        model.dismissShellFeedback()
    }

    private func toolbarSearchField(
        text: Binding<String>,
        focusRequest: UUID?,
        prompt: LocalizedStringResource,
        onSubmit: (() -> Void)? = nil
    ) -> some View {
        CatalogToolbarSearchField(text: text, focusRequest: focusRequest, prompt: prompt, onSubmit: onSubmit)
            .frame(minWidth: 130, idealWidth: 240, maxWidth: 320)
            .glassEffect(.regular, in: Capsule())
    }

    @ToolbarContentBuilder
    private var defaultRefreshToolbarItem: some ToolbarContent {
        if isRefreshActive {
            ToolbarItem(id: "refreshing-actions", placement: .primaryAction) {
                toolbarControlGroup
            }
        } else {
            ToolbarItem(id: "idle-actions", placement: .primaryAction) {
                toolbarControlGroup
            }
        }
    }

    @ViewBuilder
    private var refreshSpinnerOverlay: some View {
        if isRefreshActive {
            ProgressView()
                .controlSize(.small)
                .frame(width: 36, height: 36)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var toolbarControlGroup: some View {
        ControlGroup {
            RefreshToolbarButton(model: model)
        }
        .controlGroupStyle(.navigation)
        .overlay(alignment: .leading) { refreshSpinnerOverlay }
    }

    private var canMutateTapsInToolbar: Bool {
        model.homebrew?.isInstalled == true
            && !model.homebrewRefreshFailed
            && model.homebrew?.snapshot?.sectionErrors[.taps] == nil
            && !model.isBusy
            && maintenanceToolbar.addTapAction != nil
    }

    private var maintenanceSubpageSubtitle: String? {
        switch model.maintenanceSubpage {
        case .homebrewTaps:
            guard let snapshot = model.homebrew?.snapshot, snapshot.sectionErrors[.taps] == nil else { return nil }
            return String(localized: "\(snapshot.taps.count) Taps")
        case .terminalThemes:
            guard let shell = model.shell, shell.ohMyZshInstalled else { return nil }
            let currentThemeDisplay = shell.currentTheme.isEmpty ? "—" : shell.currentTheme
            return "\(String(localized: "Current Theme: \(currentThemeDisplay)")) · \(String(localized: "\(shell.availableThemes.count) Themes"))"
        case .terminalPlugins:
            guard let shell = model.shell, shell.ohMyZshInstalled else { return nil }
            return String(localized: "\(maintenanceToolbar.selectedPluginCount) Selected Plugins")
        case nil:
            return nil
        }
    }

    private var isRefreshActive: Bool {
        toolbarRefreshActive(model: model, operationStore: operationStore)
    }

    @ViewBuilder private var destinationContent: some View {
        switch model.selectedDestination {
        case .home:
            HomeView(model: model)
        case .library:
            LibraryView(model: model, uninstall: uninstall, updates: libraryUpdates,
                        query: $libraryQuery, searchFocusRequest: $librarySearchFocusRequest)
        case .discover:
            DiscoverView(
                model: model,
                uninstall: uninstall,
                search: discoverSearch,
                installation: discoverInstallation,
                updates: discoverUpdates,
                scope: $discoverScope,
                query: $discoverQuery
            )
        case .environment:
            EnvironmentView(model: model, toolbarState: maintenanceToolbar)
        case .maintenance:
            MaintenanceView(model: model)
        case .settings:
            SettingsView(model: model, relaunchController: .shared, updateController: updateController)
        }
    }

    func adjacentSidebarDestination(to destination: AppDestination, forward: Bool) -> AppDestination? {
        let destinations = forward ? AppDestination.allCases : AppDestination.allCases.reversed()
        return destinations.drop(while: { $0 != destination }).dropFirst().first
    }

    private func moveSidebarSelection(from destination: AppDestination, forward: Bool) -> KeyPress.Result {
        if let next = adjacentSidebarDestination(to: destination, forward: forward) {
            model.selectedDestination = next
            focusedSidebarDestination = next
        }
        return .handled
    }

    private func destinationLabel(_ destination: AppDestination) -> some View {
        HStack(spacing: 10) {
            Image(systemName: destination.systemImage)
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
            Text(destination.title)
                .foregroundStyle(.primary)
        }
    }

    private func sidebarRow(_ destination: AppDestination) -> some View {
        let isSelected = model.selectedDestination == destination

        return Button {
            model.selectedDestination = destination
            focusedSidebarDestination = destination
        } label: {
            destinationLabel(destination)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            isSelected ? Color.primary.opacity(0.1) : .clear,
            in: .rect(cornerRadius: 6)
        )
        .focusable()
        .focused($focusedSidebarDestination, equals: destination)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { moveSidebarSelection(from: destination, forward: false) }
        .onKeyPress(.downArrow) { moveSidebarSelection(from: destination, forward: true) }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

@MainActor
func toolbarRefreshActive(model: AppModel, operationStore: OperationStore) -> Bool {
    model.isRefreshing
        || model.homebrewUpdateState == .loading
        || model.nodeUpdateState == .loading
        || operationStore.currentOperation?.context.operation == .refresh
        || operationStore.currentOperation?.context.operation == .updateHomebrewMetadata
}

private struct RefreshToolbarButton: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var operationStore: OperationStore
    let help: LocalizedStringResource
    let action: (@MainActor () async -> Void)?

    init(
        model: AppModel,
        help: LocalizedStringResource = "Refresh Local Environment (⌘R)",
        action: (@MainActor () async -> Void)? = nil
    ) {
        self.model = model
        self.help = help
        self.action = action
        operationStore = model.operationStore
    }

    var body: some View {
        if isRefreshActive {
            Button {} label: {
                Color.clear.frame(width: 18, height: 18)
            }
            .accessibilityLabel("Refresh")
            .help(help)
            .disabled(true)
            .allowsHitTesting(false)
            .buttonStyle(.automatic)
        } else {
            Button {
                Task {
                    if let action {
                        await action()
                    } else {
                        await model.performShellAction(.refresh)
                    }
                }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
                    .labelStyle(.iconOnly)
            }
            .help(help)
            .disabled(model.isBusy)
            .buttonStyle(.automatic)
        }
    }

    private var isRefreshActive: Bool {
        toolbarRefreshActive(model: model, operationStore: operationStore)
    }
}
