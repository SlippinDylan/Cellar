import SwiftUI

enum NPMRegistrySheetMode: String, Equatable {
    case defaultRegistry
    case scopeRegistry
}

struct NPMRegistrySheet: View {
    @ObservedObject var model: AppModel
    let mode: NPMRegistrySheetMode
    @State private var registry = ""
    @State private var scope = ""
    @State private var scopeRegistry = ""
    @State private var scopeLayers: NPMRegistryLayers?
    @State private var scopeReadError: String?
    @State private var isReadingScope = false
    @State private var isPreparingPlan = false
    @State private var isDismissed = false
    @State private var scopeReadTask: Task<Void, Never>?
    @State private var prepareTask: Task<Void, Never>?
    @State private var retainedPlan: NodeActionPlan?
    @Environment(\.dismiss) private var dismiss

    init(model: AppModel, mode: NPMRegistrySheetMode = .defaultRegistry) {
        self.model = model
        self.mode = mode
    }

    private var activeRegistryPlan: NodeActionPlan? {
        guard let plan = model.nodePlan, plan.request.action.isRegistryConfiguration else { return nil }
        return plan
    }

    var body: some View {
        VStack(spacing: 0) {
            if let plan = retainedPlan ?? activeRegistryPlan {
                NodeTaskConfirmation(
                    plan: plan,
                    cancel: {
                        retainedPlan = nil
                        model.dismissNodePlan(confirmed: plan)
                        model.dismissNodeFeedback()
                    },
                    confirm: {
                        retainedPlan = plan
                        return await NodeTaskConfirmation.executeConfirmation(model: model, plan: plan)
                    }
                )
            } else {
                registryForm
            }
        }
        .interactiveDismissDisabled(isPreparingPlan || model.isBusy)
        .onAppear {
            isDismissed = false
            model.beginModalPresentation()
        }
        .onChange(of: activeRegistryPlan?.id) { _, _ in
            if let plan = activeRegistryPlan {
                retainedPlan = plan
            }
        }
        .onChange(of: scope) { _, _ in
            scopeReadTask?.cancel()
            scopeReadTask = nil
            scopeLayers = nil
            scopeReadError = nil
        }
        .onChange(of: model.nodeActionResult?.operation.operationId) { _, _ in
            scopeLayers = nil
        }
        .onChange(of: model.node?.summary) { _, _ in
            scopeReadTask?.cancel()
            scopeReadTask = nil
            scopeLayers = nil
            scopeReadError = nil
        }
        .onDisappear {
            isDismissed = true
            scopeReadTask?.cancel()
            scopeReadTask = nil
            prepareTask?.cancel()
            prepareTask = nil
            if let plan = retainedPlan ?? activeRegistryPlan {
                model.dismissNodePlan(confirmed: plan)
            }
            retainedPlan = nil
            model.dismissNodeFeedback()
            model.endModalPresentation()
        }
    }

    private var registryForm: some View {
        MaintenanceModalFrame(
            title: mode == .defaultRegistry
                ? LocalizedStringResource("Default npm Registry")
                : LocalizedStringResource("Scoped npm Registry"),
            systemImage: mode == .defaultRegistry ? "network" : "at.circle.fill",
            tint: .green,
            width: 520
        ) {
            if let node = model.node {
                let summaryText = mode == .defaultRegistry
                    ? "\(node.summary.nodeVersion) · \(DiagnosticText.sanitized(node.configuration.registry))"
                    : node.summary.nodeVersion
                Text(verbatim: summaryText)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text("Node Environment Unavailable").foregroundStyle(.secondary)
            }
        } headerTrailing: {
            Link("npm Website", destination: CatalogWebsites.npm)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                if let error = model.nodeOperationError, !error.isEmpty {
                    Label {
                        Text(verbatim: error)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    .font(.callout)
                }

                if mode == .defaultRegistry {
                    SettingsTextField(title: "Registry URL", text: $registry, prompt: "https://registry.example.com/")
                    if !registry.isEmpty && SourceConfiguration.registryURL(registry) == nil {
                        Text("Use a credential-free HTTPS Registry URL, or HTTP on localhost, 127.0.0.1, or [::1]. Other addresses are unsupported.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Settings change the user layer. The effective Registry may come from a higher priority layer.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Scope")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            SettingsTextField(title: "Scope", text: $scope, prompt: "@company", showsTitle: false)
                            Button("Check") {
                                scopeReadTask?.cancel()
                                scopeReadTask = Task { await readScope() }
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.large)
                            .disabled(!SourceConfiguration.validScope(scope) || unavailable || isReadingScope)
                            if isReadingScope { ProgressView().controlSize(.small) }
                        }
                    }
                    if !scope.isEmpty && !SourceConfiguration.validScope(scope) {
                        Text("Use a lowercase npm scope, such as @company.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    SettingsTextField(title: "Registry URL", text: $scopeRegistry, prompt: "https://registry.example.com/")
                    if !scopeRegistry.isEmpty && SourceConfiguration.registryURL(scopeRegistry) == nil {
                        Text("Use a credential-free HTTPS Registry URL, or HTTP on localhost, 127.0.0.1, or [::1]. Other addresses are unsupported.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let scopeLayers {
                        Divider()
                        registryLayer("Effective Scope Registry", scopeLayers.effective)
                        registryLayer("User", scopeLayers.user)
                        registryLayer("Project", scopeLayers.project)
                        registryLayer("Global", scopeLayers.global)
                    }
                    if let scopeReadError {
                        Label {
                            Text(verbatim: scopeReadError)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                        .font(.callout)
                    }
                }
            }
        } footer: {
            if mode == .defaultRegistry {
                Button("Remove User Default", role: .destructive) {
                    prepare(.init(action: .deleteRegistry))
                }
                .disabled(unavailable)
            } else {
                Button("Remove User Scope", role: .destructive) {
                    prepare(.init(action: .deleteScopeRegistry, subject: scope))
                }
                .disabled(!SourceConfiguration.validScope(scope) || unavailable)
            }
            if isPreparingPlan {
                ProgressView().controlSize(.small)
            }
            Spacer()
            Button("Close", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(isPreparingPlan || isReadingScope || model.isBusy)
            if mode == .defaultRegistry {
                Button("Save Changes") {
                    prepare(.init(action: .setRegistry, subject: registry.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .keyboardShortcut(.defaultAction)
                .disabled(SourceConfiguration.registryURL(registry) == nil || unavailable)
            } else {
                Button("Save Changes") {
                    prepare(.init(action: .setScopeRegistry, subject: scope, value: scopeRegistry.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .keyboardShortcut(.defaultAction)
                .disabled(!SourceConfiguration.validScope(scope) || SourceConfiguration.registryURL(scopeRegistry) == nil || unavailable)
            }
        }
    }

    private var unavailable: Bool {
        model.isBusy || model.node == nil || model.nodeRefreshFailed || isPreparingPlan
    }

    private func prepare(_ request: NodeActionRequest) {
        model.dismissNodeFeedback()
        prepareTask?.cancel()
        isPreparingPlan = true
        let previousPlanID = model.nodePlan?.id
        prepareTask = Task {
            defer {
                isPreparingPlan = false
                prepareTask = nil
            }
            await model.prepareNodeAction(request)
            if isDismissed || Task.isCancelled {
                if let published = model.nodePlan, published.id != previousPlanID {
                    model.dismissNodePlan(confirmed: published)
                }
                model.dismissNodeFeedback()
            }
        }
    }

    private func registryLayer(_ title: LocalizedStringResource, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 24) {
            Text(title)
            Spacer(minLength: 0)
            if value.isEmpty || value == "undefined" || value == "null" {
                Text("Not Set").foregroundStyle(.secondary)
            } else {
                Text(verbatim: DiagnosticText.sanitized(value))
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
        }
        .frame(minHeight: AppLayout.minimumInfoRowHeight)
    }

    private func readScope() async {
        guard !Task.isCancelled, let node = model.node, let managers = model.managers, !model.isBusy, !model.nodeRefreshFailed, !isReadingScope else { return }
        let requestedScope = scope
        isReadingScope = true
        scopeReadError = nil
        let task = Task {
            try await model.service.scopeRegistryLayers(requestedScope, summary: node.summary, snapshot: managers)
        }
        let readOnlyID = model.operationStore.registerReadOnlyOperation(
            cancel: { task.cancel() },
            awaitCompletion: { _ = try? await task.value }
        )
        defer {
            model.operationStore.unregisterReadOnlyOperation(readOnlyID)
            isReadingScope = false
        }
        do {
            let layers = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            guard scope == requestedScope, !model.nodeRefreshFailed, model.node?.summary == node.summary else { return }
            scopeLayers = layers
        } catch is CancellationError {
            return
        } catch {
            guard scope == requestedScope, !model.nodeRefreshFailed, model.node?.summary == node.summary else { return }
            scopeReadError = String(localized: ActivityItemReason(error: error).message)
        }
    }
}
