import SwiftUI

struct TerminalPluginsSubpage: View {
    @ObservedObject var model: AppModel
    @ObservedObject var toolbarState: MaintenanceToolbarState
    @State private var plugins = Set<String>()
    @State private var baselinePlugins = Set<String>()
    @State private var pluginURL = ""
    @State private var showsPluginInstallation = false
    @State private var submittedPluginURL: URL?
    @State private var isDismissed = false
    @State private var prepareTask: Task<Void, Never>?
    @State private var toolbarRegistrationID = UUID()

    init(model: AppModel, toolbarState: MaintenanceToolbarState = MaintenanceToolbarState()) {
        self.model = model
        _toolbarState = ObservedObject(wrappedValue: toolbarState)
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: AppLayout.spacing) {
                    if let shell = model.shell, shell.ohMyZshInstalled {
                        let enabled = filteredEnabledPlugins(shell)
                        let available = filteredAvailablePlugins(shell)

                        if enabled.isEmpty && available.isEmpty {
                            ContentUnavailableView(
                                "No Matching Plugins",
                                systemImage: "puzzlepiece.extension"
                            )
                            .frame(maxWidth: .infinity, minHeight: max(220, viewport.size.height - 100))
                        } else {
                            if !enabled.isEmpty {
                                DashboardSectionHeader(LocalizedStringResource("Enabled Plugins"), systemImage: "checkmark.circle.fill", tint: .green)
                                pluginGroup(enabled, shell: shell)
                            }
                            if !available.isEmpty {
                                DashboardSectionHeader(LocalizedStringResource("Available Plugins"), systemImage: "puzzlepiece.extension", tint: .blue)
                                pluginGroup(available, shell: shell)
                            }
                        }
                    } else {
                        ContentUnavailableView(
                            "Oh My Zsh is not installed.",
                            systemImage: "terminal"
                        )
                        .frame(maxWidth: .infinity, minHeight: max(220, viewport.size.height - 100))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentMargins(AppLayout.spacing, for: .scrollContent)
        }
        .onAppear {
            isDismissed = false
            synchronize()
            toolbarState.registerPluginActions(
                token: toolbarRegistrationID,
                install: {
                    pluginURL = ""
                    showsPluginInstallation = true
                },
                apply: {
                    prepareConfiguration(plugins: plugins.sorted(), baselinePlugins: baselinePlugins)
                }
            )
            syncToolbarState()
        }
        .onDisappear {
            isDismissed = true
            toolbarState.clearPluginActions(token: toolbarRegistrationID)
            prepareTask?.cancel()
            prepareTask = nil
            model.terminalConfigurationPlan = nil
            if let shellPlan = model.shellPlan, shellPlan.request.action == .installPlugin {
                model.dismissShellPlan(confirmed: shellPlan)
            }
            model.dismissShellFeedback()
        }
        .onChange(of: plugins) { _, _ in
            syncToolbarState()
        }
        .onChange(of: model.shell?.currentTheme) { _, _ in
            syncToolbarState()
        }
        .onChange(of: model.shell?.activePlugins) { _, current in
            defer { syncToolbarState() }
            guard let current else { return }
            plugins = Self.mergedPluginDraft(currentDraft: plugins, baseline: baselinePlugins, incoming: current)
            baselinePlugins = Set(current).union(["git"])
        }
        .sheet(isPresented: $showsPluginInstallation, onDismiss: prepareSubmittedPlugin) {
            pluginInstallationSheet
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
        }
        .modifier(ProviderTaskPresentation(model: model, surface: .terminal))
        .modifier(TerminalConfigurationPresentation(model: model))
    }

    private func pluginGroup(_ names: [String], shell: ShellStatus) -> some View {
        GroupBox {
            LazyVStack(spacing: 0) {
                ForEach(names, id: \.self) { name in
                    pluginOption(name, shell: shell)
                    if name != names.last {
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 6)
        }
        .disabled(model.isBusy)
    }

    private func pluginOption(_ name: String, shell: ShellStatus) -> some View {
        Toggle(isOn: Binding(
            get: { plugins.contains(name) },
            set: { enabled in
                if enabled { plugins.insert(name) } else { plugins.remove(name) }
            }
        )) {
            HStack(spacing: 20) {
                Text(verbatim: name)
                    .font(.body.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                Group {
                    if shell.installedCustomPlugins.contains(name) {
                        Text("Installed Custom Plugin")
                    } else if shell.defaultPluginNames.contains(name) {
                        Text("Built-in Oh My Zsh Plugin")
                    } else {
                        Text("Not Installed")
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize()
            }
        }
        .toggleStyle(.checkbox)
        .padding(.vertical, 8)
        .disabled(name == "git")
    }

    private var pluginInstallationSheet: some View {
        MaintenanceModalFrame(
            title: LocalizedStringResource("Install from GitHub"),
            systemImage: "arrow.down.circle.fill",
            tint: .blue,
            width: 440
        ) {
            Text("Install a custom Oh My Zsh plugin from GitHub.")
                .foregroundStyle(.secondary)
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                SettingsTextField(title: "GitHub Repository URL", text: $pluginURL, prompt: "https://github.com/owner/repository", showsTitle: false)
                if !pluginURL.isEmpty && TerminalPluginSource.repository(pluginURL) == nil {
                    Text("Use an HTTPS GitHub repository URL without credentials, query, or fragment.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        } footer: {
            Spacer()
            Button("Cancel", role: .cancel) { showsPluginInstallation = false }
                .keyboardShortcut(.cancelAction)
            Button("Install Plugin") {
                guard let url = TerminalPluginSource.repository(pluginURL) else { return }
                submittedPluginURL = url
                showsPluginInstallation = false
            }
            .buttonStyle(.glassProminent)
            .tint(.blue)
            .keyboardShortcut(.defaultAction)
            .disabled(TerminalPluginSource.repository(pluginURL) == nil || model.isBusy)
        }
    }

    private func synchronize() {
        if let shell = model.shell {
            let active = Set(shell.activePlugins).union(["git"])
            plugins = active
            baselinePlugins = active
        }
    }

    static func mergedPluginDraft(currentDraft: Set<String>, baseline: Set<String>, incoming: [String]) -> Set<String> {
        let incomingSet = Set(incoming).union(["git"])
        let added = currentDraft.subtracting(baseline)
        let removed = baseline.subtracting(currentDraft)
        return incomingSet.union(added).subtracting(removed).union(["git"])
    }

    private func allPluginNames(_ shell: ShellStatus) -> [String] {
        Array(Set(shell.defaultPluginNames + shell.installedCustomPlugins + plugins)).sorted()
    }

    private func filteredEnabledPlugins(_ shell: ShellStatus) -> [String] {
        filterNames(allPluginNames(shell).filter { plugins.contains($0) })
    }

    private func filteredAvailablePlugins(_ shell: ShellStatus) -> [String] {
        filterNames(allPluginNames(shell).filter { !plugins.contains($0) })
    }

    private func filterNames(_ names: [String]) -> [String] {
        let query = toolbarState.pluginSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return names }
        return names.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    private func syncToolbarState() {
        toolbarState.selectedPluginCount = plugins.count
        toolbarState.pluginsHasChanges = model.shell.map { hasChanges($0) } ?? false
    }

    private func prepareConfiguration(plugins: [String], baselinePlugins: Set<String>) {
        prepareTask?.cancel()
        let previousConfigID = model.terminalConfigurationPlan?.id
        prepareTask = Task {
            defer { prepareTask = nil }
            await model.prepareTerminalConfiguration(plugins: plugins, baselinePlugins: baselinePlugins)
            if isDismissed || Task.isCancelled {
                if let published = model.terminalConfigurationPlan, published.id != previousConfigID {
                    model.terminalConfigurationPlan = nil
                }
                model.dismissShellFeedback()
            }
        }
    }

    private func prepareSubmittedPlugin() {
        guard let url = submittedPluginURL else { return }
        submittedPluginURL = nil
        prepareTask?.cancel()
        let previousShellID = model.shellPlan?.id
        prepareTask = Task {
            defer { prepareTask = nil }
            await model.prepareShellAction(.init(action: .installPlugin, subject: url.absoluteString))
            if isDismissed || Task.isCancelled {
                if let published = model.shellPlan, published.id != previousShellID {
                    model.dismissShellPlan(confirmed: published)
                }
                model.dismissShellFeedback()
            }
        }
    }

    private func hasChanges(_ shell: ShellStatus) -> Bool {
        TerminalConfigurationSelection.hasChanges(plugins: plugins, theme: shell.currentTheme, snapshot: shell)
    }
}
