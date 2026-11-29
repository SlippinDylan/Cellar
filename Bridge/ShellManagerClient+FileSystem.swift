import Darwin
import Foundation

extension ShellManagerClient {
    // MARK: - Pure Configuration File Transformations

    static func applyZshrcUpdate(_ contents: Data, request: ShellActionRequest) throws -> Data {
        guard let text = String(data: contents, encoding: .utf8) else {
            throw BridgeError.invalidOutput("Invalid UTF-8 shell configuration")
        }
        var lines = splitLines(text)
        switch request.action {
        case .setPlugins:
            let names = normalizedPluginNames(from: request.subject)
            let replacement = "plugins=(\(names.joined(separator: " ")))"
            lines = try removeManagedBlock(named: "plugins", from: lines)
            lines = try replaceOrInsertPlugins(replacement, in: lines)
        case .switchTheme:
            let replacement = "ZSH_THEME=\"\(request.subject)\""
            lines = try removeManagedBlock(named: "theme", from: lines)
            lines = replaceOrInsertTheme(replacement, in: lines)
        default:
            throw BridgeError.managerFailure(code: "unsupported-configuration", detail: nil)
        }
        return Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    static func updatedZshenvForTidy(_ existing: Data?, cacheRelativePath: String = ".cache/zsh") throws -> Data {
        let text: String
        if let existing {
            guard let decoded = String(data: existing, encoding: .utf8) else {
                throw BridgeError.invalidOutput("Invalid UTF-8 shell configuration")
            }
            text = decoded
        } else {
            text = ""
        }
        var lines = splitLines(text).filter { !isCompdumpConfigLine($0) }
        while lines.last == "" { lines.removeLast() }
        if !lines.isEmpty { lines.append("") }
        lines.append(compdumpComment)
        lines.append("export ZSH_COMPDUMP=\"$HOME/\(cacheRelativePath)/.zcompdump-$HOST\"")
        return Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    static func validTidyDirectoryInput(_ raw: String, homeURL: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        (try? resolveUserHomeDirectoryInput(raw, homeURL: homeURL)) != nil
    }

    static func resolveUserHomeDirectoryInput(_ raw: String, homeURL: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> (url: URL, relativeSubpath: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        }
        let forbidden = CharacterSet(charactersIn: "\"'$`\\;|&<>()*?").union(.controlCharacters)
        guard trimmed.rangeOfCharacter(from: forbidden) == nil else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        }

        let canonicalHome = homeURL.standardizedFileURL
        let homePath = canonicalHome.path
        let rawURL: URL
        if trimmed == "~" {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        } else if trimmed.hasPrefix("~/") {
            let suffix = String(trimmed.dropFirst(2))
            guard !suffix.isEmpty, !suffix.split(separator: "/").contains("..") else {
                throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
            }
            rawURL = canonicalHome.appending(path: suffix)
        } else if trimmed.hasPrefix("/") {
            guard !trimmed.split(separator: "/").contains("..") else {
                throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
            }
            rawURL = URL(filePath: trimmed)
        } else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        }

        let resolved = rawURL.standardizedFileURL
        guard resolved.path.hasPrefix(homePath + "/") else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        }
        let relative = String(resolved.path.dropFirst(homePath.count + 1))
        let components = relative.split(separator: "/")
        guard !relative.isEmpty, !components.contains(".."), let first = components.first else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        }
        let reservedRoots: Set<Substring> = [".zshenv", ".zshrc", ".zprofile", ".zprofile.bak", ".zlogin", ".zlogout", ".oh-my-zsh"]
        guard !reservedRoots.contains(first),
              !first.hasPrefix(".zcompdump"),
              !first.hasPrefix(".zshrc.backup-"),
              !first.hasPrefix(".zshrc.backup."),
              !first.hasPrefix(".zprofile.backup-"),
              !first.hasPrefix(".zprofile.backup.") else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
        }
        return (resolved, relative)
    }

    static func cleanedZshrcForTidy(_ contents: Data) throws -> Data {
        guard let text = String(data: contents, encoding: .utf8) else {
            throw BridgeError.invalidOutput("Invalid UTF-8 shell configuration")
        }
        var lines = splitLines(text)
        lines = try removeManagedBlock(named: "compdump", from: lines)
        lines = lines.filter { !isCompdumpConfigLine($0) }
        while lines.last == "" { lines.removeLast() }
        return lines.isEmpty ? Data() : Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    private static func isCompdumpConfigLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed == compdumpComment || trimmed.hasPrefix("export ZSH_COMPDUMP=") || trimmed.hasPrefix("ZSH_COMPDUMP=")
    }

    private static func splitLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let parts = text.components(separatedBy: "\n")
        return text.hasSuffix("\n") ? Array(parts.dropLast()) : parts
    }

    private static func normalizedPluginNames(from csv: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in csv.split(separator: ",") {
            let name = String(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, seen.insert(name).inserted { result.append(name) }
        }
        if !seen.contains("git") { result.insert("git", at: 0) }
        return result
    }

    private static func removeManagedBlock(named kind: String, from lines: [String]) throws -> [String] {
        let start = "# >>> omz-manager \(kind) >>>"
        let end = "# <<< omz-manager \(kind) <<<"
        var output: [String] = []
        var skipping = false
        for line in lines {
            if line == start {
                guard !skipping else { throw BridgeError.managerFailure(code: "invalid-managed-block", detail: nil) }
                skipping = true
            } else if line == end {
                guard skipping else { throw BridgeError.managerFailure(code: "invalid-managed-block", detail: nil) }
                skipping = false
            } else if !skipping {
                output.append(line)
            }
        }
        guard !skipping else { throw BridgeError.managerFailure(code: "invalid-managed-block", detail: nil) }
        return output
    }

    private static func ohMyZshSourceIndex(in lines: [String]) -> Int? {
        lines.firstIndex { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#") else { return false }
            return trimmed.contains("oh-my-zsh.sh") && (trimmed.hasPrefix("source ") || trimmed.hasPrefix(". "))
        }
    }

    private static func replaceOrInsertTheme(_ replacement: String, in lines: [String]) -> [String] {
        var result = lines
        // Zsh evaluates the last assignment, so update the last active ZSH_THEME line.
        if let index = result.lastIndex(where: { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return !trimmed.hasPrefix("#") && (trimmed.hasPrefix("ZSH_THEME=") || trimmed.hasPrefix("export ZSH_THEME="))
        }) {
            result[index] = replacement
            return result
        }
        if let sourceIndex = ohMyZshSourceIndex(in: result) {
            result.insert(replacement, at: sourceIndex)
        } else {
            result.append(replacement)
        }
        return result
    }

    private static func replaceOrInsertPlugins(_ replacement: String, in lines: [String]) throws -> [String] {
        var result = lines
        if let startIndex = result.lastIndex(where: { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#"), trimmed.hasPrefix("plugins=") else { return false }
            let afterEquals = trimmed.dropFirst("plugins=".count).trimmingCharacters(in: .whitespaces)
            return afterEquals.hasPrefix("(")
        }) {
            var endIndex: Int?
            for idx in startIndex..<result.count {
                let code = result[idx].split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
                if code.contains(")") {
                    endIndex = idx
                    break
                }
            }
            guard let endIndex else {
                throw BridgeError.managerFailure(code: "shell-init-ambiguous", detail: "Unterminated plugins=( declaration in .zshrc")
            }
            result.replaceSubrange(startIndex...endIndex, with: [replacement])
            return result
        }
        if let sourceIndex = ohMyZshSourceIndex(in: result) {
            result.insert(replacement, at: sourceIndex)
        } else {
            result.append(replacement)
        }
        return result
    }

    // MARK: - Filesystem & Validation Helpers

    var homeURL: URL {
        guard let home = environmentResolver.environment()["HOME"] else {
            preconditionFailure("Shell environment requires HOME")
        }
        return URL(filePath: home)
    }

    var zshrcURL: URL { homeURL.appending(path: ".zshrc") }
    var zshenvURL: URL { homeURL.appending(path: ".zshenv") }
    private var zshDirectoryURL: URL { homeURL.appending(path: ".zsh") }
    var backupDirectoryURL: URL { zshDirectoryURL.appending(path: "backups") }
    var cacheDirectoryURL: URL { homeURL.appending(path: ".cache/zsh") }

    func regularZshrcContents() throws -> Data {
        try ShellConfigurationFile.read(at: zshrcURL).contents
    }

    func readOptionalConfigurationFile(at url: URL, symlinkCode: String) throws -> ShellConfigurationFile? {
        var metadata = stat()
        guard lstat(url.path, &metadata) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard metadata.st_mode & S_IFMT == S_IFREG else {
            throw BridgeError.managerFailure(code: symlinkCode, detail: nil)
        }
        return try ShellConfigurationFile.read(at: url)
    }

    func filesMatch(_ lhs: ShellConfigurationFile?, _ rhs: ShellConfigurationFile?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (a?, b?): return a.matches(b)
        default: return false
        }
    }

    // Pin the directory used by the mutation and reject links at every step below HOME.
    private func openTidyDirectory(_ url: URL) throws -> Int32 {
        let components = url.pathComponents
        guard let home = [homeURL.pathComponents, homeURL.standardizedFileURL.pathComponents]
            .first(where: { components.starts(with: $0) }) else {
            throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: url.path)
        }
        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        var fd = open(homeURL.path, flags)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        for component in components.dropFirst(home.count) {
            let child = openat(fd, component, flags)
            let code = errno
            close(fd)
            guard child >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO) }
            var directory = stat()
            guard fstat(child, &directory) == 0, directory.st_uid == getuid(), directory.st_mode & 0o022 == 0 else {
                close(child)
                throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: url.path)
            }
            fd = child
        }
        return fd
    }

    func removeRegularFile(_ candidate: TidyCandidate) throws {
        let parent = try openTidyDirectory(candidate.url.deletingLastPathComponent())
        defer { close(parent) }
        // Stage by exclusive rename so a replacement racing the check is never unlinked.
        let staged = ".cellar-tidy-" + UUID().uuidString
        try candidate.rename(from: parent, to: parent, named: staged)
        guard unlinkat(parent, staged, 0) == 0 else {
            let error = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            try candidate.restore(from: parent, named: staged, to: parent)
            throw error
        }
    }

    func moveBackup(_ candidate: TidyCandidate, to directory: URL) throws -> URL {
        let parent = try openTidyDirectory(candidate.url.deletingLastPathComponent())
        defer { close(parent) }
        let target = try openTidyDirectory(directory)
        defer { close(target) }
        let name = candidate.url.lastPathComponent
        do {
            try candidate.rename(from: parent, to: target, named: name)
        } catch let error as POSIXError where error.code == .EEXIST {
            throw BridgeError.managerFailure(code: "tidy-backup-collision", detail: directory.appending(path: name).path)
        }
        return directory.appending(path: name)
    }

    func pathExistsNoFollow(at url: URL) -> Bool {
        var metadata = stat()
        return lstat(url.path, &metadata) == 0
    }

    func ensureDirectory(_ url: URL) throws {
        // Verify each ancestor under HOME is a real directory owned by the current user and not world-writable.
        let canonicalHome = homeURL.standardizedFileURL
        let homePath = canonicalHome.path
        let targetPath = url.standardizedFileURL.path
        let currentUID = getuid()
        if targetPath.hasPrefix(homePath + "/") {
            let relative = String(targetPath.dropFirst(homePath.count + 1))
            var cursor = canonicalHome
            for component in relative.split(separator: "/") {
                cursor = cursor.appending(path: String(component))
                var metadata = stat()
                if lstat(cursor.path, &metadata) == 0 {
                    guard metadata.st_mode & S_IFMT == S_IFDIR,
                          metadata.st_uid == currentUID,
                          (metadata.st_mode & 0o022) == 0 else {
                        throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
                    }
                } else if errno == ENOENT {
                    try FileManager.default.createDirectory(at: cursor, withIntermediateDirectories: false)
                } else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            }
            return
        }
        var metadata = stat()
        if lstat(url.path, &metadata) == 0 {
            guard metadata.st_mode & S_IFMT == S_IFDIR,
                  metadata.st_uid == currentUID,
                  (metadata.st_mode & 0o022) == 0 else {
                throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
            }
            return
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func createBackup(of contents: Data, named prefix: String, in directory: URL) throws -> URL {
        try ensureDirectory(directory)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let baseName = "\(prefix).backup-\(formatter.string(from: Date()))"
        var candidate = directory.appending(path: baseName)
        var suffix = 1
        while pathExistsNoFollow(at: candidate) {
            candidate = directory.appending(path: "\(baseName)-\(suffix)")
            suffix += 1
        }
        try contents.write(to: candidate, options: .withoutOverwriting)
        return candidate
    }

    func writeRegularFile(_ data: Data, to url: URL, replacing expected: ShellConfigurationFile) throws {
        try expected.replacingContents(data).restore(at: url, replacing: expected.contents, matching: expected)
    }

    func createNewRegularFile(_ data: Data, at url: URL) throws -> ShellConfigurationFile {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o644)
        guard fd >= 0 else {
            throw BridgeError.managerFailure(code: "shell-restore-state-changed", detail: nil)
        }
        defer { close(fd) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        try handle.write(contentsOf: data)
        var metadata = stat()
        guard fstat(fd, &metadata) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return ShellConfigurationFile(contents: data, metadata: metadata)
    }

    func removeCreatedZshenv(matching written: ShellConfigurationFile) throws {
        let url = zshenvURL
        guard let current = try readOptionalConfigurationFile(at: url, symlinkCode: "zshenv-is-symlink") else { return }
        guard written.matches(current) else {
            throw BridgeError.managerFailure(code: "shell-restore-state-changed", detail: nil)
        }
        // A replacement can arrive after the path check. Move the entry aside and
        // verify what actually moved before unlinking it.
        let staged = url.deletingLastPathComponent().appending(path: ".zshenv.rollback-\(UUID().uuidString)")
        guard renamex_np(url.path, staged.path, UInt32(RENAME_EXCL)) == 0 else {
            if errno == ENOENT { return }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        do {
            guard written.matches(try ShellConfigurationFile.read(at: staged)) else {
                throw BridgeError.managerFailure(code: "shell-restore-state-changed", detail: nil)
            }
            guard unlink(staged.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        } catch {
            guard renamex_np(staged.path, url.path, UInt32(RENAME_EXCL)) == 0 else {
                let restoreError = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                throw BridgeError.managerFailure(code: "shell-restore-state-changed",
                                                 detail: "\(staged.path)\n\(error.localizedDescription)\n\(restoreError.localizedDescription)")
            }
            throw error
        }
        var metadata = stat()
        if lstat(url.path, &metadata) == 0 {
            throw BridgeError.managerFailure(code: "shell-restore-state-changed", detail: nil)
        }
        guard errno == ENOENT else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    func validateZshSyntax(at fileURL: URL, directory: URL) async throws {
        let validation = Task { try await self.validateSyntax(fileURL, directory) }
        let exitCode = try await validation.value
        guard exitCode == 0 else {
            throw BridgeError.managerFailure(code: "shell-syntax-invalid", detail: "exitCode=\(exitCode)")
        }
    }

    func discoverTidyCandidates(backupDirectory: URL, ignoredBackups: Set<URL> = []) throws -> TidyDiscovery {
        for directory in [zshDirectoryURL, backupDirectory, homeURL.appending(path: ".cache"), cacheDirectoryURL] {
            var metadata = stat()
            if lstat(directory.path, &metadata) == 0 {
                guard metadata.st_mode & S_IFMT == S_IFDIR else {
                    throw BridgeError.managerFailure(code: "tidy-unsafe-destination", detail: nil)
                }
            } else if errno != ENOENT {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }

        var staleCompdumps: [TidyCandidate] = []
        var backupFiles: [TidyCandidate] = []
        var collisions = Set<String>()

        for file in try FileManager.default.contentsOfDirectory(at: homeURL, includingPropertiesForKeys: nil) {
            let name = file.lastPathComponent
            if name.hasPrefix(".zcompdump") {
                staleCompdumps.append(try TidyCandidate(url: homeURL.appending(component: name), openParent: openTidyDirectory))
            } else if name.hasPrefix(".zshrc.backup-") || name.hasPrefix(".zshrc.backup.")
                || name == ".zprofile.bak" || name.hasPrefix(".zprofile.backup-") || name.hasPrefix(".zprofile.backup.") {
                let candidateURL = homeURL.appending(component: name)
                if ignoredBackups.contains(candidateURL) { continue }
                let candidate = try TidyCandidate(url: candidateURL, openParent: openTidyDirectory)
                let target = backupDirectory.appending(path: name)
                backupFiles.append(candidate)
                if pathExistsNoFollow(at: target) {
                    collisions.insert(name)
                }
            }
        }

        if FileManager.default.fileExists(atPath: zshDirectoryURL.path) {
            for file in try FileManager.default.contentsOfDirectory(at: zshDirectoryURL, includingPropertiesForKeys: nil) {
                let name = file.lastPathComponent
                if name.hasPrefix("zcompdump") || name.hasPrefix(".zcompdump") {
                    staleCompdumps.append(try TidyCandidate(url: zshDirectoryURL.appending(component: name), openParent: openTidyDirectory))
                }
            }
        }

        return TidyDiscovery(
            staleCompdumps: staleCompdumps.sorted { $0.url.path < $1.url.path },
            backupFiles: backupFiles.sorted { $0.url.path < $1.url.path },
            collisions: collisions
        )
    }

    func builtInPlugins(at root: URL, installed: Bool) throws -> [String] {
        guard installed else { return [] }
        return try FileManager.default.contentsOfDirectory(at: root.appending(path: "plugins"), includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
            .filter { try $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true }
            .map(\.lastPathComponent).sorted()
    }

    func request<Payload: Decodable & Sendable>(
        _ command: String,
        arguments: [String] = [],
        managerDirectory: URL,
        environment: [String: String],
        timeout: Duration? = .seconds(300),
        execution: ShellActionRequest? = nil
    ) async throws -> Payload {
        let adapter = managerDirectory.appending(path: "app-json.sh")
        guard FileManager.default.isExecutableFile(atPath: adapter.path) else {
            throw BridgeError.executableNotFound(adapter.path)
        }
        let result = try await runner.run(ProcessRequest(
            executableURL: URL(filePath: "/bin/bash"),
            arguments: [adapter.path, "--json", command] + arguments,
            environment: environment,
            currentDirectoryURL: managerDirectory,
            timeout: timeout
        ))
        guard !result.standardOutputWasTruncated, !result.standardErrorWasTruncated else {
            throw BridgeError.invalidOutput("Shell Manager output exceeded the safety limit")
        }
        let envelope: ManagerEnvelope<Payload>
        do {
            envelope = try JSONDecoder().decode(ManagerEnvelope<Payload>.self, from: result.standardOutput)
        } catch {
            let output = result.outputText.trimmingCharacters(in: .whitespacesAndNewlines)
            let diagnostic = result.errorText.nilIfBlank
                ?? (output.isEmpty ? nil : String(output.prefix(500)))
                ?? error.localizedDescription
            throw BridgeError.invalidOutput(diagnostic)
        }
        guard envelope.schemaVersion == 1 else {
            throw BridgeError.unsupportedSchema(envelope.schemaVersion)
        }
        if let execution, command == "execute", envelope.command == "execute", !envelope.ok,
           envelope.data == nil, result.terminationStatus != 0, envelope.error?.code == "action-failed" {
            let evidence: ShellExecutionErrorEnvelope
            do { evidence = try JSONDecoder().decode(ShellExecutionErrorEnvelope.self, from: result.standardOutput) }
            catch { throw BridgeError.invalidOutput(error.localizedDescription) }
            let operation = evidence.error.operation
            guard operation.action == execution.action.rawValue, operation.subject == execution.subject,
                  operation.status == "failed", operation.exitCode > 0,
                  !operation.operationId.isEmpty, !operation.logFile.isEmpty else {
                throw BridgeError.invalidOutput("Shell execution evidence does not match the request")
            }
            throw ShellExecutionFailure(operation: operation, cause: BridgeError.managerFailure(code: evidence.error.code, detail: envelope.error?.message))
        }
        guard result.terminationStatus == 0, envelope.ok, let payload = envelope.data else {
            throw BridgeError.managerFailure(
                code: envelope.error?.code ?? "exit-\(result.terminationStatus)",
                detail: envelope.error?.message ?? envelope.error?.stderr ?? result.errorText.nilIfBlank
            )
        }
        return payload
    }
}

struct TidyDiscovery {
    let staleCompdumps: [TidyCandidate]
    let backupFiles: [TidyCandidate]
    let collisions: Set<String>
    var movableBackups: [TidyCandidate] { backupFiles.filter { !collisions.contains($0.url.lastPathComponent) } }
    var allPaths: [String] { (staleCompdumps + movableBackups).map { $0.url.path } }
}

struct TidyCandidate: Hashable {
    let url: URL
    private let device: dev_t
    private let inode: ino_t

    private let parentDevice: dev_t
    private let parentInode: ino_t

    init(url: URL, openParent: (URL) throws -> Int32) throws {
        let parent = try openParent(url.deletingLastPathComponent())
        defer { close(parent) }
        var directory = stat()
        guard fstat(parent, &directory) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var metadata = stat()
        guard fstatat(parent, url.lastPathComponent, &metadata, AT_SYMLINK_NOFOLLOW) == 0,
              metadata.st_mode & S_IFMT == S_IFREG else {
            throw BridgeError.managerFailure(code: "tidy-nonregular-candidate", detail: url.path)
        }
        parentDevice = directory.st_dev
        parentInode = directory.st_ino
        self.url = url
        device = metadata.st_dev
        inode = metadata.st_ino
    }

    private func verify(in directory: Int32, named name: String) throws {
        var parent = stat()
        guard fstat(directory, &parent) == 0, parent.st_dev == parentDevice, parent.st_ino == parentInode else {
            throw BridgeError.managerFailure(code: "plan-stale", detail: url.path)
        }
        try verifyFile(in: directory, named: name)
    }

    private func verifyFile(in directory: Int32, named name: String) throws {
        var metadata = stat()
        guard fstatat(directory, name, &metadata, AT_SYMLINK_NOFOLLOW) == 0,
              metadata.st_mode & S_IFMT == S_IFREG, metadata.st_dev == device, metadata.st_ino == inode else {
            throw BridgeError.managerFailure(code: "plan-stale", detail: url.path)
        }
    }

    fileprivate func rename(from source: Int32, to target: Int32, named name: String) throws {
        try verify(in: source, named: url.lastPathComponent)
        guard renameatx_np(source, url.lastPathComponent, target, name, UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        do {
            if source == target {
                try verify(in: target, named: name)
            } else {
                // A moved backup now belongs to the pinned destination directory.
                try verifyFile(in: target, named: name)
            }
        } catch {
            try restore(from: target, named: name, to: source)
            throw error
        }
    }

    fileprivate func restore(from target: Int32, named name: String, to source: Int32) throws {
        guard renameatx_np(target, name, source, url.lastPathComponent, UInt32(RENAME_EXCL)) == 0 else {
            throw BridgeError.managerFailure(code: "shell-restore-state-changed", detail: name)
        }
    }
}

private extension String {
    var nilIfBlank: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}
