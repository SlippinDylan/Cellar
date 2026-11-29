import AppKit
import SwiftUI

private enum MaintenanceSheetTool: Identifiable, Equatable {
    case homebrewHealth
    case homebrewCleanup
    case node(NodeMaintenanceAction)

    var id: String {
        switch self {
        case .homebrewHealth: "homebrew-health"
        case .homebrewCleanup: "homebrew-cleanup"
        case .node(let action): "node-\(action.rawValue)"
        }
    }
}

@MainActor
final class MaintenanceToolbarState: ObservableObject {
    @Published var themeSearchText = ""
    @Published var pluginSearchText = ""
    @Published var selectedPluginCount = 0
    @Published var pluginsHasChanges = false
    var addTapAction: (() -> Void)?
    var installPluginAction: (() -> Void)?
    var applyPluginsAction: (() -> Void)?

    private var addTapToken: UUID?
    private var pluginActionsToken: UUID?

    func registerAddTapAction(token: UUID, _ action: @escaping () -> Void) {
        addTapToken = token
        addTapAction = action
    }

    func clearAddTapAction(token: UUID) {
        guard addTapToken == token else { return }
        addTapToken = nil
        addTapAction = nil
    }

    func registerPluginActions(token: UUID, install: @escaping () -> Void, apply: @escaping () -> Void) {
        pluginActionsToken = token
        installPluginAction = install
        applyPluginsAction = apply
    }

    func clearPluginActions(token: UUID) {
        guard pluginActionsToken == token else { return }
        pluginActionsToken = nil
        installPluginAction = nil
        applyPluginsAction = nil
    }

    func resetSearch() {
        themeSearchText = ""
        pluginSearchText = ""
    }

    func reset() {
        resetSearch()
        selectedPluginCount = 0
        pluginsHasChanges = false
        addTapToken = nil
        addTapAction = nil
        pluginActionsToken = nil
        installPluginAction = nil
        applyPluginsAction = nil
    }
}

struct MaintenanceView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var dashboard: HomeDashboardModel
    @State private var activeTool: MaintenanceSheetTool?
    @State private var showsNodeDiagnostics = false
    @State private var shellPrepareTask: Task<Void, Never>?
    @State private var isDismissed = false
    var clipboard: ActivityClipboard = .live

    init(
        model: AppModel,
        clipboard: ActivityClipboard = .live
    ) {
        self.model = model
        _dashboard = ObservedObject(wrappedValue: model.homeDashboard)
        self.clipboard = clipboard
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppLayout.spacing + 4) {
                if let node = model.node, let error = node.maintenanceError {
                    HStack(spacing: 12) {
                        Label("Some maintenance information could not be read.", systemImage: "exclamationmark.triangle")
                        Spacer(minLength: 0)
                        Button("Session Diagnostics…") {
                            model.activityDiagnostics.record(
                                operation: .maintenance,
                                scope: node.summary.activityEnvironment.map(ActivityScope.npm),
                                detail: error
                            )
                            showsNodeDiagnostics = true
                        }
                        .controlSize(.regular)
                    }
                }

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
            if let plan = model.shellPlan, plan.request.action == .tidy {
                model.dismissShellPlan(confirmed: plan)
            }
            model.dismissShellFeedback()
        }
        .sheet(item: $activeTool) { tool in
            sheetContent(for: tool)
        }
        .sheet(isPresented: $showsNodeDiagnostics) {
            ActivityDiagnosticsView(store: model.activityDiagnostics, initialSelection: nil, clipboard: clipboard)
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
        }
        .modifier(ProviderTaskPresentation(model: model, surface: .maintenance))
    }

    @ViewBuilder
    private func sheetContent(for tool: MaintenanceSheetTool) -> some View {
        switch tool {
        case .homebrewHealth:
            HomebrewHealthSheet(model: model, clipboard: clipboard)
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
        case .homebrewCleanup:
            HomebrewCleanupSheet(model: model)
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
        case .node(let action):
            NodeMaintenanceSheet(model: model, action: action)
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
        }
    }

    @ViewBuilder
    private var homebrewCards: some View {
        if model.homebrew?.isInstalled == true {
            MaintenanceActionCard(
                title: LocalizedStringResource("Homebrew Health"),
                description: LocalizedStringResource("Check Homebrew for configuration and installation issues."),
                systemImage: "stethoscope.circle.fill",
                tint: .orange
            ) {
                Button("Check Homebrew Health") { activeTool = .homebrewHealth }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }

            MaintenanceActionCard(
                title: LocalizedStringResource("Clean Homebrew Cache"),
                description: LocalizedStringResource("Remove downloaded Homebrew archives and outdated cached versions."),
                systemImage: "trash.fill",
                tint: .orange
            ) {
                Button("Review…") { activeTool = .homebrewCleanup }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }
        } else {
            MaintenanceActionCard(
                title: LocalizedStringResource("Homebrew"),
                description: LocalizedStringResource("Install Homebrew in Environment to run health checks and clean cache."),
                systemImage: "mug.fill",
                tint: .orange
            ) {
                Button("Go to Environment") { model.selectedDestination = .environment }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }
        }
    }

    @ViewBuilder
    private var nodeCards: some View {
        if model.node != nil {
            ForEach(visibleNodeActions) { action in
                nodeMaintenanceCard(action)
            }
        } else {
            MaintenanceActionCard(
                title: LocalizedStringResource("Node.js"),
                description: LocalizedStringResource("Install Node.js in Environment to manage npm cache and Node cleanup."),
                systemImage: "shippingbox.fill",
                tint: .green
            ) {
                Button("Go to Environment") { model.selectedDestination = .environment }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(model.isBusy)
            }
        }
    }

    private var visibleNodeActions: [NodeMaintenanceAction] {
        NodeMaintenanceAction.allCases.filter { action in
            switch action {
            case .verify, .logs:
                return false
            case .oldNode:
                return model.nvmInstalled == true
            default:
                return true
            }
        }
    }

    private func nodeMaintenanceCard(_ action: NodeMaintenanceAction) -> some View {
        let isUnifiedCache = action == .npmCache
        let title = isUnifiedCache ? LocalizedStringResource("npm Cache") : action.title
        let description = isUnifiedCache
            ? LocalizedStringResource("Verify npm cache integrity and clear cached downloads.")
            : action.detail
        let buttonTitle = switch action {
        case .verify: LocalizedStringResource("Verify npm Cache")
        case .npmCache: LocalizedStringResource("Manage Cache")
        default: LocalizedStringResource("Review…")
        }
        let isUnavailable = !model.nodeActionIsAvailable(action.request)
            || (isUnifiedCache && !model.nodeActionIsAvailable(NodeMaintenanceAction.verify.request))

        return MaintenanceActionCard(
            title: title,
            description: description,
            systemImage: action.symbolName,
            tint: action.tint
        ) {
            Button {
                activeTool = .node(action)
            } label: {
                Text(buttonTitle)
            }
            .buttonStyle(.glassProminent)
            .tint(.blue)
            .disabled(model.isBusy || isUnavailable)
            .accessibilityLabel(Text(title))
            .accessibilityHint(Text(description))
        }
    }

    @ViewBuilder
    private var terminalCards: some View {
        MaintenanceActionCard(
            title: LocalizedStringResource("Zsh Files"),
            description: LocalizedStringResource("Move the listed Zsh completion files and historical backups into .zsh. Back up .zshrc before updating its managed completion location."),
            systemImage: "sparkles",
            tint: .teal
        ) {
            Button("Tidy Zsh Files") {
                prepareShellAction(.init(action: .tidy, subject: "zsh-files"))
            }
            .buttonStyle(.glassProminent)
            .tint(.blue)
            .disabled(model.shell?.zshrcExists != true || model.isBusy)
        }
    }

    private func prepareShellAction(_ request: ShellActionRequest) {
        shellPrepareTask?.cancel()
        let previousPlanID = model.shellPlan?.id
        shellPrepareTask = Task {
            defer { shellPrepareTask = nil }
            await model.prepareShellAction(request)
            if isDismissed || Task.isCancelled {
                if let published = model.shellPlan, published.id != previousPlanID {
                    model.dismissShellPlan(confirmed: published)
                }
                model.dismissShellFeedback()
            }
        }
    }
}

struct MaintenanceOutcomeView: View {
    let succeeded: Bool
    var detailResource: LocalizedStringResource? = nil
    var detailText: String? = nil

    var body: some View {
        HStack(alignment: (detailResource == nil && detailText == nil) ? .center : .top, spacing: 10) {
            Image(systemName: succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(succeeded ? .green : .orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(succeeded ? LocalizedStringResource("All actions finished successfully.") : LocalizedStringResource("Operation Failed"))
                    .font(.body.weight(.medium))
                if let detailResource {
                    Text(detailResource)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let detailText {
                    Text(verbatim: detailText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

struct MaintenanceIconBadge: View {
    let systemImage: String
    let tint: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
    }
}

struct MaintenanceLoadingState: View {
    let title: LocalizedStringResource

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
    }
}

struct MaintenanceModalFrame<Subtitle: View, HeaderTrailing: View, Content: View, Footer: View>: View {
    let title: LocalizedStringResource
    let systemImage: String
    let tint: Color
    var width: CGFloat = 460
    var showsFooter: Bool = true
    @ViewBuilder let subtitle: Subtitle
    @ViewBuilder let headerTrailing: HeaderTrailing
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(
        title: LocalizedStringResource,
        systemImage: String,
        tint: Color,
        width: CGFloat = 460,
        showsFooter: Bool = true,
        @ViewBuilder subtitle: () -> Subtitle,
        @ViewBuilder headerTrailing: () -> HeaderTrailing,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.width = width
        self.showsFooter = showsFooter
        self.subtitle = subtitle()
        self.headerTrailing = headerTrailing()
        self.content = content()
        self.footer = footer()
    }

    init(
        title: LocalizedStringResource,
        systemImage: String,
        tint: Color,
        width: CGFloat = 460,
        showsFooter: Bool = true,
        @ViewBuilder subtitle: () -> Subtitle,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) where HeaderTrailing == EmptyView {
        self.init(
            title: title,
            systemImage: systemImage,
            tint: tint,
            width: width,
            showsFooter: showsFooter,
            subtitle: subtitle,
            headerTrailing: { EmptyView() },
            content: content,
            footer: footer
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                MaintenanceIconBadge(systemImage: systemImage, tint: tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    subtitle
                        .font(.subheadline)
                }
                Spacer(minLength: 0)
                headerTrailing
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider()

            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

            if showsFooter {
                Divider()

                HStack(spacing: 10) {
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
            }
        }
        .constrainedSheetWidth(width)
    }
}

struct MaintenanceDetailWell<Content: View>: View {
    var maxHeight: CGFloat = 260
    @ViewBuilder let content: Content
    @State private var measuredHeight: CGFloat?

    var body: some View {
        let boundedHeight = measuredHeight.map { min($0, maxHeight) }
        let overflows = measuredHeight.map { $0 > maxHeight } ?? false

        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    if measuredHeight != height {
                        measuredHeight = height
                    }
                }
        }
        .scrollDisabled(!overflows)
        .scrollIndicators(overflows ? .automatic : .hidden)
        .frame(height: boundedHeight)
        .frame(idealHeight: boundedHeight ?? maxHeight, maxHeight: maxHeight)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.separator.opacity(0.6), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
}

struct MaintenanceActionCard<Footer: View>: View {
    let title: LocalizedStringResource
    let description: LocalizedStringResource
    let systemImage: String
    let tint: Color
    var detail: String? = nil
    @ViewBuilder let footer: Footer

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    MaintenanceIconBadge(systemImage: systemImage, tint: tint)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.headline)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        if let detail, !detail.isEmpty {
                            Text(verbatim: detail)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Spacer(minLength: 0)
                }

                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 2)

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    footer
                }
            }
            .frame(maxWidth: .infinity, minHeight: 122, alignment: .topLeading)
            .padding(6)
        }
        .accessibilityElement(children: .contain)
    }
}
