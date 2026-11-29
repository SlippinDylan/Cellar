import SwiftUI

struct NodeInstallationSheet: View {
    @ObservedObject var model: AppModel
    let canInstall: Bool
    var onDismiss: (() -> Void)? = nil
    @StateObject private var runtime = RuntimeToolsModel()
    @State private var selectedRelease = ""
    @State private var versionToInstall: String?
    @State private var didLoad = false
    @State private var retryTask: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let versionToInstall {
            NodeDirectActionSheet(model: model, request: .init(action: .installNode, subject: versionToInstall), onDismiss: onDismiss)
        } else {
            installationForm
        }
    }

    private var installationForm: some View {
        MaintenanceModalFrame(
            title: LocalizedStringResource("Install Node Version"),
            systemImage: "shippingbox.fill",
            tint: .green,
            width: 440
        ) {
            Text("Choose an official Node version to install with nvm.")
                .foregroundStyle(.secondary)
                .lineLimit(2)
        } content: {
            if !didLoad || runtime.isLoading {
                MaintenanceLoadingState(title: LocalizedStringResource("Loading Official Node Versions…"))
            } else if let error = runtime.error {
                VStack(alignment: .leading, spacing: 10) {
                    Label { Text(error.message) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }
                    Button("Retry") {
                        retryTask?.cancel()
                        retryTask = Task { await runtime.refresh(model: model) }
                    }.disabled(model.isBusy)
                }
            } else if runtime.releases.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("No Node releases are available. Try again.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Retry") {
                        retryTask?.cancel()
                        retryTask = Task { await runtime.refresh(model: model) }
                    }.disabled(model.isBusy)
                }
            } else {
                Picker("Node Version", selection: $selectedRelease) {
                    Text("Choose a Version").tag("")
                    ForEach(runtime.releases) { release in Text(release.version).tag(release.version) }
                }
                .controlSize(.large)
            }
        } footer: {
            Spacer()
            Button("Cancel", role: .cancel) {
                if let onDismiss { onDismiss() } else { dismiss() }
            }
            .keyboardShortcut(.cancelAction)
            Button("Install Node") { versionToInstall = selectedRelease }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .keyboardShortcut(.defaultAction)
                .disabled(selectedRelease.isEmpty || runtime.isLoading || model.isBusy || !canInstall)
        }
        .task {
            guard !AppRuntime.isRunningTests else { return }
            await runtime.refresh(model: model)
            didLoad = true
        }
        .onDisappear {
            retryTask?.cancel()
            retryTask = nil
        }
    }
}

struct NodeDirectActionSheet: View {
    @ObservedObject var model: AppModel
    let request: NodeActionRequest
    var onDismiss: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var isRunning = true
    @State private var hasStarted = false
    @State private var errorMessage: String?

    var body: some View {
        MaintenanceModalFrame(
            title: request.action == .installNode ? LocalizedStringResource("Install Node Version") : LocalizedStringResource("Use for Cellar"),
            systemImage: "shippingbox.fill",
            tint: .green,
            width: 440,
            showsFooter: !isRunning
        ) {
            Text(verbatim: request.subject).foregroundStyle(.secondary)
        } content: {
            if isRunning {
                MaintenanceLoadingState(title: LocalizedStringResource("Running"))
            } else {
                MaintenanceOutcomeView(succeeded: errorMessage == nil, detailText: errorMessage)
            }
        } footer: {
            Spacer()
            if !isRunning {
                Button("OK") {
                    if let onDismiss { onDismiss() } else { dismiss() }
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .keyboardShortcut(.defaultAction)
            }
        }
        .interactiveDismissDisabled(isRunning)
        .task {
            guard !hasStarted else { return }
            hasStarted = true
            await model.performDirectNodeAction(request)
            errorMessage = model.nodeOperationError
            if errorMessage == nil, model.nodeActionResult?.operation.batchItemStatus != .succeeded {
                errorMessage = String(localized: ActivityItemReason.stateUnavailable.message)
            }
            isRunning = false
        }
    }
}
