import SwiftUI

struct HomebrewHealthSheet: View {
    @ObservedObject var model: AppModel
    let clipboard: ActivityClipboard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var isChecking = true
    @State private var report: HomebrewDiagnosticReport?
    @State private var diagnosticRecord: ActivityDiagnosticRecord?
    @State private var checkTask: Task<Void, Never>?

    private var diagnosticOutput: String {
        guard let diagnosticRecord else { return "" }
        return [diagnosticRecord.standardOutput, diagnosticRecord.standardError]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    var body: some View {
        MaintenanceModalFrame(
            title: LocalizedStringResource("Homebrew Health"),
            systemImage: "stethoscope.circle.fill",
            tint: .orange,
            width: 540
        ) {
            if isChecking {
                Text("Checking Homebrew…").foregroundStyle(.secondary)
            } else if let report {
                if report.command.terminationStatus == 0 {
                    Label("Homebrew Reports No Issues", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("Homebrew Reported Issues", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            } else {
                Label("Homebrew Check Failed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        } content: {
            if isChecking {
                MaintenanceLoadingState(title: "Checking Homebrew…")
            } else if report != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Diagnostics may contain sensitive information. Review before sharing; redaction cannot recognize every secret.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if diagnosticRecord?.wasTruncated == true {
                        Text("Diagnostic output was truncated.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    MaintenanceDetailWell(maxHeight: 260) {
                        Text(verbatim: diagnosticOutput.isEmpty ? "—" : diagnosticOutput)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                MaintenanceDetailWell(maxHeight: 180) {
                    Text(model.homebrewOperationError ?? String(localized: "Homebrew Check Failed"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        } footer: {
            if !isChecking, let diagnosticRecord, !diagnosticOutput.isEmpty {
                Button("Copy Diagnostics", systemImage: "doc.on.doc") {
                    _ = clipboard.write(diagnosticRecord.copyText(locale: locale))
                }
            }
            Spacer()
            if isChecking {
                Button {} label: { Text(LocalizedStringResource("Checking")) }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(true)
            } else {
                Button("OK") { dismiss() }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .interactiveDismissDisabled(isChecking)
        .onAppear {
            guard checkTask == nil else { return }
            guard !model.isBusy else {
                isChecking = false
                report = nil
                diagnosticRecord = nil
                model.homebrewOperationError = nil
                return
            }
            isChecking = true
            report = nil
            diagnosticRecord = nil
            let previousRecordID = model.homebrewDiagnosticRecordID
            checkTask = Task {
                await model.diagnoseHomebrew()
                if Task.isCancelled {
                    model.homebrewOperationError = nil
                    return
                }
                if let latestRecordID = model.homebrewDiagnosticRecordID, latestRecordID != previousRecordID {
                    report = model.homebrewDiagnosticReport
                    diagnosticRecord = model.activityDiagnostics.records.first { $0.id == latestRecordID }
                }
                isChecking = false
            }
        }
        .onDisappear {
            if !isChecking {
                checkTask?.cancel()
                checkTask = nil
                model.homebrewOperationError = nil
            }
        }
    }
}

struct NodeMaintenanceSheet: View {
    private enum Phase {
        case verifying
        case preparing
        case ready(NodeActionPlan, [CleanupTargetItem], verification: NodeActionResult?)
        case executing
        case completed(NodeActionResult)
        case failed(title: LocalizedStringResource, message: String)

        var isRunning: Bool {
            switch self {
            case .verifying, .preparing, .executing: true
            case .ready, .completed, .failed: false
            }
        }

        var isPreparing: Bool {
            if case .preparing = self { true } else { false }
        }

        // Running tasks (.verifying and .executing) cannot be dismissed or cancelled interactively.
        var isLocked: Bool {
            switch self {
            case .verifying, .executing: true
            case .preparing, .ready, .completed, .failed: false
            }
        }
    }

    @ObservedObject var model: AppModel
    let action: NodeMaintenanceAction
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase
    @State private var activeTask: Task<Void, Never>?

    init(model: AppModel, action: NodeMaintenanceAction) {
        self.model = model
        self.action = action
        _phase = State(initialValue: action == .npmCache ? .verifying : .preparing)
    }

    private var sheetTitle: LocalizedStringResource {
        action == .npmCache ? LocalizedStringResource("npm Cache") : action.title
    }

    private var sheetDescription: LocalizedStringResource {
        action == .npmCache
            ? LocalizedStringResource("Verify npm cache integrity and clear cached downloads.")
            : action.detail
    }

    var body: some View {
        MaintenanceModalFrame(
            title: sheetTitle,
            systemImage: action.symbolName,
            tint: action.tint,
            width: 540
        ) {
            switch phase {
            case .verifying:
                Text("Checking npm Cache…")
                    .foregroundStyle(.secondary)
            case .preparing:
                Text("Preparing…")
                    .foregroundStyle(.secondary)
            case .ready:
                Text(sheetDescription)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            case .executing:
                Text(action == .verify ? "Checking npm Cache…" : "Running")
                    .foregroundStyle(.secondary)
            case .completed(let result):
                let status = completedStatus(result)
                Label { Text(status.activityTitle) } icon: {
                    Image(systemName: status.systemImage)
                }
                .foregroundStyle(status == .succeeded ? .green : .orange)
            case .failed(let title, _):
                Label { Text(title) } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .foregroundStyle(.orange)
            }
        } content: {
            switch phase {
            case .verifying:
                MaintenanceLoadingState(title: "Checking npm Cache…")

            case .preparing:
                MaintenanceLoadingState(title: "Preparing…")

            case .ready(let plan, let items, let verification):
                VStack(alignment: .leading, spacing: 12) {
                    if let verification {
                        verificationBanner(for: verification)
                    }
                    CleanupScopePreview(
                        items: items,
                        showSizes: action != .orphanBins,
                        emptyTitle: LocalizedStringResource("Nothing to Clean"),
                        emptyDetail: LocalizedStringResource("No removable items were found."),
                        blockingMessage: plan.canExecute ? nil : plan.blockingMessage
                    )
                }

            case .executing:
                MaintenanceLoadingState(title: action == .verify ? "Checking npm Cache…" : "Running")

            case .completed(let result):
                if hasStructuredCompletionDetail(result) {
                    MaintenanceDetailWell(maxHeight: 260) {
                        VStack(alignment: .leading, spacing: 8) {
                            resultDetailView(result)
                        }
                    }
                } else {
                    let status = completedStatus(result)
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: status == .succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundStyle(status == .succeeded ? .green : .orange)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(action == .verify && status == .succeeded
                                 ? LocalizedStringResource("npm cache verified successfully.")
                                 : (status == .succeeded
                                    ? LocalizedStringResource("All actions finished successfully.")
                                    : status.activityTitle))
                                .font(.body.weight(.medium))
                            if result.postflightError != nil {
                                Text(ActivityItemReason.stateUnavailable.message)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else if let reason = result.operation.activityReason {
                                Text(reason.message)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }

            case .failed(_, let message):
                MaintenanceDetailWell(maxHeight: 180) {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        } footer: {
            Spacer()
            switch phase {
            case .verifying:
                Button {} label: { Text(LocalizedStringResource("Checking")) }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .disabled(true)
            case .preparing:
                Button("Cancel", role: .cancel) {
                    activeTask?.cancel()
                    activeTask = nil
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            case .executing:
                Button {} label: { Text(action == .verify ? LocalizedStringResource("Checking") : LocalizedStringResource("Removing")) }
                    .buttonStyle(.glassProminent)
                    .tint(action == .verify ? .blue : .red)
                    .disabled(true)
            case .ready(let plan, let items, _):
                if !plan.canExecute || items.isEmpty {
                    Button("OK") {
                        model.dismissNodePlan(confirmed: plan)
                        dismiss()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(action == .npmCache ? LocalizedStringResource("Close") : LocalizedStringResource("Cancel"), role: .cancel) {
                        model.dismissNodePlan(confirmed: plan)
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                    Button(action == .npmCache ? LocalizedStringResource("Clear Cache") : LocalizedStringResource("Remove"), role: .destructive) {
                        guard case .ready(let confirmed, _, _) = phase else { return }
                        phase = .executing
                        activeTask = Task { await execute(confirmed) }
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .disabled(model.isBusy)
                }
            case .completed, .failed:
                Button("OK") { dismiss() }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .interactiveDismissDisabled(phase.isLocked)
        .onAppear {
            guard activeTask == nil else { return }
            activeTask = Task { await start() }
        }
        .onDisappear {
            if phase.isPreparing {
                activeTask?.cancel()
            }
            if !phase.isRunning || phase.isPreparing {
                activeTask = nil
                if let plan = model.nodePlan, plan.request == action.request {
                    model.dismissNodePlan(confirmed: plan)
                }
                model.nodeOperationError = nil
            }
        }
    }

    @ViewBuilder
    private func verificationBanner(for result: NodeActionResult) -> some View {
        let trimmedDetail = result.operation.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringResource("npm cache verified successfully."))
                    .font(.callout.weight(.medium))
                if !trimmedDetail.isEmpty {
                    Text(trimmedDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func start() async {
        guard action == .verify || action == .npmCache else {
            await prepareCleanupPlan(verification: nil)
            return
        }

        let failureTitle = LocalizedStringResource("Cache Verification Failed")
        guard !model.isBusy else {
            phase = .failed(title: failureTitle, message: String(localized: "Another Task Is Running"))
            return
        }
        phase = action == .verify ? .executing : .verifying
        let previousOperationID: String? = if case .completed(let result) = model.currentNodeCacheVerification {
            result.operation.operationId
        } else {
            nil
        }
        await model.performDirectNodeAction(NodeMaintenanceAction.verify.request)
        guard !Task.isCancelled else { return }
        guard case .completed(let verifyResult) = model.currentNodeCacheVerification,
              verifyResult.operation.operationId != previousOperationID else {
            phase = .failed(title: failureTitle, message: model.nodeOperationError ?? String(localized: failureTitle))
            return
        }
        guard completedStatus(verifyResult) == .succeeded else {
            let detail = verifyResult.operation.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let message: String
            if verifyResult.postflightError != nil {
                message = String(localized: ActivityItemReason.stateUnavailable.message)
            } else if let reason = verifyResult.operation.activityReason {
                message = String(localized: reason.message)
            } else if !detail.isEmpty {
                message = detail
            } else {
                message = model.nodeOperationError ?? String(localized: failureTitle)
            }
            phase = .failed(title: failureTitle, message: message)
            return
        }
        if action == .verify {
            phase = .completed(verifyResult)
        } else {
            await prepareCleanupPlan(verification: verifyResult)
        }
    }

    private func prepareCleanupPlan(verification: NodeActionResult?) async {
        phase = .preparing
        await model.prepareNodeAction(action.request)
        if Task.isCancelled {
            if let plan = model.nodePlan, plan.request == action.request {
                model.dismissNodePlan(confirmed: plan)
            }
            model.nodeOperationError = nil
            return
        }
        if let plan = model.nodePlan, plan.request == action.request {
            let measureTask = Task.detached(priority: .utility) { [action] in
                if action == .npmCache {
                    return Self.npmCachePreview(cacheRoots: plan.payload.paths ?? [])
                }
                let paths = action == .logs ? plan.maintenanceCandidates : (plan.payload.paths ?? [])
                return CleanupDiskUsage.measure(paths: paths, includeSizes: action != .orphanBins)
            }
            let measured = await withTaskCancellationHandler {
                await measureTask.value
            } onCancel: {
                measureTask.cancel()
            }
            if Task.isCancelled {
                model.dismissNodePlan(confirmed: plan)
                model.nodeOperationError = nil
                return
            }
            phase = .ready(plan, measured, verification: verification)
        } else if let error = model.nodeOperationError {
            phase = .failed(title: LocalizedStringResource("Failed"), message: error)
        } else {
            phase = .failed(
                title: LocalizedStringResource("Failed"),
                message: String(localized: ActivityItemReason.preparationFailed.message)
            )
        }
    }

    nonisolated static func npmCachePreview(cacheRoots: [String]) -> [CleanupTargetItem] {
        let paths = cacheRoots.compactMap { root -> String? in
            let cache = URL(filePath: root).appending(component: "_cacache", directoryHint: .isDirectory)
            return hasRemovableNpmCacheContent(at: cache) ? cache.path : nil
        }
        return CleanupDiskUsage.measure(paths: paths)
    }

    private nonisolated static func hasRemovableNpmCacheContent(at cache: URL) -> Bool {
        guard let rootValues = try? cache.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              rootValues.isDirectory == true,
              rootValues.isSymbolicLink != true else {
            return false
        }
        var encounteredUnreadableEntry = false
        guard let enumerator = FileManager.default.enumerator(
            at: cache,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            errorHandler: { _, _ in
                // Fail open to measurement so unreadable non-empty caches are not hidden silently.
                encounteredUnreadableEntry = true
                return false
            }
        ) else {
            return true
        }
        for case let item as URL in enumerator {
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            let isRegularNonDirectory = values?.isSymbolicLink != true && values?.isDirectory != true
            if enumerator.level == 1, item.lastPathComponent == "_lastverified", isRegularNonDirectory {
                continue
            }
            if values?.isSymbolicLink == true || values?.isDirectory != true {
                return true
            }
        }
        return encounteredUnreadableEntry
    }

    private func execute(_ plan: NodeActionPlan) async {
        phase = .executing
        await model.executeNodePlan(confirmed: plan)
        guard !Task.isCancelled else { return }
        if let result = model.nodeActionResult, result.plan.id == plan.id {
            phase = .completed(result)
        } else {
            phase = .failed(
                title: LocalizedStringResource("Failed"),
                message: model.nodeOperationError ?? String(localized: "Failed")
            )
        }
    }

    private func completedStatus(_ result: NodeActionResult) -> BatchItemStatus {
        result.operation.batchItemStatus == .succeeded && result.postflightError != nil
            ? .partiallySucceeded : result.operation.batchItemStatus
    }

    private func hasStructuredCompletionDetail(_ result: NodeActionResult) -> Bool {
        if let items = result.operation.cleanupItems, !items.isEmpty {
            return true
        }
        guard result.postflightError == nil, result.operation.activityReason == nil else {
            return false
        }
        let detail = result.operation.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !detail.isEmpty
    }

    @ViewBuilder
    private func resultDetailView(_ result: NodeActionResult) -> some View {
        if let items = result.operation.cleanupItems, !items.isEmpty {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                NodeCleanupItemView(item: item)
            }
            if result.postflightError != nil {
                Text(ActivityItemReason.stateUnavailable.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if result.postflightError != nil {
            Text(ActivityItemReason.stateUnavailable.message)
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if let reason = result.operation.activityReason {
            Text(reason.message)
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            let detail = result.operation.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            Text(detail.isEmpty ? String(localized: result.operation.batchItemStatus.activityTitle) : detail)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}

extension NodeMaintenanceAction {
    var symbolName: String {
        switch self {
        case .verify: "checkmark.shield.fill"
        case .npmCache: "trash.fill"
        case .nodeGyp: "hammer.fill"
        case .orphanBins: "link.circle.fill"
        case .oldNode: "cube.fill"
        case .logs: "doc.text.fill"
        }
    }

    var tint: Color {
        switch self {
        case .verify: .green
        case .npmCache: .orange
        case .nodeGyp: .purple
        case .orphanBins: .pink
        case .oldNode: .teal
        case .logs: .indigo
        }
    }
}

struct NodeCleanupItemView: View {
    let item: NodeCleanupItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: item.path)
                Spacer()
                Text(title)
            }
            if let recovery { Text(recovery).foregroundStyle(.secondary) }
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }

    private var title: LocalizedStringResource {
        switch item.status {
        case .removed: LocalizedStringResource("Removed")
        case .retained: LocalizedStringResource("Retained")
        case .failed: LocalizedStringResource("Failed")
        case .notAttempted: LocalizedStringResource("Not Started")
        case .unknown: LocalizedStringResource("Removal Unverified")
        case .partial: LocalizedStringResource("Partially Completed")
        }
    }

    private var recovery: LocalizedStringResource? {
        switch item.reason {
        case .removed, .cacheCleaned: nil
        case .stateChanged: LocalizedStringResource("The item changed. Review it again before retrying.")
        case .deletionIncomplete, .cleanupFailed: LocalizedStringResource("Some contents may have been removed. Review the remaining files before retrying.")
        case .cacheCleanedVerificationFailed: LocalizedStringResource("Cache cleared, but verification failed.")
        case .previousFailure: LocalizedStringResource("An earlier item failed. Review the remaining items before retrying.")
        case .deletionFailed: LocalizedStringResource("Removal failed. Check access and review the item before retrying.")
        }
    }
}

struct CleanupScopePreview: View {
    let items: [CleanupTargetItem]
    let showSizes: Bool
    let emptyTitle: LocalizedStringResource
    let emptyDetail: LocalizedStringResource
    var blockingMessage: LocalizedStringResource? = nil

    private var totalEstimatedBytes: Int64? {
        guard showSizes else { return nil }
        let known = items.compactMap(\.estimatedBytes)
        guard !known.isEmpty else { return nil }
        return known.reduce(0, +)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if items.isEmpty {
                MaintenanceDetailWell(maxHeight: 160) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(emptyTitle)
                                .font(.body.weight(.medium))
                            Text(emptyDetail)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Text("\(items.count) Items")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if let total = totalEstimatedBytes {
                        let formatted = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
                        Text("Estimated Space: \(formatted)")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                MaintenanceDetailWell(maxHeight: 220) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(items) { item in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(verbatim: item.path)
                                    .font(.system(.callout, design: .monospaced))
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                if showSizes {
                                    Group {
                                        if let bytes = item.estimatedBytes {
                                            Text(verbatim: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                                        } else {
                                            Text("Size Unknown")
                                        }
                                    }
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                                }
                            }
                            if item.id != items.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }

            if let blockingMessage {
                Label { Text(blockingMessage) } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                .font(.callout)
            }
        }
    }
}

struct HomebrewCleanupSheet: View {
    private enum Phase {
        case preparing
        case ready(HomebrewCleanupPlan)
        case executing
        case completed(HomebrewCleanupResult)
        case failed(String)

        var isPreparing: Bool {
            if case .preparing = self { true } else { false }
        }

        var isExecuting: Bool {
            if case .executing = self { true } else { false }
        }
    }

    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .preparing
    @State private var selectedCategories: Set<HomebrewCleanupCategory> = [.outdatedAndStale]
    @State private var activeTask: Task<Void, Never>?

    private func displayedPlan(_ plan: HomebrewCleanupPlan) -> HomebrewCleanupPlan {
        plan.narrowed(to: selectedCategories)
    }

    var body: some View {
        MaintenanceModalFrame(
            title: LocalizedStringResource("Clean Homebrew Cache"),
            systemImage: "trash.fill",
            tint: .orange,
            width: 540
        ) {
            switch phase {
            case .preparing:
                Text("Checking Homebrew Cache…")
                    .foregroundStyle(.secondary)
            case .ready:
                Text("Choose which Homebrew caches to review and remove.")
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            case .executing:
                Text("Cleaning Homebrew Cache…")
                    .foregroundStyle(.secondary)
            case .completed(let result):
                let isClean = result.remainingCount == 0
                Label {
                    Text(isClean ? LocalizedStringResource("Completed") : LocalizedStringResource("Partially Completed"))
                } icon: {
                    Image(systemName: isClean ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                }
                .foregroundStyle(isClean ? .green : .orange)
            case .failed:
                Label("Failed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        } content: {
            switch phase {
            case .preparing:
                MaintenanceLoadingState(title: "Checking Homebrew Cache…")
            case .ready(let plan):
                if !plan.hasAnyCandidates {
                    CleanupScopePreview(
                        items: [],
                        showSizes: true,
                        emptyTitle: LocalizedStringResource("Nothing to Clean"),
                        emptyDetail: LocalizedStringResource("No downloaded archives or outdated cached versions were found.")
                    )
                } else {
                    let activePlan = displayedPlan(plan)
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(HomebrewCleanupCategory.allCases, id: \.self) { category in
                                cleanupCategoryRow(category, in: plan)
                            }
                        }
                        CleanupScopePreview(
                            items: activePlan.items,
                            showSizes: true,
                            emptyTitle: selectedCategories.isEmpty
                                ? LocalizedStringResource("No Categories Selected")
                                : LocalizedStringResource("Nothing in Selected Categories"),
                            emptyDetail: selectedCategories.isEmpty
                                ? LocalizedStringResource("Select at least one cache category above to review and clean.")
                                : LocalizedStringResource("No cached files were found in the selected categories.")
                        )
                    }
                }
            case .executing:
                MaintenanceLoadingState(title: "Cleaning Homebrew Cache…")
            case .completed(let result):
                MaintenanceDetailWell(maxHeight: 160) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: result.remainingCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundStyle(result.remainingCount == 0 ? .green : .orange)
                        VStack(alignment: .leading, spacing: 4) {
                            if result.remainingCount == 0 {
                                Text("Removed \(result.removedCount) items.")
                                    .font(.body.weight(.medium))
                            } else {
                                Text("Removed \(result.removedCount) items; \(result.remainingCount) remaining.")
                                    .font(.body.weight(.medium))
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            case .failed(let message):
                MaintenanceDetailWell(maxHeight: 180) {
                    Text(verbatim: message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        } footer: {
            Spacer()
            switch phase {
            case .preparing:
                Button("Cancel", role: .cancel) {
                    activeTask?.cancel()
                    activeTask = nil
                    model.homebrewOperationError = nil
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            case .executing:
                Button {} label: { Text("Removing") }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .disabled(true)
            case .ready(let plan):
                let activePlan = displayedPlan(plan)
                if !plan.hasAnyCandidates {
                    Button("OK") { dismiss() }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Remove", role: .destructive) {
                        guard case .ready(let currentPlan) = phase else { return }
                        let confirmed = displayedPlan(currentPlan)
                        guard confirmed.canExecute else { return }
                        phase = .executing
                        activeTask = Task { await execute(confirmed) }
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .disabled(model.isBusy || !activePlan.canExecute)
                }
            case .completed, .failed:
                Button("OK") { dismiss() }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .interactiveDismissDisabled(phase.isExecuting)
        .onAppear {
            guard activeTask == nil else { return }
            activeTask = Task { await start() }
        }
        .onDisappear {
            if phase.isPreparing {
                activeTask?.cancel()
            }
            if !phase.isExecuting {
                activeTask = nil
                model.homebrewOperationError = nil
            }
        }
    }

    private func start() async {
        phase = .preparing
        do {
            let plan = try await model.planHomebrewCleanup()
            guard !Task.isCancelled else { return }
            selectedCategories = plan.outdatedEntries.isEmpty ? [] : [.outdatedAndStale]
            phase = .ready(plan)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(String(localized: ActivityItemReason(error: error).message))
        }
    }

    @ViewBuilder
    private func cleanupCategoryRow(_ category: HomebrewCleanupCategory, in plan: HomebrewCleanupPlan) -> some View {
        let count = plan.entries(for: category).count
        let bytes = plan.estimatedBytes(for: category)
        let isSelected = Binding(
            get: { selectedCategories.contains(category) },
            set: { selected in
                if selected { selectedCategories.insert(category) }
                else { selectedCategories.remove(category) }
            }
        )
        Toggle(isOn: isSelected) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cleanupCategoryTitle(category))
                        .font(.callout.weight(.medium))
                    Text(cleanupCategoryDetail(category))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(count) Items")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let bytes {
                        Text(verbatim: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
        .disabled(count == 0)
    }

    private func cleanupCategoryTitle(_ category: HomebrewCleanupCategory) -> LocalizedStringResource {
        switch category {
        case .outdatedAndStale:
            LocalizedStringResource("Outdated & Stale Archives")
        case .installedDownloads:
            LocalizedStringResource("Current & Recent Package Downloads")
        }
    }

    private func cleanupCategoryDetail(_ category: HomebrewCleanupCategory) -> LocalizedStringResource {
        switch category {
        case .outdatedAndStale:
            LocalizedStringResource("Old installers from upgrades, incomplete downloads, and long-unused caches.")
        case .installedDownloads:
            LocalizedStringResource("Downloaded archives kept for currently installed or recently fetched packages. Reinstalling them later will download again.")
        }
    }

    private func execute(_ plan: HomebrewCleanupPlan) async {
        phase = .executing
        do {
            let result = try await model.executeHomebrewCleanup(plan)
            guard !Task.isCancelled else { return }
            phase = .completed(result)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(String(localized: ActivityItemReason(error: error).message))
        }
    }
}
