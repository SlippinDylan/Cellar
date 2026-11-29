import SwiftUI

struct RuntimeToolsView: View {
    @ObservedObject var model: AppModel
    @State private var installations: [NodeInstallation] = []
    @State private var showsInstallation = false
    @State private var nodeToUse: NodeInstallation?
    @State private var showsHomebrewNodeInstall = false
    @State private var installationsLoaded = false

    init(model: AppModel) {
        self.model = model
    }

    private var nvmAvailable: Bool? {
        model.nvmInstalled
    }

    private var nvmSectionFooter: LocalizedStringResource? {
        switch nvmAvailable {
        case true: nil
        case false: "nvm manages multiple Node versions. Install it using the official guide to add or switch versions here."
        case nil: "Check nvm availability before managing Node versions."
        }
    }

    var body: some View {
        SettingsPage(fillsViewport: true) {
            SettingsSection(title: "nvm", website: CatalogWebsites.nvm, websiteTitle: "nvm Installation Guide", footer: nvmSectionFooter) {
                if model.node == nil && model.homebrew?.isInstalled == true {
                    HStack(spacing: 12) {
                        Text("Install Node.js directly with Homebrew without setting up nvm.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Install Node with Homebrew") {
                            showsHomebrewNodeInstall = true
                        }
                        .disabled(model.isBusy)
                        .fixedSize()
                    }
                    .frame(minHeight: AppLayout.minimumControlRowHeight)
                    Divider()
                }
                HStack(alignment: .center, spacing: 12) {
                    switch nvmAvailable {
                    case true: Label("Installed", systemImage: "checkmark.circle")
                    case false: Text("Not Installed").foregroundStyle(.secondary)
                    case nil: Text("Not Checked").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Recheck") {
                        Task {
                            await model.refresh()
                        }
                    }
                        .disabled(model.isBusy)
                }
                .frame(minHeight: AppLayout.minimumControlRowHeight)
                if nvmAvailable == true {
                    defaultVersion
                    installedVersions
                }
            }
            Spacer(minLength: 0)
            EnvironmentFooterView {
                if let node = model.node {
                    LabeledContent("Node Version", value: node.summary.nodeVersion)
                    LabeledContent("npm Version", value: node.summary.npmVersion)
                } else {
                    Text("Node Environment Unavailable")
                }
            }
        }
        .task(id: model.refreshedAt) {
            guard !AppRuntime.isRunningTests else { return }
            installationsLoaded = false
            installations = await model.service.runtimeInstallations(preferredVersion: model.preferredNodeVersion)
            installationsLoaded = true
        }
        .sheet(isPresented: $showsInstallation) {
            NodeInstallationSheet(model: model, canInstall: nvmAvailable == true)
                .onAppear { model.beginModalPresentation() }
                .onDisappear {
                    model.dismissNodeFeedback()
                    model.endModalPresentation()
                }
        }
        .sheet(item: $nodeToUse) { installation in
            NodeDirectActionSheet(model: model, request: .init(action: .useNode, subject: installation.version))
                .onAppear { model.beginModalPresentation() }
                .onDisappear {
                    model.dismissNodeFeedback()
                    model.endModalPresentation()
                }
        }
        .sheet(isPresented: $showsHomebrewNodeInstall) {
            EnvironmentSetupSheet(
                action: .node,
                model: model,
                dashboard: model.homeDashboard
            )
        }
    }

    private var defaultVersion: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("nvm Default")
                    if !installationsLoaded {
                        Text("Not Checked").foregroundStyle(.secondary)
                    } else if let version = installations.first(where: \.isDefault)?.version {
                        Text(version).font(.body.monospaced()).foregroundStyle(.secondary)
                    } else {
                        Text("Unresolved").foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Button("Use nvm Default") { Task { await model.restoreDefaultNodeSession() } }
                .disabled(!installations.contains(where: \.isDefault) || model.isBusy)
        }
        .frame(minHeight: AppLayout.minimumDescribedRowHeight)
    }

    private var installedVersions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider().padding(.vertical, 12)
            HStack {
                Text("Versions Managed by nvm").fontWeight(.medium)
                Spacer()
                Button("Install Version", systemImage: "plus") { showsInstallation = true }
                    .disabled(model.isBusy)
            }.padding(.bottom, 8)
            if !installationsLoaded {
                ProgressView("Reading Installed Versions…")
            } else if installations.isEmpty {
                Text("No versions are installed through nvm. The Node version used by Cellar may come from another installation.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(installations) { item in
                HStack(spacing: 12) {
                    Text(item.version).font(.body.monospaced()).textSelection(.enabled)
                    if item.isActive { Label("Used by Cellar", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
                    if item.isDefault { Label("Default", systemImage: "star").foregroundStyle(.secondary) }
                    Spacer()
                    Button("Use for Cellar") { nodeToUse = item }
                        .disabled(item.isActive || model.isBusy)
                    Menu {
                        Button("Set as Default…") { Task { await model.prepareNodeAction(.init(action: .setDefaultNode, subject: item.version)) } }
                            .disabled(item.isDefault || model.isBusy)
                        Button("Uninstall Node…", role: .destructive) { Task { await model.prepareNodeAction(.init(action: .uninstallNode, subject: item.version)) } }
                            .disabled(!RuntimeProtection.canUninstall(item) || model.isBusy)
                    } label: {
                        Label("Version Actions", systemImage: "ellipsis")
                    }
                    .menuIndicator(.hidden)
                    .labelStyle(.iconOnly)
                    .fixedSize()
                    .disabled(model.isBusy)
                }.frame(minHeight: 44)
                    .disabled(!installationsLoaded)
                if item.id != installations.last?.id { Divider() }
            }
        }
    }
}
