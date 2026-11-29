import Foundation

extension AppModel {
    func prepareShellAction(_ request: ShellActionRequest) async {
        guard !isBusy, let managers else { return }
        isShellWorking = true
        shellOperationError = nil
        shellActionResult = nil
        let operationID = operationStore.begin(context: .init(operation: .configuration, scope: .shell, targets: [], stage: .preparing))
        defer {
            isShellWorking = false
            operationStore.end(operationID)
        }
        do {
            shellPlan = try await operationStore.performCancellable(operationID: operationID) {
                try await self.service.planShell(request, snapshot: managers)
            }
        } catch {
            shellOperationError = failureMessage(error)
        }
    }

    func executeShellPlan(
        confirmed: ShellActionPlan? = nil,
        tidyCacheDirectory: String? = nil,
        tidyBackupDirectory: String? = nil
    ) async {
        if let confirmed, shellPlan?.id != confirmed.id || shellPlan?.request != confirmed.request { return }
        guard var plan = shellPlan, plan.canExecute, !isBusy, let managers else { return }
        if let tidyCacheDirectory { plan.tidyCacheDirectory = tidyCacheDirectory }
        if let tidyBackupDirectory { plan.tidyBackupDirectory = tidyBackupDirectory }
        shellPlan = nil
        isShellWorking = true
        shellOperationError = nil
        shellActionResult = nil
        let operation: ActivityOperationKind = plan.request.action == .tidy ? .maintenance : [.installOhMyZsh, .installPlugin].contains(plan.request.action) ? .install : .configuration
        let operationID = operationStore.begin(context: .init(operation: operation, scope: .shell, targets: [], stage: .executing))
        defer {
            isShellWorking = false
            operationStore.end(operationID)
        }

        do {
            let operation = try await operationStore.performCancellable(operationID: operationID) {
                try await self.service.executeShell(plan, snapshot: managers)
            }
            let refreshedShell: ShellStatus?
            let postflightError: String?
            do {
                let refresh = Task { try await service.loadShell(snapshot: managers) }
                refreshedShell = try await refresh.value
                postflightError = nil
            } catch {
                applyShellReadResult(.failure(error))
                refreshedShell = nil
                postflightError = error.localizedDescription
            }
            if let refreshedShell {
                applyShellReadResult(.success(refreshedShell))
                refreshedAt = Date()
            }
            let result = ShellActionResult(
                plan: plan,
                operation: operation,
                snapshot: refreshedShell,
                postflightError: postflightError
            )
            shellActionResult = result
            if operation.status != "ok" { shellOperationError = String(localized: ActivityItemReason.providerFailure.message) }
            if postflightError != nil {
                shellOperationError = String(localized: ActivityItemReason.stateUnavailable.message)
            }
            recordDiagnostic(id: operationID, detail: result.diagnosticDetail)
            recordShellSummary(plan, id: operationID, status: operation.status == "ok" ? postflightError == nil ? .succeeded : .partiallySucceeded : operation.status == "partial" ? .partiallySucceeded : .failed,
                               reason: postflightError != nil ? .stateUnavailable : nil)
        } catch {
            let evidence = error as? ShellExecutionFailure
            let outcome = evidence?.outcome ?? (error is CancellationError ? .cancelled : ActivityStatus.failed)
            let cause = evidence?.cause ?? error
            let reason = outcome == .unknown ? ActivityItemReason.stateUnavailable : ActivityItemReason(error: cause)
            shellOperationError = shellFailureMessage(cause) ?? String(localized: reason.message)
            let refresh = Task { try await service.loadShell(snapshot: managers) }
            var refreshedShell: ShellStatus?
            var refreshError: String?
            do {
                let snapshot = try await refresh.value
                refreshedShell = snapshot
                applyShellReadResult(.success(snapshot))
                refreshedAt = Date()
            } catch {
                refreshError = error.localizedDescription
                applyShellReadResult(.failure(error))
            }
            if let operation = evidence?.operation {
                shellActionResult = .init(plan: plan, operation: operation, snapshot: refreshedShell, postflightError: refreshError, executionOutcome: outcome)
            }
            let diagnostic = [evidence?.diagnosticDetail ?? error.localizedDescription, refreshError ?? ""].joined(separator: "\n")
            recordDiagnostic(id: operationID, detail: diagnostic)
            recordShellSummary(plan, id: operationID, status: outcome, reason: reason)
        }
    }

    private func shellFailureMessage(_ error: Error) -> String? {
        switch error {
        case BridgeError.managerFailure("shell-rollback-removal-failed", _):
            return String(localized: "Rollback did not remove the new .zshenv.")
        case BridgeError.managerFailure("tidy-backup-collision", let detail):
            let message = String(localized: "A backup file with the same name already exists in the destination directory.")
            guard let detail, !detail.isEmpty else { return message }
            return message + "\n" + detail
        default:
            return nil
        }
    }

    func dismissShellPlan(confirmed: ShellActionPlan? = nil) {
        if let confirmed, shellPlan?.id != confirmed.id || shellPlan?.request != confirmed.request { return }
        shellPlan = nil
    }

    func dismissShellFeedback() {
        shellActionResult = nil
        shellOperationError = nil
    }

    private func recordShellSummary(_ plan: ShellActionPlan, id: UUID, status: ActivityStatus, reason: ActivityItemReason? = nil) {
        let operation: ActivityOperationKind = switch plan.request.action {
        case .installOhMyZsh, .installPlugin: .install
        case .tidy: .maintenance
        case .setPlugins, .switchTheme: .configuration
        }
        let step = ShellStepOutcome(step: .init(action: plan.request.action), status: status.itemStatus)
        activityStore?.append(ActivitySummary(id: id, operation: operation, scope: .shell,
                                             targetDisplayNames: [], date: Date(), status: status, itemOutcomes: [step.summary], reason: reason))
    }
}

private extension ShellActionResult {
    var diagnosticDetail: String {
        var parts = ["status \(operation.status)", "exit \(operation.exitCode)", operation.operationId, operation.logFile]
        if let detail = operation.detail { parts.append(detail) }
        if !operation.backupPath.isEmpty {
            parts.append("backup: \(operation.backupPath)")
        }
        if let postflightError {
            parts.append("postflight failed: \(postflightError)")
        } else {
            parts.append("reloaded Shell state")
        }
        return parts.joined(separator: "; ")
    }
}
