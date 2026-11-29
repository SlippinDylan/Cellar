import SwiftUI

struct NVMManagementSheet: View {
    @ObservedObject var model: AppModel
    @State private var installations: [NodeInstallation] = []
    @State private var installationsLoaded = false
    @State private var showsInstallation = false
    @State private var nodeToUse: NodeInstallation?
    @State private var retainedPlan: NodeActionPlan?
    @State private var isPreparingPlan = false
    @State private var isRunningAction = false
    @State private var isDismissed = false
    @State private var prepareTask: Task<Void, Never>?
    @State private var actionTask: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    private var nvmAvailable: Bool? { model.nvmInstalled }

    private var activeRuntimePlan: NodeActionPlan? {
        guard let plan = model.nodePlan,
              [.setDefaultNode, .uninstallNode].contains(plan.request.action) else { return nil }
        return plan
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsInstallation {
                NodeInstallationSheet(model: model, canInstall: nvmAvailable == true) {
                    showsInstallation = false
                    model.dismissNodeFeedback()
                }
            } else if let installation = nodeToUse {
                NodeDirectActionSheet(model: model, request: .init(action: .useNode, subject: installation.version)) {
                    nodeToUse = nil
                    model.dismissNodeFeedback()
                }
            } else if let plan = retainedPlan ?? activeRuntimePlan {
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
                managementContent
            }
        }
        .interactiveDismissDisabled(isPreparingPlan || isRunningAction || model.isBusy)
        .task(id: model.refreshedAt) {
            guard !AppRuntime.isRunningTests else { return }
            installationsLoaded = false
            installations = await model.service.runtimeInstallations(preferredVersion: model.preferredNodeVersion)
            installationsLoaded = true
        }
        .onAppear {
            isDismissed = false
            model.beginModalPresentation()
        }
        .onChange(of: activeRuntimePlan?.id) { _, _ in
            if let plan = activeRuntimePlan {
                retainedPlan = plan
            }
        }
        .onDisappear {
            isDismissed = true
            prepareTask?.cancel()
            prepareTask = nil
            actionTask?.cancel()
            actionTask = nil
            if let plan = retainedPlan ?? activeRuntimePlan {
                model.dismissNodePlan(confirmed: plan)
            }
            retainedPlan = nil
            model.dismissNodeFeedback()
            model.endModalPresentation()
        }
    }

    private var managementContent: some View {
        MaintenanceModalFrame(
            title: LocalizedStringResource("nvm"),
            systemImage: "point.3.connected.trianglepath.dotted",
            tint: .green,
            width: 560
        ) {
            if let node = model.node {
                let summaryText = "\(node.summary.nodeVersion) · npm \(node.summary.npmVersion)"
                Text(verbatim: summaryText)
                    .foregroundStyle(.secondary)
            } else {
                Text("Node Environment Unavailable").foregroundStyle(.secondary)
            }
        } headerTrailing: {
            Link("nvm Installation Guide", destination: CatalogWebsites.nvm)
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

                HStack(alignment: .center, spacing: 12) {
                    switch nvmAvailable {
                    case true: Label("Installed", systemImage: "checkmark.circle")
                    case false: Text("Not Installed").foregroundStyle(.secondary)
                    case nil: Text("Not Checked").foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                if nvmAvailable == true {
                    Divider()
                    defaultVersionRow
                    Divider()
                    installedVersionsSection
                } else {
                    Text(nvmAvailable == false
                         ? "nvm manages multiple Node versions. Install it using the official guide to add or switch versions here."
                         : "Check nvm availability before managing Node versions.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } footer: {
            if isPreparingPlan || isRunningAction {
                ProgressView().controlSize(.small)
            }
            Spacer()
            Button("Recheck") {
                runAction { await model.refresh() }
            }
            .disabled(controlsDisabled)
            Button("Close", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(controlsDisabled)
        }
    }

    private var controlsDisabled: Bool {
        model.isBusy || isPreparingPlan || isRunningAction
    }

    private var defaultVersionRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("nvm Default")
                if !installationsLoaded {
                    Text("Not Checked").foregroundStyle(.secondary)
                } else if let version = installations.first(where: \.isDefault)?.version {
                    Text(version).font(.body.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text("Unresolved").foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Use nvm Default") {
                runAction { await model.restoreDefaultNodeSession() }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
            .disabled(!installations.contains(where: \.isDefault) || controlsDisabled)
        }
    }

    private var installedVersionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Versions Managed by nvm").fontWeight(.medium)
                Spacer()
                Button("Install Version", systemImage: "plus") {
                    model.dismissNodeFeedback()
                    showsInstallation = true
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .disabled(controlsDisabled)
            }

            if !installationsLoaded {
                ProgressView("Reading Installed Versions…")
            } else if installations.isEmpty {
                Text("No versions are installed through nvm. The Node version used by Cellar may come from another installation.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                MaintenanceDetailWell(maxHeight: 220) {
                    VStack(spacing: 0) {
                        ForEach(installations) { item in
                            HStack(spacing: 12) {
                                Text(item.version)
                                    .font(.body.monospaced())
                                    .lineLimit(1)
                                    .fixedSize()
                                    .textSelection(.enabled)
                                if item.isActive {
                                    Label("Used by Cellar", systemImage: "checkmark.circle")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                if item.isDefault {
                                    Label("Default", systemImage: "star")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                Spacer()
                                Button("Use for Cellar") {
                                    model.dismissNodeFeedback()
                                    nodeToUse = item
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                                .disabled(item.isActive || controlsDisabled)
                                Menu {
                                    Button("Set as Default…") {
                                        prepare(.init(action: .setDefaultNode, subject: item.version))
                                    }
                                    .disabled(item.isDefault || controlsDisabled)
                                    Button("Uninstall Node…", role: .destructive) {
                                        prepare(.init(action: .uninstallNode, subject: item.version))
                                    }
                                    .disabled(!RuntimeProtection.canUninstall(item) || controlsDisabled)
                                } label: {
                                    Label("Version Actions", systemImage: "ellipsis")
                                }
                                .menuIndicator(.hidden)
                                .labelStyle(.iconOnly)
                                .fixedSize()
                                .disabled(controlsDisabled)
                            }
                            .frame(minHeight: 40)
                            if item.id != installations.last?.id { Divider() }
                        }
                    }
                }
                .disabled(!installationsLoaded)
            }
        }
    }

    private func runAction(_ work: @escaping @MainActor () async -> Void) {
        model.dismissNodeFeedback()
        actionTask?.cancel()
        isRunningAction = true
        actionTask = Task {
            defer {
                isRunningAction = false
                actionTask = nil
            }
            await work()
            if isDismissed || Task.isCancelled {
                model.dismissNodeFeedback()
            }
        }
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
}
