import SwiftUI

struct HomebrewTapsSubpage: View {
    @ObservedObject var model: AppModel
    @ObservedObject var toolbarState: MaintenanceToolbarState
    @State private var tapName = ""
    @State private var showsAddTap = false
    @State private var submittedTap: String?
    @State private var isDismissed = false
    @State private var prepareTask: Task<Void, Never>?
    @State private var toolbarRegistrationID = UUID()

    private let columns = [GridItem(.adaptive(minimum: 320), spacing: AppLayout.cardSpacing, alignment: .top)]

    init(model: AppModel, toolbarState: MaintenanceToolbarState = MaintenanceToolbarState()) {
        self.model = model
        _toolbarState = ObservedObject(wrappedValue: toolbarState)
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                contentBody(viewportHeight: viewport.size.height)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentMargins(AppLayout.spacing, for: .scrollContent)
        }
        .onAppear {
            isDismissed = false
            toolbarState.registerAddTapAction(token: toolbarRegistrationID) {
                tapName = ""
                showsAddTap = true
            }
        }
        .onDisappear {
            isDismissed = true
            toolbarState.clearAddTapAction(token: toolbarRegistrationID)
            prepareTask?.cancel()
            prepareTask = nil
            if let plan = model.homebrewPlan, [.addTap, .removeTap].contains(plan.action) {
                model.dismissHomebrewPlan(confirmed: plan)
            }
            model.dismissHomebrewFeedback()
        }
        .sheet(isPresented: $showsAddTap, onDismiss: prepareSubmittedTap) {
            addTapSheet
                .onAppear { model.beginModalPresentation() }
                .onDisappear { model.endModalPresentation() }
        }
        .modifier(ProviderTaskPresentation(model: model, surface: .homebrewSources))
    }

    @ViewBuilder
    private func contentBody(viewportHeight: CGFloat) -> some View {
        if let snapshot = model.homebrew?.snapshot {
            if snapshot.sectionErrors[.taps] != nil {
                ContentUnavailableView(
                    "Homebrew Tap Information Unavailable",
                    systemImage: "exclamationmark.triangle"
                )
                .frame(maxWidth: .infinity, minHeight: max(220, viewportHeight - 100))
            } else if snapshot.taps.isEmpty {
                ContentUnavailableView(
                    "No Additional Taps",
                    systemImage: "spigot"
                )
                .frame(maxWidth: .infinity, minHeight: max(220, viewportHeight - 100))
            } else {
                let packagesAvailable = snapshot.sectionErrors[.packages] == nil && !model.homebrewRefreshFailed
                LazyVGrid(columns: columns, alignment: .leading, spacing: AppLayout.cardSpacing) {
                    ForEach(snapshot.taps) { tap in
                        HomebrewTapCard(
                            tap: tap,
                            packagesAvailable: packagesAvailable,
                            installedPackages: installedPackages(for: tap, in: snapshot.packages),
                            isBusy: !canMutateTaps
                        ) {
                            runTapPreparation {
                                await model.prepareHomebrewRemoveTap(tap.name)
                            }
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView(
                "Homebrew Path Unavailable",
                systemImage: "shippingbox"
            )
            .frame(maxWidth: .infinity, minHeight: max(220, viewportHeight - 100))
        }
    }

    private var canMutateTaps: Bool {
        model.homebrew?.isInstalled == true
            && !model.homebrewRefreshFailed
            && model.homebrew?.snapshot?.sectionErrors[.taps] == nil
            && !model.isBusy
    }

    private func installedPackages(for tap: HomebrewTap, in packages: [HomebrewPackage]) -> [HomebrewPackage] {
        packages
            .filter { $0.isInstalled && $0.tap == tap.name }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private var addTapSheet: some View {
        let trimmedTap = tapName.trimmingCharacters(in: .whitespacesAndNewlines)
        return MaintenanceModalFrame(
            title: LocalizedStringResource("Add Tap"),
            systemImage: "spigot.fill",
            tint: .orange,
            width: 440
        ) {
            Text("Add a third-party Homebrew tap repository.")
                .foregroundStyle(.secondary)
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                SettingsTextField(title: "Tap Name", text: $tapName, prompt: "owner/repository", showsTitle: false)
                if !trimmedTap.isEmpty && !ActivitySummarySanitizer.validHomebrewTap(trimmedTap) {
                    Text("Use owner/repository format.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } footer: {
            Spacer()
            Button("Cancel", role: .cancel) { showsAddTap = false }
                .keyboardShortcut(.cancelAction)
            Button("Add Tap") {
                submittedTap = trimmedTap
                showsAddTap = false
            }
            .buttonStyle(.glassProminent)
            .tint(.blue)
            .keyboardShortcut(.defaultAction)
            .disabled(!ActivitySummarySanitizer.validHomebrewTap(trimmedTap) || !canMutateTaps)
        }
    }

    private func prepareSubmittedTap() {
        guard let name = submittedTap else { return }
        submittedTap = nil
        runTapPreparation {
            await model.prepareHomebrewAddTap(name)
        }
    }

    private func runTapPreparation(_ operation: @escaping @MainActor () async -> Void) {
        prepareTask?.cancel()
        let previousPlanID = model.homebrewPlan?.id
        prepareTask = Task {
            defer { prepareTask = nil }
            await operation()
            if isDismissed || Task.isCancelled {
                if let plan = model.homebrewPlan, plan.id != previousPlanID {
                    model.dismissHomebrewPlan(confirmed: plan)
                }
                model.dismissHomebrewFeedback()
            }
        }
    }
}

private struct HomebrewTapCard: View {
    let tap: HomebrewTap
    let packagesAvailable: Bool
    let installedPackages: [HomebrewPackage]
    let isBusy: Bool
    let remove: () -> Void

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: tap.name)
                        .font(.headline.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)

                    Text(tap.official ? LocalizedStringResource("Official") : LocalizedStringResource("Custom"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(tap.official ? .blue : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(
                            (tap.official ? Color.blue : Color.secondary).opacity(0.12),
                            in: Capsule()
                        )
                        .fixedSize()

                    Spacer(minLength: 4)

                    Button("Remove Tap", role: .destructive, action: remove)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .disabled(isBusy)
                }

                if let remote = tap.remote, !remote.isEmpty {
                    Text(verbatim: DiagnosticText.sanitizedURLDisplay(remote))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    if packagesAvailable {
                        Text("Installed Packages (\(installedPackages.count))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        if installedPackages.isEmpty {
                            Text("No Installed Packages")
                                .font(.callout)
                                .foregroundStyle(.tertiary)
                        } else {
                            Text(installedPackages.map(\.displayName).joined(separator: ", "))
                                .font(.callout.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("Package Information Unavailable")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .padding(6)
        }
        .accessibilityElement(children: .contain)
    }
}
