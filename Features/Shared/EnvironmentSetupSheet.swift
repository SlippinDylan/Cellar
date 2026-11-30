import SwiftUI

enum EnvironmentSetupAction: String, Identifiable {
    case commandLineTools, homebrew, node
    var id: String { rawValue }
}

private enum EnvironmentSetupOutcome {
    case success(LocalizedStringResource)
    case failure(LocalizedStringResource)
    case failureText(String)

    var succeeded: Bool {
        if case .success = self { return true }
        return false
    }
}

struct EnvironmentSetupSheet: View {
    let action: EnvironmentSetupAction
    @ObservedObject var model: AppModel
    @ObservedObject var dashboard: HomeDashboardModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var isRunning = true
    @State private var attemptID = UUID()
    @State private var outcome: EnvironmentSetupOutcome?

    private var installation: HomebrewInstallationState {
        dashboard.installationState(
            homebrew: model.homebrew,
            readFailed: model.homebrewRefreshFailed,
            hasRefreshed: model.refreshedAt != nil
        )
    }

    var body: some View {
        MaintenanceModalFrame(
            title: title,
            systemImage: systemImage,
            tint: tint,
            width: 440,
            showsFooter: !isRunning
        ) {
            if isRunning {
                Text("Running").foregroundStyle(.secondary)
            } else if let outcome {
                Text(outcome.succeeded ? LocalizedStringResource("Completed") : LocalizedStringResource("Operation Failed"))
                    .foregroundStyle(outcome.succeeded ? .green : .orange)
            }
        } content: {
            if isRunning {
                MaintenanceLoadingState(title: loadingTitle)
            } else if let outcome {
                switch outcome {
                case .success(let detail):
                    MaintenanceOutcomeView(succeeded: true, detailResource: detail)
                case .failure(let detail):
                    MaintenanceOutcomeView(succeeded: false, detailResource: detail)
                case .failureText(let message):
                    MaintenanceOutcomeView(succeeded: false, detailText: message)
                }
            }
        } footer: {
            if !isRunning, action == .homebrew, let outcome, !outcome.succeeded {
                Button("Homebrew Website") {
                    openURL(dashboard.officialHomebrewURL)
                }
                .buttonStyle(.glass)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Retry") {
                    self.outcome = nil
                    isRunning = true
                    attemptID = UUID()
                }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .keyboardShortcut(.defaultAction)
            } else {
                Spacer()
                if !isRunning {
                    Button("OK") { dismiss() }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .interactiveDismissDisabled(isRunning)
        .onAppear { model.beginModalPresentation() }
        .onDisappear {
            model.dismissHomebrewFeedback()
            model.endModalPresentation()
        }
        .task(id: attemptID) {
            outcome = nil
            isRunning = true
            defer { isRunning = false }
            switch action {
            case .commandLineTools:
                await dashboard.requestCommandLineTools(installation: .commandLineToolsRequired)
                if dashboard.setupState == .commandLineToolsRequested {
                    outcome = .success(LocalizedStringResource("Installation requested. Finish in the system dialog, then refresh."))
                } else if case .failed(.commandLineTools) = dashboard.setupState {
                    outcome = .failure(HomeSetupFailure.commandLineTools.message)
                } else {
                    outcome = .failure(LocalizedStringResource("The setup operation could not be completed. Refresh and try again."))
                }
            case .homebrew:
                let installed = await dashboard.installHomebrewSilently(installation: installation)
                if installed {
                    await model.ensureRefreshed()
                    dashboard.refreshShellProfileState()
                    if let version = model.homebrew?.version {
                        let normalized = HomeVersion.normalized(version)
                        outcome = .success(LocalizedStringResource("Installed (\(normalized))"))
                    } else {
                        outcome = .success(LocalizedStringResource("Installed"))
                    }
                } else if case .failed(.homebrew(let failure)) = dashboard.setupState {
                    outcome = .failure(HomeSetupFailure.homebrew(failure).message)
                } else {
                    outcome = .failure(LocalizedStringResource("The setup operation could not be completed. Refresh and try again."))
                }
            case .node:
                let installed = await model.installNodeWithHomebrew()
                if installed {
                    if let version = model.node?.summary.nodeVersion {
                        let normalized = HomeVersion.normalized(version)
                        outcome = .success(LocalizedStringResource("Node \(normalized)"))
                    } else {
                        outcome = .success(LocalizedStringResource("Installed"))
                    }
                } else if let error = model.homebrewOperationError {
                    outcome = .failureText(error)
                } else {
                    outcome = .failure(LocalizedStringResource("The setup operation could not be completed. Refresh and try again."))
                }
            }
        }
    }

    private var title: LocalizedStringResource {
        switch action {
        case .commandLineTools: LocalizedStringResource("Command Line Tools")
        case .homebrew: LocalizedStringResource("Homebrew")
        case .node: LocalizedStringResource("Install Node with Homebrew")
        }
    }

    private var systemImage: String {
        switch action {
        case .commandLineTools: "hammer.fill"
        case .homebrew: "mug.fill"
        case .node: "shippingbox.fill"
        }
    }

    private var tint: Color {
        switch action {
        case .commandLineTools: .gray
        case .homebrew: .orange
        case .node: .green
        }
    }

    private var loadingTitle: LocalizedStringResource {
        switch action {
        case .commandLineTools:
            LocalizedStringResource("Preparing System Installation")
        case .homebrew:
            switch dashboard.homebrewInstallProgress {
            case .fetchingRelease: LocalizedStringResource("Fetching official Homebrew release…")
            case .downloading: LocalizedStringResource("Downloading official Homebrew installer…")
            case .verifying: LocalizedStringResource("Verifying official package…")
            case .installing: LocalizedStringResource("Installing Homebrew…")
            case nil: LocalizedStringResource("Preparing System Installation")
            }
        case .node:
            LocalizedStringResource("Installing Node.js with Homebrew…")
        }
    }
}

extension HomeSetupFailure {
    var message: LocalizedStringResource {
        switch self {
        case .commandLineTools: LocalizedStringResource("Command Line Tools installation could not be requested. Use Apple’s official guide or refresh and try again.")
        case .homebrew(let failure):
            switch failure {
            case .releaseMetadata: LocalizedStringResource("The official Homebrew installer release could not be verified.")
            case .rateLimited: LocalizedStringResource("GitHub API rate limit reached while checking the official Homebrew installer. Wait a moment or switch network, then try again.")
            case .digestMissing: LocalizedStringResource("The official release does not provide the required SHA-256. The installer was not opened.")
            case .digestInvalid: LocalizedStringResource("The official SHA-256 is invalid. The installer was not opened.")
            case .digestMismatch: LocalizedStringResource("The downloaded installer does not match the official SHA-256. The installer was not opened.")
            case .download: LocalizedStringResource("The Homebrew installer download failed. The installer was not opened.")
            case .packageSignature: LocalizedStringResource("The package signature could not be verified. The installer was not opened.")
            case .gatekeeper: LocalizedStringResource("Gatekeeper did not approve the package. The installer was not opened.")
            case .systemOpen: LocalizedStringResource("macOS Installer could not be opened. Use the official Homebrew website for guidance.")
            case .temporaryFile: LocalizedStringResource("The installer’s temporary file could not be managed. Use the official Homebrew website for guidance.")
            case .installationInProgress: LocalizedStringResource("A Homebrew installer handoff is still pending. Finish it before starting another.")
            case .commandLineToolsRequired: LocalizedStringResource("Command Line Tools are missing or could not be verified. The Homebrew installer was not opened.")
            case .installationTarget: LocalizedStringResource("The Homebrew installation location is occupied or could not be verified. The installer was not opened.")
            }
        }
    }
}
