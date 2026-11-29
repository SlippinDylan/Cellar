import Foundation
import SwiftUI

enum TerminalPreviewTone: Equatable, Sendable {
    case plain, muted, cyan, green, yellow, red, blue, magenta, orange

    var color: Color {
        switch self {
        case .plain: Color(red: 0.90, green: 0.92, blue: 0.95)
        case .muted: Color(red: 0.56, green: 0.61, blue: 0.68)
        case .cyan: Color(red: 0.36, green: 0.80, blue: 0.89)
        case .green: Color(red: 0.45, green: 0.82, blue: 0.49)
        case .yellow: Color(red: 0.93, green: 0.78, blue: 0.40)
        case .red: Color(red: 0.94, green: 0.43, blue: 0.43)
        case .blue: Color(red: 0.42, green: 0.64, blue: 0.98)
        case .magenta: Color(red: 0.78, green: 0.56, blue: 0.93)
        case .orange: Color(red: 0.95, green: 0.61, blue: 0.32)
        }
    }
}

struct TerminalPreviewSegment: Equatable, Sendable {
    let text: String
    var tone: TerminalPreviewTone = .plain
    var isBold: Bool = false
    var badgeTone: TerminalPreviewTone? = nil
    var isFullWidthRule: Bool = false
}

struct TerminalThemePreviewSpec: Equatable, Sendable {
    let lines: [[TerminalPreviewSegment]]
}

enum OhMyZshThemePreview {
    private static let maxThemeFileBytes = 16 * 1024

    static func preview(theme: String, ohMyZshPath: String?, fileManager: FileManager = .default) -> TerminalThemePreviewSpec {
        let key = theme.lowercased()
        if let ohMyZshPath, !ohMyZshPath.isEmpty,
           let custom = readStaticThemePreview(named: theme, ohMyZshPath: ohMyZshPath, subpaths: [["custom", "themes"]]) {
            return custom
        }
        if let builtIn = builtInRecipes[key] {
            return builtIn
        }
        if let ohMyZshPath, !ohMyZshPath.isEmpty,
           let parsed = readStaticThemePreview(named: theme, ohMyZshPath: ohMyZshPath, subpaths: [["themes"]]) {
            return parsed
        }
        return defaultRecipe
    }

    static func parseThemeSource(_ source: String) -> TerminalThemePreviewSpec? {
        guard let promptExpr = extractPromptExpression(from: source) else { return nil }
        let rawLines = promptExpr.components(separatedBy: .newlines)
        var renderedLines: [[TerminalPreviewSegment]] = []
        for rawLine in rawLines.prefix(3) {
            let segments = tokenizeZshPromptLine(rawLine)
            if !segments.isEmpty {
                renderedLines.append(segments)
            }
        }
        guard !renderedLines.isEmpty else { return nil }
        return TerminalThemePreviewSpec(lines: renderedLines)
    }

    private static func readStaticThemePreview(
        named theme: String,
        ohMyZshPath: String,
        subpaths: [[String]]
    ) -> TerminalThemePreviewSpec? {
        guard !theme.isEmpty, !theme.contains("/"), !theme.contains(".."), !theme.contains("\0") else { return nil }
        let rootURL = URL(filePath: ohMyZshPath, directoryHint: .isDirectory).resolvingSymlinksInPath().standardizedFileURL
        let rootFD = open(rootURL.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard rootFD >= 0 else { return nil }
        defer { close(rootFD) }

        let fileName = "\(theme).zsh-theme"
        for directories in subpaths {
            guard let content = readRegularFile(relativeDirectories: directories, fileName: fileName, rootFD: rootFD) else { continue }
            if let parsed = parseThemeSource(content) {
                return parsed
            }
        }
        return nil
    }

    private static func readRegularFile(relativeDirectories: [String], fileName: String, rootFD: Int32) -> String? {
        var currentFD = dup(rootFD)
        guard currentFD >= 0 else { return nil }

        for directory in relativeDirectories {
            let nextFD = openat(currentFD, directory, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            close(currentFD)
            guard nextFD >= 0 else { return nil }
            currentFD = nextFD
        }

        let leafFD = openat(currentFD, fileName, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        close(currentFD)
        guard leafFD >= 0 else { return nil }

        var info = stat()
        guard fstat(leafFD, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            close(leafFD)
            return nil
        }
        let handle = FileHandle(fileDescriptor: leafFD, closeOnDealloc: true)
        guard let data = try? handle.read(upToCount: maxThemeFileBytes) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func extractPromptExpression(from source: String) -> String? {
        let lines = source.components(separatedBy: .newlines)
        for index in lines.indices {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#") else { continue }
            for prefix in ["PROMPT=", "PS1=", "PROMPT+="] {
                guard let range = trimmed.range(of: prefix), range.lowerBound == trimmed.startIndex else { continue }
                var body = String(trimmed[range.upperBound...])
                guard let quote = body.first, quote == "\"" || quote == "'" else {
                    return body
                }
                body.removeFirst()
                if let endQuote = findUnescapedQuote(quote, in: body) {
                    return String(body[..<endQuote])
                }
                var collected = body
                var cursor = index + 1
                while cursor < lines.count && cursor < index + 4 {
                    let nextLine = lines[cursor]
                    if let endQuote = findUnescapedQuote(quote, in: nextLine) {
                        collected += "\n" + String(nextLine[..<endQuote])
                        return collected
                    }
                    collected += "\n" + nextLine
                    cursor += 1
                }
                return collected
            }
        }
        return nil
    }

    private static func findUnescapedQuote(_ quote: Character, in text: String) -> String.Index? {
        var escaped = false
        for idx in text.indices {
            let ch = text[idx]
            if escaped { escaped = false; continue }
            if ch == "\\" { escaped = true; continue }
            if ch == quote { return idx }
        }
        return nil
    }

    private static func tokenizeZshPromptLine(_ line: String) -> [TerminalPreviewSegment] {
        var text = line
        let trimmedRaw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedRaw.contains("afmagic_dashes")
            || trimmedRaw.range(of: "^[-=─━]{4,}$", options: .regularExpression) != nil {
            return [.init(text: "-", tone: .muted, isFullWidthRule: true)]
        }

        let replacements: [(String, String)] = [
            ("%\\{.*?%\\}", ""),
            ("\\$\\{[^}]*\\}", ""),
            ("\\$'", ""),
            ("\\\\\\$", "$"),
            ("%n", "user"),
            ("%m", "mac"),
            ("%M", "mac.local"),
            ("%~", "~/Projects/Cellar"),
            ("%c", "Cellar"),
            ("%1~", "Cellar"),
            ("%/", "~/Projects/Cellar"),
            ("%d", "~/Projects/Cellar"),
            ("%#", "%"),
            ("\\$\\(git_prompt_info\\)", " git:(main)"),
            ("\\$\\(git_prompt_short_sha\\)", "a1b2c3"),
            ("\\$\\(current_dir\\)", "Cellar"),
            ("\\$\\(ruby_prompt_info\\)", ""),
            ("\\$\\(hg_prompt_info\\)", ""),
            ("\\$\\(prompt_header\\)", "user@mac "),
            ("\\$\\(prompt_context\\)", "~/Projects/Cellar "),
            ("\\$\\(_user_host\\)", "user@mac "),
            ("\\$\\(toon\\)", "Cellar "),
            ("\\$\\([a-zA-Z0-9_]+\\)", ""),
            ("%\\*|%T|%@", "12:30"),
            ("%\\?", "0"),
        ]
        var activeTone: TerminalPreviewTone = .plain
        var isBold = false
        if text.contains("cyan") { activeTone = .cyan }
        else if text.contains("green") { activeTone = .green }
        else if text.contains("yellow") { activeTone = .yellow }
        else if text.contains("blue") { activeTone = .blue }
        else if text.contains("magenta") { activeTone = .magenta }
        else if text.contains("red") { activeTone = .red }
        if text.contains("%B") { isBold = true }

        text = text.replacingOccurrences(of: "%F\\{[a-zA-Z0-9_]+\\}", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "%K\\{[a-zA-Z0-9_]+\\}", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "%[BbFfKkUuSs]", with: "", options: .regularExpression)
        for (pattern, replacement) in replacements {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        text = text.replacingOccurrences(of: "\\$fg(_bold|_no_bold)?\\[[a-z]+\\]|\\$reset_color", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "%\\([^)]+\\)", with: "➜", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        return [.init(text: text, tone: activeTone, isBold: isBold)]
    }

    private static let defaultRecipe = TerminalThemePreviewSpec(lines: [
        [
            .init(text: "➜  ", tone: .green, isBold: true),
            .init(text: "Cellar ", tone: .cyan, isBold: true),
            .init(text: "git:(", tone: .blue, isBold: true),
            .init(text: "main", tone: .red),
            .init(text: ")", tone: .blue, isBold: true),
        ]
    ])

    private static let builtInRecipes: [String: TerminalThemePreviewSpec] = [
        "robbyrussell": .init(lines: [[
            .init(text: "➜  ", tone: .green, isBold: true),
            .init(text: "Cellar ", tone: .cyan, isBold: true),
            .init(text: "git:(", tone: .blue, isBold: true),
            .init(text: "main", tone: .red),
            .init(text: ") ", tone: .blue, isBold: true),
            .init(text: "✗", tone: .yellow),
        ]]),
        "agnoster": .init(lines: [[
            .init(text: " user@mac ", tone: .plain, badgeTone: .muted),
            .init(text: " ~/Cellar ", tone: .plain, badgeTone: .blue),
            .init(text: "  main ± ", tone: .plain, isBold: true, badgeTone: .green),
        ]]),
        "af-magic": .init(lines: [
            [.init(text: "-", tone: .muted, isFullWidthRule: true)],
            [.init(text: "~/Projects/Cellar ", tone: .blue), .init(text: "(main*)", tone: .cyan)],
            [.init(text: "» ", tone: .muted)],
        ]),
        "bira": .init(lines: [
            [.init(text: "╭─", tone: .plain), .init(text: "user@mac ", tone: .green, isBold: true), .init(text: "~/Projects/Cellar ", tone: .blue), .init(text: "‹main*›", tone: .yellow)],
            [.init(text: "╰─", tone: .plain), .init(text: "➤ ", tone: .plain, isBold: true)],
        ]),
        "bureau": .init(lines: [
            [.init(text: "-", tone: .muted, isFullWidthRule: true)],
            [.init(text: "~/Projects/Cellar ", tone: .cyan), .init(text: "±main", tone: .green)],
            [.init(text: "> ", tone: .plain)],
        ]),
        "cloud": .init(lines: [[
            .init(text: "☁  ", tone: .cyan),
            .init(text: "Cellar ", tone: .cyan, isBold: true),
            .init(text: "[", tone: .blue),
            .init(text: "main", tone: .green),
            .init(text: "] ", tone: .blue),
            .init(text: "⚡", tone: .yellow),
        ]]),
        "crunch": .init(lines: [[
            .init(text: "{12:30} ", tone: .muted),
            .init(text: "~/Cellar ", tone: .green),
            .init(text: "(main) ", tone: .cyan),
            .init(text: "»", tone: .red, isBold: true),
        ]]),
        "cypher": .init(lines: [[
            .init(text: "Cellar", tone: .blue, isBold: true),
            .init(text: " | ", tone: .muted),
            .init(text: "main", tone: .red),
            .init(text: " > ", tone: .green, isBold: true),
        ]]),
        "dallas": .init(lines: [[
            .init(text: "user ", tone: .green),
            .init(text: "in ", tone: .muted),
            .init(text: "~/Cellar ", tone: .cyan),
            .init(text: "on ", tone: .muted),
            .init(text: "main ", tone: .yellow),
            .init(text: "$", tone: .plain),
        ]]),
        "dieter": .init(lines: [[
            .init(text: "12:30 ", tone: .green),
            .init(text: "Cellar ", tone: .blue, isBold: true),
            .init(text: "main*", tone: .yellow),
            .init(text: " $ ", tone: .plain),
        ]]),
        "dst": .init(lines: [[
            .init(text: "12:30 ", tone: .yellow),
            .init(text: "Cellar ", tone: .green),
            .init(text: "(main) ", tone: .cyan),
            .init(text: "% ", tone: .plain),
        ]]),
        "eastwood": .init(lines: [[
            .init(text: "[main] ", tone: .yellow),
            .init(text: "~/Projects/Cellar ", tone: .cyan),
            .init(text: "$ ", tone: .plain),
        ]]),
        "fino": .init(lines: [
            [.init(text: "user ", tone: .cyan), .init(text: "at ", tone: .muted), .init(text: "mac ", tone: .green), .init(text: "in ", tone: .muted), .init(text: "~/Cellar ", tone: .yellow), .init(text: "on main", tone: .magenta)],
            [.init(text: "╰─○ ", tone: .plain)],
        ]),
        "fishy": .init(lines: [[
            .init(text: "user@mac ", tone: .green),
            .init(text: "~/P/Cellar ", tone: .cyan),
            .init(text: "git:(main) ", tone: .yellow),
            .init(text: ">", tone: .plain),
        ]]),
        "fox": .init(lines: [[
            .init(text: "[ ", tone: .cyan),
            .init(text: "user@mac", tone: .blue, isBold: true),
            .init(text: " : ", tone: .muted),
            .init(text: "~/Cellar", tone: .green),
            .init(text: " ] ", tone: .cyan),
            .init(text: "git:(main)", tone: .red),
        ]]),
        "gallois": .init(lines: [[
            .init(text: "[Cellar] ", tone: .cyan),
            .init(text: "git:(", tone: .muted),
            .init(text: "main", tone: .green),
            .init(text: ") ", tone: .muted),
            .init(text: "➜ ", tone: .red),
        ]]),
        "gnzh": .init(lines: [
            [.init(text: "┌─[", tone: .green), .init(text: "user@mac", tone: .cyan), .init(text: "]─[", tone: .green), .init(text: "~/Cellar", tone: .yellow), .init(text: "]─[", tone: .green), .init(text: "main", tone: .red), .init(text: "]", tone: .green)],
            [.init(text: "└─▪ ", tone: .green)],
        ]),
        "half-life": .init(lines: [[
            .init(text: "user ", tone: .orange, isBold: true),
            .init(text: "in ", tone: .muted),
            .init(text: "~/Cellar ", tone: .green),
            .init(text: "git:(main) ", tone: .yellow),
            .init(text: "λ ", tone: .red, isBold: true),
        ]]),
        "jonathan": .init(lines: [
            [.init(text: "┌──(", tone: .muted), .init(text: "user@mac", tone: .cyan), .init(text: ")──(", tone: .muted), .init(text: "~/Cellar", tone: .green), .init(text: ")", tone: .muted)],
            [.init(text: "└─> ", tone: .yellow)],
        ]),
        "kafeitu": .init(lines: [
            [.init(text: "user ", tone: .red), .init(text: "@ ", tone: .muted), .init(text: "mac ", tone: .yellow), .init(text: "in ~/Cellar ", tone: .green), .init(text: "git:(main)", tone: .cyan)],
            [.init(text: "# ", tone: .plain)],
        ]),
        "kiwi": .init(lines: [[
            .init(text: "user ", tone: .green, isBold: true),
            .init(text: "~/Cellar ", tone: .cyan),
            .init(text: "(main) ", tone: .magenta),
            .init(text: "❯ ", tone: .green),
        ]]),
        "lambda": .init(lines: [[
            .init(text: "λ ", tone: .yellow, isBold: true),
            .init(text: "~/Cellar ", tone: .cyan),
            .init(text: "main", tone: .green),
            .init(text: " ✗ ", tone: .red),
        ]]),
        "minimal": .init(lines: [[
            .init(text: "~/Cellar ", tone: .plain),
            .init(text: "git:(main) ", tone: .muted),
            .init(text: "» ", tone: .cyan),
        ]]),
        "mrtazz": .init(lines: [[
            .init(text: "user@mac ", tone: .green),
            .init(text: "~/Cellar ", tone: .blue),
            .init(text: "[main] ", tone: .yellow),
            .init(text: "$ ", tone: .plain),
        ]]),
        "muse": .init(lines: [[
            .init(text: "Cellar ", tone: .cyan, isBold: true),
            .init(text: "git:(", tone: .blue),
            .init(text: "main", tone: .red),
            .init(text: ") ", tone: .blue),
            .init(text: "✗ ", tone: .yellow),
        ]]),
        "nanotech": .init(lines: [[
            .init(text: "[12:30] ", tone: .muted),
            .init(text: "user:", tone: .cyan),
            .init(text: "Cellar ", tone: .green),
            .init(text: "git:(main) ", tone: .yellow),
            .init(text: "$ ", tone: .plain),
        ]]),
        "norm": .init(lines: [[
            .init(text: "➜ ", tone: .green),
            .init(text: "user@mac ", tone: .cyan),
            .init(text: "Cellar ", tone: .blue),
            .init(text: "(main) ", tone: .red),
        ]]),
        "pygmalion": .init(lines: [[
            .init(text: "user@mac:", tone: .magenta),
            .init(text: "~/Cellar ", tone: .cyan),
            .init(text: "main* ", tone: .green),
            .init(text: "⚡ ", tone: .yellow),
        ]]),
        "refined": .init(lines: [
            [.init(text: "~/Projects/Cellar ", tone: .blue), .init(text: "main*", tone: .muted)],
            [.init(text: "❯ ", tone: .magenta, isBold: true)],
        ]),
        "rkj": .init(lines: [
            [.init(text: "┌─[", tone: .blue), .init(text: "user@mac", tone: .red), .init(text: "]─[~/Cellar]", tone: .blue)],
            [.init(text: "└─╼ ", tone: .blue), .init(text: "$ ", tone: .plain)],
        ]),
        "sammy": .init(lines: [[
            .init(text: "user@mac ", tone: .green),
            .init(text: "Cellar ", tone: .cyan),
            .init(text: "(main) ", tone: .yellow),
            .init(text: "» ", tone: .plain),
        ]]),
        "simple": .init(lines: [[
            .init(text: "Cellar ", tone: .blue, isBold: true),
            .init(text: "git:(", tone: .muted),
            .init(text: "main", tone: .red),
            .init(text: ") ", tone: .muted),
            .init(text: "$ ", tone: .plain),
        ]]),
        "sorin": .init(lines: [[
            .init(text: "Cellar ", tone: .cyan, isBold: true),
            .init(text: "❯", tone: .red),
            .init(text: "❯", tone: .yellow),
            .init(text: "❯ ", tone: .green),
            .init(text: "git:(main)", tone: .magenta),
        ]]),
        "steeef": .init(lines: [
            [.init(text: "user ", tone: .magenta), .init(text: "at ", tone: .muted), .init(text: "mac ", tone: .yellow), .init(text: "in ", tone: .muted), .init(text: "~/Cellar ", tone: .green), .init(text: "(main)", tone: .cyan)],
            [.init(text: "$ ", tone: .plain)],
        ]),
        "strug": .init(lines: [
            [.init(text: "user@mac:", tone: .green), .init(text: "~/Projects/Cellar ", tone: .blue), .init(text: "(main)", tone: .red)],
            [.init(text: "$ ", tone: .plain)],
        ]),
        "sunrise": .init(lines: [
            [.init(text: "user@mac ", tone: .yellow), .init(text: "~/Projects/Cellar ", tone: .orange), .init(text: "[main]", tone: .red)],
            [.init(text: "» ", tone: .yellow, isBold: true)],
        ]),
        "ys": .init(lines: [
            [.init(text: "# ", tone: .blue), .init(text: "user ", tone: .cyan), .init(text: "@ ", tone: .plain), .init(text: "mac ", tone: .green), .init(text: "in ", tone: .plain), .init(text: "~/Cellar ", tone: .yellow, isBold: true), .init(text: "on git:main", tone: .magenta)],
            [.init(text: "$ ", tone: .red, isBold: true)],
        ]),
    ]
}
