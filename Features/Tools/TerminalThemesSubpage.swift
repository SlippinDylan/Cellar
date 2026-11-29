import SwiftUI

struct TerminalThemesSubpage: View {
    private struct PreviewCacheKey: Equatable {
        let ohMyZshPath: String?
        let availableThemes: [String]
        let currentTheme: String
    }

    @ObservedObject var model: AppModel
    @ObservedObject var toolbarState: MaintenanceToolbarState
    @State private var previewCache: [String: TerminalThemePreviewSpec] = [:]
    @State private var isDismissed = false
    @State private var prepareTask: Task<Void, Never>?

    private let columns = [
        GridItem(.flexible(), spacing: AppLayout.cardSpacing, alignment: .top),
        GridItem(.flexible(), spacing: AppLayout.cardSpacing, alignment: .top)
    ]

    init(model: AppModel, toolbarState: MaintenanceToolbarState = MaintenanceToolbarState()) {
        self.model = model
        _toolbarState = ObservedObject(wrappedValue: toolbarState)
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: AppLayout.spacing) {
                    if let shell = model.shell, shell.ohMyZshInstalled {
                        let themes = filteredThemes(for: shell)
                        if themes.isEmpty {
                            ContentUnavailableView(
                                "No Matching Themes",
                                systemImage: "paintbrush"
                            )
                            .frame(maxWidth: .infinity, minHeight: max(220, viewport.size.height - 100))
                        } else {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: AppLayout.cardSpacing) {
                                ForEach(themes, id: \.self) { themeName in
                                    ThemePreviewCard(
                                        themeName: themeName,
                                        isCurrent: themeName == shell.currentTheme,
                                        preview: previewCache[themeName] ?? OhMyZshThemePreview.preview(theme: themeName, ohMyZshPath: nil),
                                        isBusy: model.isBusy
                                    ) {
                                        prepareThemeSelection(theme: themeName)
                                    }
                                }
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
        .onAppear { isDismissed = false }
        .onDisappear {
            isDismissed = true
            prepareTask?.cancel()
            prepareTask = nil
            model.terminalConfigurationPlan = nil
            model.dismissShellFeedback()
        }
        .task(id: themeCacheKey) {
            guard let shell = model.shell, shell.ohMyZshInstalled else {
                previewCache = [:]
                return
            }
            let themes = allThemes(for: shell)
            let ohMyZshPath = shell.ohMyZshPath
            let worker = Task.detached(priority: .utility) {
                var result: [String: TerminalThemePreviewSpec] = [:]
                result.reserveCapacity(themes.count)
                for theme in themes {
                    if Task.isCancelled { return [String: TerminalThemePreviewSpec]() }
                    if result[theme] == nil {
                        result[theme] = OhMyZshThemePreview.preview(theme: theme, ohMyZshPath: ohMyZshPath)
                    }
                }
                return result
            }
            let loaded = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            previewCache = loaded
        }
        .modifier(TerminalConfigurationPresentation(model: model))
    }

    private func prepareThemeSelection(theme: String) {
        prepareTask?.cancel()
        let previousPlanID = model.terminalConfigurationPlan?.id
        prepareTask = Task {
            defer { prepareTask = nil }
            await model.prepareTerminalConfiguration(plugins: nil, theme: theme)
            if isDismissed || Task.isCancelled {
                if let published = model.terminalConfigurationPlan, published.id != previousPlanID {
                    model.terminalConfigurationPlan = nil
                }
                model.dismissShellFeedback()
            }
        }
    }

    private var themeCacheKey: PreviewCacheKey? {
        guard let shell = model.shell, shell.ohMyZshInstalled else { return nil }
        return PreviewCacheKey(ohMyZshPath: shell.ohMyZshPath, availableThemes: shell.availableThemes, currentTheme: shell.currentTheme)
    }

    static func orderedThemes(availableThemes: [String], currentTheme: String) -> [String] {
        var seen = Set<String>()
        var all: [String] = []
        if !currentTheme.isEmpty, seen.insert(currentTheme).inserted {
            all.append(currentTheme)
        }
        for theme in availableThemes where seen.insert(theme).inserted {
            all.append(theme)
        }
        return all
    }

    private func allThemes(for shell: ShellStatus) -> [String] {
        Self.orderedThemes(availableThemes: shell.availableThemes, currentTheme: shell.currentTheme)
    }

    private func filteredThemes(for shell: ShellStatus) -> [String] {
        let all = allThemes(for: shell)
        let query = toolbarState.themeSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return all }
        return all.filter { $0.localizedCaseInsensitiveContains(query) }
    }
}

private struct ThemePreviewCard: View {
    let themeName: String
    let isCurrent: Bool
    let preview: TerminalThemePreviewSpec
    let isBusy: Bool
    let selectTheme: () -> Void

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(verbatim: themeName)
                        .font(.headline.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    if isCurrent {
                        Text("Active")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.blue)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.blue.opacity(0.14), in: Capsule())
                            .fixedSize()
                    } else {
                        Button("Switch", action: selectTheme)
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .disabled(isBusy)
                            .accessibilityLabel(Text("Switch to \(themeName)"))
                    }
                }

                TerminalMiniPreviewBox(preview: preview)
            }
            .padding(4)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct TerminalMiniPreviewBox: View {
    private static let previewSampleCommand = "git status"
    let preview: TerminalThemePreviewSpec

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(Color.red.opacity(0.75)).frame(width: 7, height: 7)
                Circle().fill(Color.yellow.opacity(0.75)).frame(width: 7, height: 7)
                Circle().fill(Color.green.opacity(0.75)).frame(width: 7, height: 7)
                Spacer(minLength: 0)
            }
            .padding(.bottom, 2)

            ForEach(Array(preview.lines.enumerated()), id: \.offset) { index, line in
                lineView(line, isLast: index == preview.lines.count - 1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84, alignment: .topLeading)
        .background(Color(red: 0.11, green: 0.12, blue: 0.14), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func lineView(_ line: [TerminalPreviewSegment], isLast: Bool) -> some View {
        if line.count == 1, let rule = line.first, rule.isFullWidthRule {
            TerminalDividerRule()
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(rule.tone.color.opacity(0.65))
                .frame(height: 6)
        } else {
            HStack(spacing: 2) {
                ForEach(Array(line.enumerated()), id: \.offset) { _, segment in
                    segmentView(segment)
                }
                if isLast {
                    Text(verbatim: Self.previewSampleCommand)
                        .foregroundStyle(Color.white.opacity(0.88))
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.72))
                        .frame(width: 5, height: 11)
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 11, design: .monospaced))
            .lineLimit(1)
        }
    }

    private func segmentView(_ segment: TerminalPreviewSegment) -> some View {
        let base = Text(verbatim: segment.text)
            .fontWeight(segment.isBold ? .semibold : .regular)
            .foregroundStyle(segment.tone.color)
        return Group {
            if let badgeTone = segment.badgeTone {
                base
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(badgeTone.color.opacity(0.28), in: RoundedRectangle(cornerRadius: 3))
            } else {
                base
            }
        }
    }
}

private struct TerminalDividerRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
