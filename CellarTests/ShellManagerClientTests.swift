import Darwin
import XCTest
@testable import Cellar

final class ShellManagerClientTests: XCTestCase {

    // MARK: - Standard .zshrc Updates & Real-World Compatibility

    func testUpdatesStandardZshrcWithBrewShellenvConditionalsAndMultilinePlugins() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let realWorldZshrc = """
        eval "$(/opt/homebrew/bin/brew shellenv)"
        if [[ -r "$HOME/.cache/p10k.zsh" ]]; then
            source "$HOME/.cache/p10k.zsh"
        fi
        export ZSH="$HOME/.oh-my-zsh"
        ZSH_THEME="robbyrussell"
        plugins=(
            git
        )
        ZSH_AUTOSUGGEST_STRATEGY=(history completion)
        source $ZSH/oh-my-zsh.sh
        alias ll="ls -la"
        """
        try Data((realWorldZshrc + "\n").utf8).write(to: fixture.zshrcURL)

        let plan = try await fixture.client.planConfiguration(
            plugins: ["git", "example"],
            theme: "agnoster",
            managerDirectory: fixture.managerDirectory
        )
        let result = await fixture.client.executeConfiguration(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, .succeeded, result.failure ?? "")

        let updated = try String(contentsOf: fixture.zshrcURL, encoding: .utf8)
        XCTAssertTrue(updated.contains(#"eval "$(/opt/homebrew/bin/brew shellenv)""#))
        XCTAssertTrue(updated.contains("ZSH_AUTOSUGGEST_STRATEGY=(history completion)"))
        XCTAssertTrue(updated.contains("alias ll=\"ls -la\""))
        XCTAssertTrue(updated.contains(#"ZSH_THEME="agnoster""#))
        XCTAssertTrue(updated.contains("plugins=(example git)") || updated.contains("plugins=(git example)"))
        XCTAssertFalse(updated.contains("# >>> omz-manager"))

        let snapshot = try await fixture.client.loadSnapshot(managerDirectory: fixture.managerDirectory, managerAvailable: true)
        XCTAssertEqual(snapshot.currentTheme, "agnoster")
        XCTAssertEqual(Set(snapshot.activePlugins), ["git", "example"])
    }

    func testSupportsCustomThemesInOhMyZshCustomThemesDirectory() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let customThemes = fixture.homeDirectory.appending(path: ".oh-my-zsh/custom/themes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: customThemes, withIntermediateDirectories: true)
        try Data().write(to: customThemes.appending(path: "my-custom.zsh-theme"))

        let snapshot = try await fixture.client.loadSnapshot(managerDirectory: fixture.managerDirectory, managerAvailable: true)
        XCTAssertTrue(snapshot.availableThemes.contains("my-custom"))

        let plan = try await fixture.client.plan(.init(action: .switchTheme, subject: "my-custom"), managerDirectory: fixture.managerDirectory)
        XCTAssertTrue(plan.canExecute)
        let result = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, "ok")
        XCTAssertTrue(try String(contentsOf: fixture.zshrcURL, encoding: .utf8).contains(#"ZSH_THEME="my-custom""#))
    }

    func testRemovesLegacyManagedBlocksWhenUpdatingPluginsAndTheme() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let legacy = """
        export ZSH="$HOME/.oh-my-zsh"
        # >>> omz-manager theme >>>
        ZSH_THEME="robbyrussell"
        # <<< omz-manager theme <<<
        # >>> omz-manager plugins >>>
        plugins=(git)
        # <<< omz-manager plugins <<<
        source $ZSH/oh-my-zsh.sh
        """
        try Data((legacy + "\n").utf8).write(to: fixture.zshrcURL)

        let plan = try await fixture.client.planConfiguration(
            plugins: ["git", "example"],
            theme: "agnoster",
            managerDirectory: fixture.managerDirectory
        )
        let result = await fixture.client.executeConfiguration(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, .succeeded)
        let updated = try String(contentsOf: fixture.zshrcURL, encoding: .utf8)
        XCTAssertFalse(updated.contains("omz-manager"))
        XCTAssertTrue(updated.contains(#"ZSH_THEME="agnoster""#))
        XCTAssertTrue(updated.contains("plugins=(example git)") || updated.contains("plugins=(git example)"))
    }

    func testRejectsGlobWildcardInPluginCSVWithoutExpandingFiles() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        do {
            _ = try await fixture.client.plan(.init(action: .setPlugins, subject: "git,*"), managerDirectory: fixture.managerDirectory)
            XCTFail("Wildcard plugin name must be rejected")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "invalid-plugin-selection")
        }
    }

    func testSyntaxFailureRestoresExactPreviousConfigurationAndRetainsBackup() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { _, _ in 1 })
        defer { fixture.remove() }
        let original = try Data(contentsOf: fixture.zshrcURL)
        let plan = try await fixture.client.plan(.init(action: .switchTheme, subject: "agnoster"), managerDirectory: fixture.managerDirectory)

        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Syntax failure must throw")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "shell-syntax-restored")
        }
        XCTAssertEqual(try Data(contentsOf: fixture.zshrcURL), original)
        let backups = try FileManager.default.contentsOfDirectory(at: fixture.homeDirectory.appending(path: ".zsh/backups"),
                                                                 includingPropertiesForKeys: nil)
        XCTAssertEqual(backups.count, 1)
        let backup = try XCTUnwrap(backups.first)
        let attributes = try FileManager.default.attributesOfItem(atPath: backup.path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(try Data(contentsOf: backup), original)
    }

    func testRejectsExecutionWhenZshrcChangedAfterPlan() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let plan = try await fixture.client.plan(.init(action: .switchTheme, subject: "agnoster"), managerDirectory: fixture.managerDirectory)
        try Data("# drift\n".utf8).append(to: fixture.zshrcURL)

        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Stale plan must be rejected")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "plan-stale")
        }
    }

    func testBlocksSymlinkedZshrcPlan() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let target = fixture.homeDirectory.appending(path: "actual-zshrc")
        try FileManager.default.moveItem(at: fixture.zshrcURL, to: target)
        try FileManager.default.createSymbolicLink(at: fixture.zshrcURL, withDestinationURL: target)

        let plan = try await fixture.client.plan(.init(action: .switchTheme, subject: "agnoster"), managerDirectory: fixture.managerDirectory)
        XCTAssertFalse(plan.canExecute)
        XCTAssertEqual(plan.payload.blockedReason, "zshrc-is-symlink")
    }

    // MARK: - Tidy Aligned with setup-zsh.sh

    func testTidyRemovesNewZshenvOnSyntaxFailure() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { url, _ in
            XCTAssertEqual(url.lastPathComponent, ".zshenv")
            XCTAssertFalse(try Data(contentsOf: url).isEmpty)
            return 1
        })
        defer { fixture.remove() }
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Syntax failure must throw")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "shell-syntax-restored")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zshenv").path))
    }

    func testTidyPreservesConcurrentZshenvEditOnSyntaxFailure() async throws {
        let edit = Data("# concurrent edit".utf8)
        let fixture = try ShellManagerFixture(validateSyntax: { url, _ in
            try edit.append(to: url)
            return 1
        })
        defer { fixture.remove() }
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Rollback must refuse to delete an edited file")
        } catch BridgeError.managerFailure(let code, let detail) {
            XCTAssertEqual(code, "shell-rollback-removal-failed")
            XCTAssertTrue(try XCTUnwrap(detail).contains(".zshenv"))
        }
        let contents = try Data(contentsOf: fixture.homeDirectory.appending(path: ".zshenv"))
        XCTAssertEqual(contents, try ShellManagerClient.updatedZshenvForTidy(nil) + edit)
    }

    func testValidationCancellationRestoresZshrcAndPropagatesCancellation() async throws {
        for action in [ShellActionRequest(action: .switchTheme, subject: "agnoster"), .init(action: .tidy, subject: "zsh-files")] {
            let fixture = try ShellManagerFixture(validateSyntax: { _, _ in throw CancellationError() })
            defer { fixture.remove() }
            if action.action == .tidy {
                try ShellManagerClient.updatedZshenvForTidy(nil).write(to: fixture.homeDirectory.appending(path: ".zshenv"))
                try Data("export ZSH_COMPDUMP=old\n".utf8).append(to: fixture.zshrcURL)
            }
            let original = try Data(contentsOf: fixture.zshrcURL)
            let plan = try await fixture.client.plan(action, managerDirectory: fixture.managerDirectory)
            do {
                _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
                XCTFail("Validation cancellation must propagate")
            } catch is CancellationError {}
            XCTAssertEqual(try Data(contentsOf: fixture.zshrcURL), original)
        }
    }

    func testTidyCancellationDuringZshrcValidationPreservesZshenvOutcome() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { url, _ in
            if url.lastPathComponent == ".zshrc" { throw CancellationError() }
            return 0
        })
        defer { fixture.remove() }
        try Data("export ZSH_COMPDUMP=old\n".utf8).append(to: fixture.zshrcURL)
        let original = try Data(contentsOf: fixture.zshrcURL)
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Partial cancellation must retain completed .zshenv change")
        } catch let failure as ShellExecutionFailure {
            XCTAssertEqual(failure.outcome, .partiallySucceeded)
            XCTAssertEqual(failure.movedPaths, [fixture.homeDirectory.appending(path: ".zshenv").path])
            XCTAssertTrue(failure.cause is CancellationError)
        }
        XCTAssertEqual(try Data(contentsOf: fixture.zshrcURL), original)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zshenv").path))
    }

    func testTidyValidationCancellationRemovesNewZshenv() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { _, _ in throw CancellationError() })
        defer { fixture.remove() }
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Validation cancellation must propagate")
        } catch is CancellationError {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zshenv").path))
    }

    func testTidyPreservesIdenticalZshenvReplacementOnValidationCancellation() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { url, _ in
            let contents = try Data(contentsOf: url)
            try contents.write(to: url, options: .atomic)
            throw CancellationError()
        })
        defer { fixture.remove() }
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Rollback must refuse to delete a replacement")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "shell-rollback-removal-failed")
        }
        XCTAssertEqual(try Data(contentsOf: fixture.homeDirectory.appending(path: ".zshenv")),
                       try ShellManagerClient.updatedZshenvForTidy(nil))
    }

    func testTidyWritesZshenvCleansOldZshrcCompdumpRemovesStaleCachesAndMovesBackups() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }

        let oldZshrc = """
        # Zsh completion dump location
        export ZSH_COMPDUMP="$HOME/.zsh/zcompdump"
        ZSH_THEME="robbyrussell"
        plugins=(git)
        source $ZSH/oh-my-zsh.sh
        """
        try Data((oldZshrc + "\n").utf8).write(to: fixture.zshrcURL)
        let zprofile = fixture.homeDirectory.appending(path: ".zprofile")
        try Data("eval \"$(/opt/homebrew/bin/brew shellenv)\"\n".utf8).write(to: zprofile)

        let homeCompdump = fixture.homeDirectory.appending(path: ".zcompdump-host")
        let zshDir = fixture.homeDirectory.appending(path: ".zsh", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: zshDir, withIntermediateDirectories: true)
        let oldZshCompdump = zshDir.appending(path: "zcompdump")
        let zshrcBackup = fixture.homeDirectory.appending(path: ".zshrc.backup-20260101")
        let zprofileBackup = fixture.homeDirectory.appending(path: ".zprofile.bak")
        try Data("dump1".utf8).write(to: homeCompdump)
        try Data("dump2".utf8).write(to: oldZshCompdump)
        try Data("old-rc".utf8).write(to: zshrcBackup)
        try Data("old-prof".utf8).write(to: zprofileBackup)

        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        XCTAssertTrue(plan.canExecute)
        let candidatePaths = Set(plan.candidates.map { URL(filePath: $0).resolvingSymlinksInPath().path })
        XCTAssertTrue(candidatePaths.contains(homeCompdump.resolvingSymlinksInPath().path))
        XCTAssertTrue(candidatePaths.contains(oldZshCompdump.resolvingSymlinksInPath().path))
        XCTAssertTrue(candidatePaths.contains(zshrcBackup.resolvingSymlinksInPath().path))
        XCTAssertTrue(candidatePaths.contains(zprofileBackup.resolvingSymlinksInPath().path))

        let result = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, "ok")

        let zshenv = try String(contentsOf: fixture.homeDirectory.appending(path: ".zshenv"), encoding: .utf8)
        XCTAssertTrue(zshenv.contains(ShellManagerClient.compdumpComment))
        XCTAssertTrue(zshenv.contains(ShellManagerClient.compdumpSetting))

        let zshrc = try String(contentsOf: fixture.zshrcURL, encoding: .utf8)
        XCTAssertFalse(zshrc.contains("ZSH_COMPDUMP"))
        XCTAssertTrue(zshrc.contains("source $ZSH/oh-my-zsh.sh"))
        XCTAssertEqual(try String(contentsOf: zprofile, encoding: .utf8), "eval \"$(/opt/homebrew/bin/brew shellenv)\"\n")

        XCTAssertFalse(FileManager.default.fileExists(atPath: homeCompdump.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldZshCompdump.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: zshrcBackup.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: zprofileBackup.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zsh/backups/.zshrc.backup-20260101").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zsh/backups/.zprofile.bak").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".cache/zsh").path))
    }

    func testTidySkipsBackupCollisionWithoutOverwritingExistingBackup() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let backupDir = fixture.homeDirectory.appending(path: ".zsh/backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let existing = backupDir.appending(path: ".zshrc.backup-dup")
        let source = fixture.homeDirectory.appending(path: ".zshrc.backup-dup")
        try Data("existing".utf8).write(to: existing)
        try Data("source".utf8).write(to: source)

        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        XCTAssertFalse(plan.candidates.contains(source.path))
        _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "existing")
        XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), "source")
    }

    func testRemovingExcludedBackupStillMovesConfirmedBackupToCustomDirectory() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let home = fixture.homeDirectory
        let excluded = home.appending(path: ".zprofile.bak")
        let confirmed = home.appending(path: ".zshrc.backup-confirmed")
        let backups = home.appending(path: ".zsh/backups")
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        try Data().write(to: backups.appending(path: excluded.lastPathComponent))
        try Data().write(to: excluded)
        let contents = Data("confirmed".utf8)
        try contents.write(to: confirmed)

        var plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        let previewPaths = plan.candidates.map { URL(filePath: $0).resolvingSymlinksInPath().path }
        XCTAssertFalse(previewPaths.contains(excluded.resolvingSymlinksInPath().path))
        XCTAssertTrue(previewPaths.contains(confirmed.resolvingSymlinksInPath().path))
        try FileManager.default.removeItem(at: excluded)
        try FileManager.default.createSymbolicLink(at: excluded, withDestinationURL: home)
        plan.tidyBackupDirectory = "~/custom"
        _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)

        XCTAssertFalse(FileManager.default.fileExists(atPath: confirmed.path))
        XCTAssertEqual(try Data(contentsOf: home.appending(path: "custom/.zshrc.backup-confirmed")), contents)
    }

    func testTidyRejectsCollisionInSelectedBackupDirectoryBeforeEditingConfiguration() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let source = fixture.homeDirectory.appending(path: ".zprofile.bak")
        try Data("source".utf8).write(to: source)
        var plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        let directory = fixture.homeDirectory.appending(path: "custom")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let destination = directory.appending(path: source.lastPathComponent)
        try Data("existing".utf8).write(to: destination)
        plan.tidyBackupDirectory = "~/custom"
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("The selected backup directory already contains the confirmed name")
        } catch BridgeError.managerFailure(let code, let detail) {
            XCTAssertEqual(code, "tidy-backup-collision")
            XCTAssertEqual(URL(filePath: try XCTUnwrap(detail)).resolvingSymlinksInPath().path, destination.resolvingSymlinksInPath().path)
        }
        XCTAssertEqual(try Data(contentsOf: destination), Data("existing".utf8))
        XCTAssertEqual(try Data(contentsOf: source), Data("source".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zshenv").path))
    }

    func testTidyReportsCollisionCreatedDuringSyntaxValidationAsPartial() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { config, _ in
            let destination = config.deletingLastPathComponent().appending(path: "custom/.zprofile.bak")
            try Data("existing".utf8).write(to: destination)
            return 0
        })
        defer { fixture.remove() }
        let source = fixture.homeDirectory.appending(path: ".zprofile.bak")
        try Data("source".utf8).write(to: source)
        var plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        plan.tidyBackupDirectory = "~/custom"
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("An execution-time collision must be reported")
        } catch let failure as ShellExecutionFailure {
            XCTAssertEqual(failure.outcome, .partiallySucceeded)
            guard case BridgeError.managerFailure(let code, _) = failure.cause else { return XCTFail("Missing collision detail") }
            XCTAssertEqual(code, "tidy-backup-collision")
        }
        XCTAssertEqual(try Data(contentsOf: source), Data("source".utf8))
        XCTAssertEqual(try Data(contentsOf: fixture.homeDirectory.appending(path: "custom/.zprofile.bak")), Data("existing".utf8))
    }

    func testTidyRejectsIdenticalContentReplacementSincePreviewBeforeAnyEdits() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        for name in [".zcompdump-test", ".zprofile.bak"] {
            let file = fixture.homeDirectory.appending(path: name)
            let contents = Data("same contents".utf8)
            try contents.write(to: file)
            let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
            try contents.write(to: file, options: .atomic)
            do {
                _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
                XCTFail("The preview identified a different file")
            } catch BridgeError.managerFailure(let code, _) {
                XCTAssertEqual(code, "plan-stale")
            }
            XCTAssertEqual(try Data(contentsOf: file), contents)
            XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zshenv").path))
        }
    }

    func testTidyPreservesReplacedCompdumpAndHistoricalBackupAfterPreflight() async throws {
        for name in [".zsh/.zcompdump-test", ".zprofile.bak"] {
            let fixture = try ShellManagerFixture(validateSyntax: { config, _ in
                let source = config.deletingLastPathComponent().appending(path: name)
                try Data("replacement".utf8).write(to: source, options: .atomic)
                return 0
            })
            defer { fixture.remove() }
            try FileManager.default.createDirectory(at: fixture.homeDirectory.appending(path: ".zsh"), withIntermediateDirectories: true)
            let source = fixture.homeDirectory.appending(path: name)
            try Data("original".utf8).write(to: source)
            let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
            do {
                _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
                XCTFail("A replacement must remain untouched")
            } catch let failure as ShellExecutionFailure {
                XCTAssertEqual(failure.outcome, .partiallySucceeded)
                guard case BridgeError.managerFailure(let code, _) = failure.cause else { return XCTFail("Missing stale identity") }
                XCTAssertEqual(code, "plan-stale")
            }
            XCTAssertEqual(try Data(contentsOf: source), Data("replacement".utf8))
        }
    }

    func testTidyRejectsReplacedParentContainingHardLinkToConfirmedCompdump() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { config, _ in
            let home = config.deletingLastPathComponent()
            let parent = home.appending(path: ".zsh")
            let saved = home.appending(path: "saved-zsh")
            try FileManager.default.moveItem(at: parent, to: saved)
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
            try FileManager.default.linkItem(at: saved.appending(path: "zcompdump"), to: parent.appending(path: "zcompdump"))
            return 0
        })
        defer { fixture.remove() }
        let parent = fixture.homeDirectory.appending(path: ".zsh")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        let source = parent.appending(path: "zcompdump")
        let contents = Data("confirmed".utf8)
        try contents.write(to: source)
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Changing the parent must invalidate the confirmed compdump")
        } catch let failure as ShellExecutionFailure {
            guard case BridgeError.managerFailure(let code, _) = failure.cause else { return XCTFail("Missing stale identity") }
            XCTAssertEqual(code, "plan-stale")
        }
        XCTAssertEqual(try Data(contentsOf: source), contents)
    }

    func testTidyRejectsSymlinkedCompdumpParentEvenWhenFileIdentityMatches() async throws {
        let fixture = try ShellManagerFixture(validateSyntax: { config, _ in
            let home = config.deletingLastPathComponent()
            let original = home.appending(path: ".zsh")
            let moved = home.appending(path: "saved-zsh")
            try FileManager.default.moveItem(at: original, to: moved)
            try FileManager.default.createSymbolicLink(at: original, withDestinationURL: moved)
            return 0
        })
        defer { fixture.remove() }
        let directory = fixture.homeDirectory.appending(path: ".zsh")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let source = directory.appending(path: ".zcompdump-test")
        try Data("confirmed".utf8).write(to: source)
        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("A symlinked parent must block deletion")
        } catch let failure as ShellExecutionFailure {
            XCTAssertEqual(failure.outcome, .partiallySucceeded)
        }
        XCTAssertEqual(try Data(contentsOf: source), Data("confirmed".utf8))
    }

    func testAbandonedTidyPreviewsEvictOldestConfirmation() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let request = ShellActionRequest(action: .tidy, subject: "zsh-files")
        let oldest = try await fixture.client.plan(request, managerDirectory: fixture.managerDirectory)
        var newest = oldest
        for _ in 0..<16 {
            newest = try await fixture.client.plan(request, managerDirectory: fixture.managerDirectory)
        }
        do {
            _ = try await fixture.client.execute(oldest, managerDirectory: fixture.managerDirectory)
            XCTFail("Abandoned previews must be bounded")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "plan-stale")
        }
        let operation = try await fixture.client.execute(newest, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(operation.exitCode, 0)
    }

    func testExpiredTidyPlanReleasesConfirmationBeforeReturningError() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let original = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        let expired = ShellActionPlan(id: original.id, request: original.request, payload: original.payload,
                                      generatedAt: Date().addingTimeInterval(-301))
        for (plan, expectedCode) in [(expired, "plan-expired"), (original, "plan-stale")] {
            do {
                _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
                XCTFail("An expired confirmation must be discarded")
            } catch BridgeError.managerFailure(let code, _) {
                XCTAssertEqual(code, expectedCode)
            }
        }
    }

    func testTidyBlocksSymlinkedZshenvAndRejectsSymlinkCandidate() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let realEnv = fixture.homeDirectory.appending(path: "real-zshenv")
        try Data().write(to: realEnv)
        try FileManager.default.createSymbolicLink(at: fixture.homeDirectory.appending(path: ".zshenv"), withDestinationURL: realEnv)

        let plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        XCTAssertFalse(plan.canExecute)
        XCTAssertEqual(plan.payload.blockedReason, "zshenv-is-symlink")

        try FileManager.default.removeItem(at: fixture.homeDirectory.appending(path: ".zshenv"))
        let outside = fixture.root.appending(path: "outside-dump")
        try Data("dump".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: fixture.homeDirectory.appending(path: ".zcompdump-link"), withDestinationURL: outside)
        do {
            _ = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
            XCTFail("Symlink tidy candidate must be rejected")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "tidy-nonregular-candidate")
        }
    }

    func testRejectsUnterminatedPluginsAndUnterminatedManagedBlockFailClosed() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let unterminatedPlugins = """
        ZSH_THEME="robbyrussell"
        plugins=(
            git
        source $ZSH/oh-my-zsh.sh
        alias keep_me="echo ok"
        """
        try Data((unterminatedPlugins + "\n").utf8).write(to: fixture.zshrcURL)
        do {
            _ = try await fixture.client.plan(.init(action: .setPlugins, subject: "git,example"), managerDirectory: fixture.managerDirectory)
            XCTFail("Unterminated plugins=( must fail closed")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "shell-init-ambiguous")
        }

        let unterminatedBlock = """
        # >>> omz-manager theme >>>
        ZSH_THEME="robbyrussell"
        source $ZSH/oh-my-zsh.sh
        """
        try Data((unterminatedBlock + "\n").utf8).write(to: fixture.zshrcURL)
        do {
            _ = try await fixture.client.plan(.init(action: .switchTheme, subject: "agnoster"), managerDirectory: fixture.managerDirectory)
            XCTFail("Unterminated managed block must fail closed")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "invalid-managed-block")
        }
    }

    func testUpdatesLastEffectiveThemeAndPluginsWithSpaceAfterEquals() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let duplicateZshrc = """
        ZSH_THEME="robbyrussell"
        ZSH_THEME="af-magic"
        plugins=(git)
        plugins= (git)
        source $ZSH/oh-my-zsh.sh
        """
        try Data((duplicateZshrc + "\n").utf8).write(to: fixture.zshrcURL)

        let plan = try await fixture.client.planConfiguration(
            plugins: ["git", "example"],
            theme: "agnoster",
            managerDirectory: fixture.managerDirectory
        )
        let result = await fixture.client.executeConfiguration(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, .succeeded, result.failure ?? "")

        let snapshot = try await fixture.client.loadSnapshot(managerDirectory: fixture.managerDirectory, managerAvailable: true)
        XCTAssertEqual(snapshot.currentTheme, "agnoster")
        XCTAssertEqual(Set(snapshot.activePlugins), ["git", "example"])
    }

    func testRejectsSymlinkedZshDirectoryAncestorBeforeBackupWrite() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let outside = fixture.root.appending(path: "outside-zsh")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: fixture.homeDirectory.appending(path: ".zsh"), withDestinationURL: outside)

        let plan = try await fixture.client.plan(.init(action: .switchTheme, subject: "agnoster"), managerDirectory: fixture.managerDirectory)
        do {
            _ = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
            XCTFail("Symlinked ~/.zsh ancestor must be rejected")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "tidy-unsafe-destination")
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
    }

    func testBackupRejectsSymlinkedDestinationDirectory() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let directory = fixture.homeDirectory.appending(path: ".zsh")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let outside = fixture.root.appending(path: "outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
        let destination = directory.appending(path: "backups")
        try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: outside)
        do {
            _ = try await fixture.client.createBackup(of: Data("private".utf8), named: ".zshrc", in: destination)
            XCTFail("A symlinked backup directory must be rejected")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "tidy-unsafe-destination")
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
    }

    func testTidyRejectsStalePlanAfterZshenvDriftAndSucceedsWithFreshPlan() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let dump = fixture.homeDirectory.appending(path: ".zcompdump-a")
        try Data("dump".utf8).write(to: dump)
        let stalePlan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        try Data("existing=1\n".utf8).write(to: fixture.homeDirectory.appending(path: ".zshenv"))
        do {
            _ = try await fixture.client.execute(stalePlan, managerDirectory: fixture.managerDirectory)
            XCTFail("Stale tidy plan must be rejected after .zshenv drift")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "plan-stale")
        }
        let freshPlan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        XCTAssertNotEqual(stalePlan.id, freshPlan.id)
        let result = try await fixture.client.execute(freshPlan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, "ok")
        XCTAssertFalse(FileManager.default.fileExists(atPath: dump.path))
    }

    func testTidyValidatesCustomPathsAndAppliesCustomCacheAndBackupDirectories() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let backupSource = fixture.homeDirectory.appending(path: ".zshrc.backup-20260101")
        try Data("# backup".utf8).write(to: backupSource)

        XCTAssertTrue(ShellManagerClient.validTidyDirectoryInput("~/custom/cache", homeURL: fixture.homeDirectory))
        XCTAssertTrue(ShellManagerClient.validTidyDirectoryInput(fixture.homeDirectory.appending(path: "custom/backups").path, homeURL: fixture.homeDirectory))
        for invalid in ["", " ", "~", "~/../escape", "/tmp/outside", "relative/path", "~/bad;dir", "~/bad$(id)", "~/bad\tdir", "~/.zshenv", "~/.zshenv/cache", "~/.ZSHENV", "~/.Zshrc", "~/.ZCompDump-host", "~/.zshrc", "~/.zprofile.bak", "~/.zshrc.backup-2026", "~/.oh-my-zsh/cache", "~/.zcompdump-host"] {
            XCTAssertFalse(ShellManagerClient.validTidyDirectoryInput(invalid, homeURL: fixture.homeDirectory), invalid)
        }

        var reservedPlan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        reservedPlan.tidyBackupDirectory = "~/.ZSHENV"
        do {
            _ = try await fixture.client.execute(reservedPlan, managerDirectory: fixture.managerDirectory)
            XCTFail("Reserved Zsh startup path must be rejected before creating directories")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "tidy-unsafe-destination")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zshenv").path))

        let worldWritable = fixture.homeDirectory.appending(path: "shared-writable")
        try FileManager.default.createDirectory(at: worldWritable, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: worldWritable.path)
        var writablePlan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        writablePlan.tidyBackupDirectory = "~/shared-writable/backups"
        do {
            _ = try await fixture.client.execute(writablePlan, managerDirectory: fixture.managerDirectory)
            XCTFail("World-writable custom directory ancestor must be rejected")
        } catch BridgeError.managerFailure(let code, _) {
            XCTAssertEqual(code, "tidy-unsafe-destination")
        }

        let originalZshenv = Data("# user environment\n".utf8)
        try originalZshenv.write(to: fixture.homeDirectory.appending(path: ".zshenv"))
        let originalZshrc = Data("export ZSH_COMPDUMP=old\n".utf8)
        try originalZshrc.write(to: fixture.zshrcURL)
        var plan = try await fixture.client.plan(.init(action: .tidy, subject: "zsh-files"), managerDirectory: fixture.managerDirectory)
        plan.tidyCacheDirectory = "~/custom/zsh-cache"
        plan.tidyBackupDirectory = "~/custom/zsh-backups"

        let result = try await fixture.client.execute(plan, managerDirectory: fixture.managerDirectory)
        XCTAssertEqual(result.status, "ok")
        let zshenv = try String(contentsOf: fixture.homeDirectory.appending(path: ".zshenv"), encoding: .utf8)
        XCTAssertTrue(zshenv.contains("export ZSH_COMPDUMP=\"$HOME/custom/zsh-cache/.zcompdump-$HOST\""))
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupSource.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: "custom/zsh-backups/.zshrc.backup-20260101").path))
        let backups = try FileManager.default.contentsOfDirectory(at: fixture.homeDirectory.appending(path: "custom/zsh-backups"),
                                                                  includingPropertiesForKeys: nil)
        let savedContents = try backups.map { try Data(contentsOf: $0) }
        XCTAssertTrue(savedContents.contains(originalZshenv))
        XCTAssertTrue(savedContents.contains(originalZshrc))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.homeDirectory.appending(path: ".zsh/backups").path))
    }

    // MARK: - Plugin Staging Security Boundaries

    @MainActor
    func testPluginCancellationAfterSuccessfulCloneDoesNotPublishOrBecomeFailure() async throws {
        let arrived = expectation(description: "actual clone evidence received before publication")
        let publication = AsyncStream<Void>.makeStream()
        defer { publication.continuation.finish() }
        let fixture = try ShellManagerFixture(beforePluginPublication: {
            arrived.fulfill()
            for await _ in publication.stream { break }
        })
        defer { fixture.remove() }
        let original = try Data(contentsOf: fixture.zshrcURL)
        try fixture.injectAdapterFunctions("install_plugin_once() { /bin/mkdir \"$SHELL_MANAGER_PLUGIN_STAGING/repository\"; }")
        let store = ActivityStore()
        let model = fixture.model(activityStore: store)
        await model.prepareShellAction(.init(action: .installPlugin, subject: "https://github.com/fixture/cancelled"))
        let plan = try XCTUnwrap(model.shellPlan)
        let owner = Task { await model.executeShellPlan(confirmed: plan) }
        let ready = await XCTWaiter.fulfillment(of: [arrived], timeout: 3)
        XCTAssertEqual(ready, .completed)
        XCTAssertTrue(model.operationStore.hasActiveOperations)
        owner.cancel()
        publication.continuation.finish()
        await owner.value
        let result = try XCTUnwrap(model.shellActionResult)
        XCTAssertEqual(result.operation.status, "ok")
        XCTAssertEqual(result.operation.exitCode, 0)
        XCTAssertFalse(result.operation.operationId.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.operation.logFile))
        XCTAssertEqual(result.executionOutcome, .cancelled)
        XCTAssertEqual(store.summaries.first?.status, .cancelled)
        let parent = fixture.homeDirectory.appending(path: ".oh-my-zsh/custom/plugins")
        XCTAssertFalse(FileManager.default.fileExists(atPath: parent.appending(path: "cancelled").path))
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: parent.path).contains { $0.hasPrefix(".cellar-plugin-") })
        XCTAssertEqual(try Data(contentsOf: fixture.zshrcURL), original)
        XCTAssertFalse(model.operationStore.hasActiveOperations)
    }

    func testPluginPublishNeverReplacesExternalDestinationAndCleanupDoesNotFollowLinks() throws {
        for kind in ["directory", "symlink", "file"] {
            let fixture = try ShellManagerFixture()
            defer { fixture.remove() }
            let staging = try ShellPluginStaging(home: fixture.homeDirectory)
            let clone = staging.directory.appending(path: "repository")
            try FileManager.default.createDirectory(at: clone, withIntermediateDirectories: true)
            let outside = fixture.root.appending(path: "outside")
            try Data("external".utf8).write(to: outside)
            try FileManager.default.createSymbolicLink(at: clone.appending(path: "escape"), withDestinationURL: outside)
            let final = staging.directory.deletingLastPathComponent().appending(path: "raced")
            if kind == "directory" { try FileManager.default.createDirectory(at: final, withIntermediateDirectories: false) }
            if kind == "file" { try Data("external".utf8).write(to: final) }
            if kind == "symlink" { try FileManager.default.createSymbolicLink(at: final, withDestinationURL: outside) }
            let before = try FileManager.default.attributesOfItem(atPath: final.path)[.systemFileNumber] as? NSNumber
            XCTAssertThrowsError(try staging.publish(name: "raced"))
            try staging.cleanup()
            XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: final.path)[.systemFileNumber] as? NSNumber, before)
            XCTAssertEqual(try String(contentsOf: outside, encoding: .utf8), "external")
            XCTAssertFalse(FileManager.default.fileExists(atPath: staging.directory.path))
        }
    }

    func testPluginStagingCleanupRemovesNestedCloneAndLinksWithoutFollowingTargets() throws {
        for repositoryIsLink in [false, true] {
            let fixture = try ShellManagerFixture()
            defer { fixture.remove() }
            let staging = try ShellPluginStaging(home: fixture.homeDirectory)
            let repository = staging.directory.appending(path: "repository")
            let outside = fixture.root.appending(path: "outside-directory")
            try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
            let sentinel = outside.appending(path: "sentinel")
            try Data("external".utf8).write(to: sentinel)
            if repositoryIsLink {
                try FileManager.default.createSymbolicLink(at: repository, withDestinationURL: outside)
            } else {
                let nested = repository.appending(path: "first/second")
                try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
                try Data("plugin".utf8).write(to: nested.appending(path: "plugin.zsh"))
                try Data("root".utf8).write(to: repository.appending(path: "README"))
                try FileManager.default.createSymbolicLink(at: nested.appending(path: "external"), withDestinationURL: outside)
                try FileManager.default.createSymbolicLink(at: nested.appending(path: "dangling"), withDestinationURL: fixture.root.appending(path: "missing"))
            }
            try staging.cleanup()
            XCTAssertFalse(FileManager.default.fileExists(atPath: staging.directory.path))
            XCTAssertEqual(try Data(contentsOf: sentinel), Data("external".utf8))
        }
    }

    func testPluginStagingPublishesAtomicallyAndRejectsRedirectedParentsOrMarkerDrift() throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        let staging = try ShellPluginStaging(home: fixture.homeDirectory)
        let clone = staging.directory.appending(path: "repository")
        try FileManager.default.createDirectory(at: clone, withIntermediateDirectories: true)
        try Data("plugin".utf8).write(to: clone.appending(path: "plugin.zsh"))
        let inode = try FileManager.default.attributesOfItem(atPath: clone.path)[.systemFileNumber] as? NSNumber
        XCTAssertThrowsError(try staging.publish(name: "../escape"))
        try staging.publish(name: "published")
        let final = staging.directory.deletingLastPathComponent().appending(path: "published")
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: final.path)[.systemFileNumber] as? NSNumber, inode)
        try staging.cleanup()
        XCTAssertEqual(try String(contentsOf: final.appending(path: "plugin.zsh"), encoding: .utf8), "plugin")
    }
}

struct ShellManagerFixture {
    let root: URL
    let homeDirectory: URL
    let managerDirectory: URL
    let zshrcURL: URL
    let client: ShellManagerClient

    init(
        executionTimeout: Duration = .seconds(1_800),
        beforePluginPublication: @escaping @Sendable () async -> Void = {},
        validateSyntax: (@Sendable (URL, URL) async throws -> Int32)? = nil
    ) throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "CellarShellManagerTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        homeDirectory = root.appending(path: "home", directoryHint: .isDirectory)
        managerDirectory = root.appending(path: "zsh-manager", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: homeDirectory, withIntermediateDirectories: true)

        let source = try XCTUnwrap(Bundle.main.resourceURL)
            .appending(path: "Managers/zsh-manager", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: source, to: managerDirectory)

        let themes = homeDirectory.appending(path: ".oh-my-zsh/themes", directoryHint: .isDirectory)
        let plugins = homeDirectory.appending(path: ".oh-my-zsh/plugins/git", directoryHint: .isDirectory)
        let customPlugin = homeDirectory.appending(path: ".oh-my-zsh/custom/plugins/example", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: plugins, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: customPlugin, withIntermediateDirectories: true)
        try Data().write(to: themes.appending(path: "robbyrussell.zsh-theme"))
        try Data().write(to: themes.appending(path: "agnoster.zsh-theme"))
        zshrcURL = homeDirectory.appending(path: ".zshrc")
        try Data("ZSH_THEME=\"robbyrussell\"\nplugins=(git)\nsource $ZSH/oh-my-zsh.sh\n".utf8).write(to: zshrcURL)

        client = ShellManagerClient(
            runner: ProcessRunner(),
            environmentResolver: ShellEnvironmentResolver(
                homeDirectory: homeDirectory,
                temporaryDirectory: root
            ),
            executionTimeout: executionTimeout,
            beforePluginPublication: beforePluginPublication,
            validateSyntax: validateSyntax
        )
    }

    func injectAdapterFunctions(_ functions: String) throws {
        let adapter = managerDirectory.appending(path: "app-json.sh")
        let script = try String(contentsOf: adapter, encoding: .utf8)
        let source = "source \"$SCRIPT_DIR/lib/app_json_execute.sh\""
        try Data(script.replacingOccurrences(of: source, with: source + "\n" + functions).utf8).write(to: adapter)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    @MainActor
    func model(activityStore: ActivityStore) -> AppModel {
        let runner = ProcessRunner()
        let resolver = NodeEnvironmentResolver(homeDirectory: homeDirectory)
        let service = SystemProbeService(
            runner: runner,
            installer: ManagerSnapshotInstaller(applicationSupportDirectory: root),
            nodeClient: NodeManagerClient(runner: runner, environmentResolver: resolver),
            shellClient: client,
            environmentResolver: resolver
        )
        return AppModel(
            service: service,
            operationStore: OperationStore(),
            activityStore: activityStore,
            managerSnapshot: .init(version: "fixture", location: root.path, nodeAvailable: false, homebrewAvailable: false, shellAvailable: true)
        )
    }
}

private extension Data {
    func append(to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: self)
    }
}
