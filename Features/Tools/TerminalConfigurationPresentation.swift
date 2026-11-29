import SwiftUI

struct TerminalConfigurationPresentation: ViewModifier {
    @ObservedObject var model: AppModel
    @State private var retainedConfigPlan: ShellConfigurationPlan?

    func body(content: Content) -> some View {
        content
            .onChange(of: model.terminalConfigurationPlan?.id) { _, _ in
                if let plan = model.terminalConfigurationPlan {
                    retainedConfigPlan = plan
                }
            }
            .sheet(item: Binding(
                get: { retainedConfigPlan ?? model.terminalConfigurationPlan },
                set: { next in
                    if next == nil {
                        retainedConfigPlan = nil
                        model.terminalConfigurationPlan = nil
                        model.dismissShellFeedback()
                    }
                }
            )) { plan in
                TerminalApplyConfirmation(plan: plan) {
                    retainedConfigPlan = nil
                    model.terminalConfigurationPlan = nil
                    model.dismissShellFeedback()
                } confirm: {
                    retainedConfigPlan = plan
                    model.dismissShellFeedback()
                    await model.executeTerminalConfiguration(plan)
                    return (model.terminalConfigurationResult, model.shellOperationError)
                }
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
            }
    }
}

struct TerminalApplyConfirmation: View {
    let plan: ShellConfigurationPlan
    let cancel: () -> Void
    let confirm: () async -> (result: ShellConfigurationResult?, refreshError: String?)

    @State private var isRunning = false
    @State private var hasFinished = false
    @State private var result: ShellConfigurationResult?
    @State private var refreshError: String?

    var body: some View {
        MaintenanceModalFrame(
            title: LocalizedStringResource("Apply Terminal Changes"),
            systemImage: "terminal.fill",
            tint: .blue,
            width: 440
        ) {
            if isRunning {
                Text("Running").foregroundStyle(.secondary)
            } else if hasFinished {
                let succeeded = refreshError == nil && result?.status == .succeeded
                Text(succeeded ? LocalizedStringResource("Terminal Changes Applied") : LocalizedStringResource("Terminal Changes Incomplete"))
                    .foregroundStyle(succeeded ? .green : .orange)
            } else {
                Text("Plugins and Theme").foregroundStyle(.secondary)
            }
        } content: {
            if isRunning {
                MaintenanceLoadingState(title: LocalizedStringResource("Running"))
            } else if hasFinished {
                if let refreshError {
                    Label {
                        Text(verbatim: refreshError).textSelection(.enabled)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                if let result {
                    MaintenanceDetailWell(maxHeight: 220) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(result.stepOutcomes.enumerated()), id: \.offset) { _, outcome in
                                Label {
                                    Text(outcome.step.title)
                                    Text(outcome.status.activityTitle).foregroundStyle(.secondary)
                                } icon: {
                                    Image(systemName: outcome.status.systemImage)
                                        .foregroundStyle(outcome.status == .succeeded ? .green : .orange)
                                }
                            }
                        }
                    }
                } else {
                    Label { Text(ActivityItemReason.stateUnavailable.message) } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Back up .zshrc, update its managed plugin and theme sections, and check syntax. The login shell stays unchanged.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    MaintenanceDetailWell(maxHeight: 220) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(plan.plans) { change in
                                LabeledContent(change.request.action == .setPlugins ? LocalizedStringResource("Plugins") : LocalizedStringResource("Local Theme")) {
                                    Text(change.request.subject).textSelection(.enabled)
                                }
                            }
                        }
                    }
                    if !plan.canExecute {
                        Label("This action is blocked by the current environment. Refresh and review the protected target or file type.", systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(.orange)
                    }
                }
            }
        } footer: {
            Spacer()
            if isRunning {
                Button {} label: { Text("Applying") }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(true)
            } else if hasFinished {
                Button("OK", action: cancel)
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)
            } else if !plan.canExecute {
                Button("OK", action: cancel)
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Cancel", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button("Apply") {
                    guard !isRunning else { return }
                    isRunning = true
                    Task {
                        let completion = await confirm()
                        result = completion.result
                        refreshError = completion.refreshError
                        isRunning = false
                        hasFinished = true
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .disabled(!plan.canExecute)
            }
        }
        .interactiveDismissDisabled(isRunning)
    }
}
