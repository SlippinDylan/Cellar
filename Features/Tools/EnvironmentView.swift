import SwiftUI

private enum EnvironmentSheetTool: Identifiable, Equatable {
    case npmDefaultRegistry
    case npmScopeRegistry
    case nvm
    case setup(EnvironmentSetupAction)

    var id: String {
        switch self {
        case .npmDefaultRegistry: "npm-default-registry"
        case .npmScopeRegistry: "npm-scope-registry"
        case .nvm: "nvm"
        case .setup(let action): "setup-\(action.rawValue)"
        }
    }
}

struct ProviderSectionBlock<Cards: View>: View {
    let title: LocalizedStringResource
    let systemImage: String
    let tint: Color
    let statusItems: [String]
    @ViewBuilder let cards: Cards

    private let gridColumns = [
        GridItem(.adaptive(minimum: 250), spacing: AppLayout.cardSpacing, alignment: .top)
    ]

    init(
        title: LocalizedStringResource,
        systemImage: String,
        tint: Color,
        statusItems: [String],
        @ViewBuilder cards: () -> Cards
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.statusItems = statusItems
        self.cards = cards()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppLayout.cardSpacing) {
            DashboardSectionHeader(title, systemImage: systemImage, tint: tint) {
                SectionStatusLine(statusItems)
            }
            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: AppLayout.cardSpacing) {
                cards
            }
        }
    }
}

@MainActor
enum ProviderStatusSummary {
    static func homebrew(model: AppModel, dashboard: HomeDashboardModel) -> [String] {
        let version = model.homebrew?.version.map(HomeVersion.normalized)
        if model.homebrewRefreshFailed {
            return [version, String(localized: "Unavailable")].compactMap { $0 }
        }
        if model.homebrew?.isInstalled == true {
            var items: [String] = []
            if let version {
                items.append(version)
            }
            if let snapshot = model.homebrew?.snapshot {
                items.append(snapshot.sectionErrors[.taps] == nil
                    ? String(localized: "\(snapshot.taps.count) Taps") : String(localized: "Unavailable"))
            }
            return items
        }
        if dashboard.installerHandoffPending {
            return [String(localized: "Installer Opened")]
        }
        if model.refreshedAt == nil {
            return [String(localized: "Not Checked")]
        }
        if model.homebrew?.isInstalled == false {
            return [String(localized: "Not Installed")]
        }
        return ["—"]
    }

    static func node(model: AppModel) -> [String] {
        if !model.nodeRefreshFailed, let node = model.node {
            var items = [
                HomeVersion.normalized(node.summary.nodeVersion),
                "npm \(HomeVersion.normalized(node.summary.npmVersion))"
            ]
            if model.nvmInstalled == true {
                items.append(String(localized: "nvm Installed"))
            } else if model.nvmInstalled == false {
                items.append(String(localized: "nvm Not Installed"))
            }
            return items
        }
        var items: [String] = if model.nodeRefreshFailed {
            [String(localized: "Unavailable")]
        } else if model.refreshedAt == nil {
            [String(localized: "Not Checked")]
        } else {
            [String(localized: "Not Installed")]
        }
        if model.nvmInstalled == true {
            items.append(String(localized: "nvm Installed"))
        }
        return items
    }

    static func terminal(model: AppModel) -> [String] {
        if model.shellRefreshFailed {
            return [String(localized: "Unavailable")]
        }
        guard let shell = model.shell else {
            if model.refreshedAt == nil {
                return [String(localized: "Not Checked")]
            }
            return ["—"]
        }
        var items: [String] = []
        if let zshVersion = shell.zshVersion, !zshVersion.isEmpty {
            items.append("Zsh \(HomeVersion.normalized(zshVersion))")
        }
        if shell.ohMyZshInstalled {
            items.append(String(localized: "Oh My Zsh Installed"))
            if !shell.currentTheme.isEmpty {
                items.append(shell.currentTheme)
            }
        } else {
            items.append(String(localized: "Oh My Zsh Not Installed"))
        }
        return items
    }
}

struct EnvironmentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: AppModel
    @ObservedObject var toolbarState: MaintenanceToolbarState
    @ObservedObject private var dashboard: HomeDashboardModel
    @State private var activeTool: EnvironmentSheetTool?
    @State private var shellPrepareTask: Task<Void, Never>?
    @State private var isDismissed = false

    init(
        model: AppModel,
        toolbarState: MaintenanceToolbarState = MaintenanceToolbarState()
    ) {
        self.model = model
        _toolbarState = ObservedObject(wrappedValue: toolbarState)
        _dashboard = ObservedObject(wrappedValue: model.homeDashboard)
    }

    var body: some View {
        ZStack {
            mainContent
                .opacity(model.maintenanceSubpage == nil ? 1 : 0)
                .offset(x: (!reduceMotion && model.maintenanceSubpage != nil) ? -48 : 0)
                .allowsHitTesting(model.maintenanceSubpage == nil)
                .accessibilityHidden(model.maintenanceSubpage != nil)

            if let subpage = model.maintenanceSubpage {
                subpageView(for: subpage)
                    .id(subpage)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .transition(reduceMotion ? .identity : .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .trailing)))
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: model.maintenanceSubpage)
        .onChange(of: model.maintenanceSubpage) { _, newValue in
            if newValue != nil {
                activeTool = nil
            }
        }
    }

    @ViewBuilder
    private func subpageView(for subpage: MaintenanceSubpage) -> some View {
        switch subpage {
        case .homebrewTaps:
            HomebrewTapsSubpage(model: model, toolbarState: toolbarState)
        case .terminalThemes:
            TerminalThemesSubpage(model: model, toolbarState: toolbarState)
        case .terminalPlugins:
            TerminalPluginsSubpage(model: model, toolbarState: toolbarState)
        }
    }

    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppLayout.spacing + 4) {
                ProviderSectionBlock(
                    title: LocalizedStringResource("Homebrew"),
                    systemImage: "mug.fill",
                    tint: .orange,
                    statusItems: ProviderStatusSummary.homebrew(model: model, dashboard: dashboard)
                ) {
                    homebrewCards
                }

                ProviderSectionBlock(
                    title: LocalizedStringResource("Node.js"),
                    systemImage: "shippingbox.fill",
                    tint: .green,
                    statusItems: ProviderStatusSummary.node(model: model)
                ) {
                    nodeCards
                }

                ProviderSectionBlock(
                    title: LocalizedStringResource("Terminal"),
                    systemImage: "terminal.fill",
                    tint: .blue,
                    statusItems: ProviderStatusSummary.terminal(model: model)
                ) {
                    terminalCards
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentMargins(AppLayout.spacing, for: .scrollContent)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.regular)
        .task(id: model.refreshedAt) {
            guard !AppRuntime.isRunningTests else { return }
            await dashboard.refreshPrerequisitesOnly(showLoading: dashboard.commandLineTools == .notLoaded)
        }
        .onAppear { isDismissed = false }
        .onDisappear {
            isDismissed = true
            shellPrepareTask?.cancel()
            shellPrepareTask = nil
            if let plan = model.shellPlan, plan.request.action == .installOhMyZsh {
                model.dismissShellPlan(confirmed: plan)
            }
            model.dismissShellFeedback()
        }
        .sheet(item: $activeTool) { tool in
            sheetContent(for: tool)
        }
        .modifier(ProviderTaskPresentation(model: model, surface: .maintenance))
    }

    @ViewBuilder
    private func sheetContent(for tool: EnvironmentSheetTool) -> some View {
        switch tool {
        case .npmDefaultRegistry:
            NPMRegistrySheet(model: model, mode: .defaultRegistry)
        case .npmScopeRegistry:
            NPMRegistrySheet(model: model, mode: .scopeRegistry)
        case .nvm:
            NVMManagementSheet(model: model)
        case .setup(let action):
            EnvironmentSetupSheet(
                action: action,
                model: model,
                dashboard: dashboard
            )
        }
    }

    private var homebrewInstallationState: HomebrewInstallationState {
        dashboard.installationState(
            homebrew: model.homebrew,
            readFailed: model.homebrewRefreshFailed,
            hasRefreshed: model.refreshedAt != nil
        )
    }

    @ViewBuilder
    private var homebrewCards: some View {
        if dashboard.commandLineTools == .available(.notInstalled) {
            MaintenanceActionCard(
                title: LocalizedStringResource("Command Line Tools"),
                description: LocalizedStringResource("Homebrew needs Apple’s Command Line Tools. macOS handles the installation."),
                systemImage: "hammer.fill",
                tint: .gray
            ) {
                Button("Install Command Line Tools…") {
                    activeTool = .setup(.commandLineTools)
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .disabled(model.isBusy)
            }
        }

        if model.homebrew?.isInstalled == true {
            let tapDetail: String? = model.homebrew?.snapshot.flatMap { snapshot in
                !model.homebrewRefreshFailed && snapshot.sectionErrors[.taps] == nil
                    ? String(localized: "\(snapshot.taps.count) Taps") : nil
            }
            MaintenanceActionCard(
                title: LocalizedStringResource("Homebrew Taps"),
                description: LocalizedStringResource("Add or remove third-party Homebrew tap repositories and update metadata."),
                systemImage: "spigot.fill",
                tint: .orange,
                detail: tapDetail
            ) {
                Button("Manage Taps") { model.maintenanceSubpage = .homebrewTaps }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }
        } else if dashboard.installerHandoffPending {
            MaintenanceActionCard(
                title: LocalizedStringResource("Install Homebrew"),
                description: LocalizedStringResource("Complete the official Homebrew installer window, then recheck."),
                systemImage: "mug.fill",
                tint: .orange
            ) {
                Button("Finished in Installer — Recheck") {
                    Task {
                        if await dashboard.finishInstallerHandoff() {
                            await model.refresh()
                        }
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .disabled(model.isBusy)
            }
        } else {
            MaintenanceActionCard(
                title: LocalizedStringResource("Install Homebrew"),
                description: homebrewSetupDescription,
                systemImage: "mug.fill",
                tint: .orange
            ) {
                if homebrewInstallationState == .notInstalled || homebrewInstallationState == .commandLineToolsRequired {
                    Button("Install Homebrew") {
                        activeTool = .setup(.homebrew)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(homebrewInstallationState != .notInstalled || model.isBusy)
                } else {
                    Button("Recheck") {
                        Task { await model.refresh() }
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
                }
            }
        }
    }

    private var homebrewSetupDescription: LocalizedStringResource {
        switch homebrewInstallationState {
        case .commandLineToolsRequired:
            LocalizedStringResource("Install Command Line Tools first before installing Homebrew.")
        case .notInstalled:
            LocalizedStringResource("Download and install the official Homebrew package silently.")
        default:
            LocalizedStringResource("Install Homebrew to manage Formulae, Casks, and developer tools.")
        }
    }

    @ViewBuilder
    private var nodeCards: some View {
        if let node = model.node {
            MaintenanceActionCard(
                title: LocalizedStringResource("Default npm Registry"),
                description: LocalizedStringResource("Configure the default npm Registry URL."),
                systemImage: "network",
                tint: .green,
                detail: DiagnosticText.sanitized(node.configuration.registry)
            ) {
                Button("Manage Registry") { activeTool = .npmDefaultRegistry }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }

            MaintenanceActionCard(
                title: LocalizedStringResource("Scoped npm Registry"),
                description: LocalizedStringResource("Configure organization scope registries such as @company."),
                systemImage: "at.circle.fill",
                tint: .green
            ) {
                Button("Manage Scope") { activeTool = .npmScopeRegistry }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }

            MaintenanceActionCard(
                title: LocalizedStringResource("nvm"),
                description: LocalizedStringResource("Install, switch, or remove Node.js versions managed by nvm."),
                systemImage: "point.3.connected.trianglepath.dotted",
                tint: .green,
                detail: nvmStatusDetail
            ) {
                Button("Manage nvm") { activeTool = .nvm }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }
        } else {
            let needsRecheck = model.refreshedAt == nil || model.nodeRefreshFailed
            let canOfferHomebrewInstall = !needsRecheck && model.homebrew?.isInstalled == true
            MaintenanceActionCard(
                title: LocalizedStringResource("Install Node.js"),
                description: nodeSetupDescription,
                systemImage: "shippingbox.fill",
                tint: .green
            ) {
                if needsRecheck {
                    Button("Recheck") {
                        Task { await model.refresh() }
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
                } else {
                    Button("Install Node with Homebrew") {
                        activeTool = .setup(.node)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(!canOfferHomebrewInstall || model.isBusy)
                }
            }

            MaintenanceActionCard(
                title: LocalizedStringResource("nvm"),
                description: LocalizedStringResource("Install, switch, or remove Node.js versions managed by nvm."),
                systemImage: "point.3.connected.trianglepath.dotted",
                tint: .green,
                detail: nvmStatusDetail
            ) {
                Button("Manage nvm") { activeTool = .nvm }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }
        }
    }

    private var nodeSetupDescription: LocalizedStringResource {
        if model.nodeRefreshFailed {
            return LocalizedStringResource("Node Environment Unavailable")
        }
        if model.refreshedAt == nil {
            return LocalizedStringResource("Not Checked")
        }
        if model.homebrew?.isInstalled == true {
            return LocalizedStringResource("Install Node.js directly with Homebrew without setting up nvm.")
        }
        return LocalizedStringResource("Install Homebrew first to install Node.js with one click, or manage versions with nvm.")
    }

    private var nvmStatusDetail: String {
        switch model.nvmInstalled {
        case true: String(localized: "Installed")
        case false: String(localized: "Not Installed")
        case nil: String(localized: "Not Checked")
        }
    }

    @ViewBuilder
    private var terminalCards: some View {
        if let shell = model.shell {
            if shell.ohMyZshInstalled {
                MaintenanceActionCard(
                    title: LocalizedStringResource("Terminal Theme"),
                    description: LocalizedStringResource("Preview installed Oh My Zsh themes and switch the active prompt."),
                    systemImage: "paintbrush.fill",
                    tint: .purple,
                    detail: shell.currentTheme.isEmpty ? nil : shell.currentTheme
                ) {
                    Button("Change Theme") { model.maintenanceSubpage = .terminalThemes }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        .disabled(model.isBusy)
                }

                MaintenanceActionCard(
                    title: LocalizedStringResource("Terminal Plugins"),
                    description: LocalizedStringResource("Enable built-in plugins or install custom plugins from GitHub."),
                    systemImage: "puzzlepiece.extension.fill",
                    tint: .blue,
                    detail: String(localized: "\(shell.activePlugins.count) Enabled Plugins")
                ) {
                    Button("Manage Plugins") { model.maintenanceSubpage = .terminalPlugins }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        .disabled(model.isBusy)
                }
            } else {
                MaintenanceActionCard(
                    title: LocalizedStringResource("Install Oh My Zsh"),
                    description: LocalizedStringResource("Oh My Zsh is not installed."),
                    systemImage: "terminal.fill",
                    tint: .blue
                ) {
                    Button("Install Oh My Zsh") {
                        prepareInstallOhMyZsh()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
                }
            }
        } else {
            MaintenanceActionCard(
                title: LocalizedStringResource("Oh My Zsh"),
                description: model.shellRefreshFailed
                    ? LocalizedStringResource("Terminal State Unavailable")
                    : LocalizedStringResource("Not Checked"),
                systemImage: "terminal.fill",
                tint: .blue
            ) {
                Button("Recheck") {
                    Task { await model.refresh() }
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .disabled(model.isBusy)
            }
        }
    }

    private func prepareInstallOhMyZsh() {
        shellPrepareTask?.cancel()
        let previousPlanID = model.shellPlan?.id
        shellPrepareTask = Task {
            defer { shellPrepareTask = nil }
            await model.prepareShellAction(.init(action: .installOhMyZsh))
            if isDismissed || Task.isCancelled {
                if let published = model.shellPlan, published.id != previousPlanID {
                    model.dismissShellPlan(confirmed: published)
                }
                model.dismissShellFeedback()
            }
        }
    }
}
