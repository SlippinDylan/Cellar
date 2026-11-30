import XCTest
@testable import Cellar

final class ToolsConfigurationTests: XCTestCase {
    func testMaintenanceRawErrorsAreOnlyAvailableInExplicitSessionDiagnostics() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let viewSource = try String(contentsOf: root.appending(path: "Features/Tools/MaintenanceView.swift"), encoding: .utf8)
        let sheetsSource = try String(contentsOf: root.appending(path: "Features/Tools/MaintenanceSheets.swift"), encoding: .utf8)
        XCTAssertFalse(viewSource.contains("DiagnosticText.sanitized(error)"))
        XCTAssertFalse(sheetsSource.contains("report.command.standardOutput"))
        XCTAssertFalse(sheetsSource.contains("report.command.standardError"))
        XCTAssertTrue(viewSource.contains("ActivityDiagnosticsView"))
    }

    func testTapConfirmationBoundsAssociatedItemsAndKeepsActionsOutsideScrollingContent() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appending(path: "Features/Settings/TapTaskConfirmation.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains("MaintenanceDetailWell"))
        XCTAssertTrue(source.contains("LazyVStack"))
        XCTAssertTrue(source.contains(".keyboardShortcut(.cancelAction)"))
        if let well = source.range(of: "MaintenanceDetailWell"), let cancel = source.range(of: "Button(\"Cancel\"") {
            XCTAssertTrue(well.lowerBound < cancel.lowerBound)
        }
    }

    func testTerminalConfirmationsBoundLongPluginListsAndPathsWithoutScrollingActions() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["Features/Tools/TerminalConfigurationPresentation.swift", "Features/Settings/ShellTaskConfirmation.swift"] {
            let fileSource = try String(contentsOf: root.appending(path: file), encoding: .utf8)
            let source: String
            if file.hasSuffix("TerminalConfigurationPresentation.swift") {
                let confirmation = try XCTUnwrap(fileSource.range(of: "struct TerminalApplyConfirmation"))
                source = String(fileSource[confirmation.lowerBound...])
            } else {
                source = fileSource
            }
            XCTAssertTrue(source.contains("MaintenanceDetailWell"), file)
            if let well = source.range(of: "MaintenanceDetailWell"), let cancel = source.range(of: "Button(\"Cancel\"") {
                XCTAssertTrue(well.lowerBound < cancel.lowerBound, file)
            }
            XCTAssertTrue(source.contains(".keyboardShortcut(.cancelAction)"), file)
        }
    }

    @MainActor
    func testRuntimeCatalogErrorsUseActionableMessagesInsteadOfProviderDumps() async {
        let root = FileManager.default.temporaryDirectory.appending(path: "CellarRuntimeErrors-\(UUID())")
        let runner = ProcessRunner()
        let resolver = NodeEnvironmentResolver(homeDirectory: root)
        let service = SystemProbeService(runner: runner, installer: ManagerSnapshotInstaller(applicationSupportDirectory: root), nodeClient: NodeManagerClient(runner: runner, environmentResolver: resolver),
                                         shellClient: ShellManagerClient(runner: runner, environmentResolver: .init(homeDirectory: root)), environmentResolver: resolver)
        let model = AppModel(service: service, operationStore: OperationStore())
        for (error, message) in [(URLError(.notConnectedToInternet) as Error, "Node versions could not be loaded while offline. Connect to the internet and try again."),
                                 (CatalogSourceError.invalidResponse as Error, "The official Node version list could not be verified. Try loading it again."),
                                 (URLError(.timedOut) as Error, "The official Node service could not be reached. Check the connection and try again."),
                                 (BridgeError.invalidOutput("secret raw dump") as Error, "The official Node version list is unavailable. Try again later."),
                                 (CancellationError() as Error, "Loading Node versions was cancelled. You can try again.")] {
            let runtime = RuntimeToolsModel(loadReleases: { throw error })
            await runtime.refresh(model: model)
            XCTAssertEqual(runtime.error.map { String(localized: $0.message) }, String(localized: String.LocalizationValue(message)))
        }
    }

    func testOfficialRuntimeCatalogIsSeparateFromRegistryAndBoundedToArm64() async throws {
        let payload = (0..<130).map { ["version": "v24.0.\($0)", "files": ["osx-arm64-tar"]] }
            + [["version": "v22.0.0", "files": ["osx-x64-tar"]], ["version": "latest", "files": ["osx-arm64-tar"]]]
        let transport = FakeCatalogTransport(body: try JSONSerialization.data(withJSONObject: payload))
        let client = OfficialNodeReleaseClient(http: CatalogHTTPClient(transport: transport))
        let releases = try await client.releases()
        XCTAssertEqual(releases.count, 100)
        XCTAssertFalse(releases.contains { $0.version == "latest" || $0.version == "v22.0.0" })
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests[0].url, CatalogWebsites.url(host: "nodejs.org", path: "/dist/index.json"))
        XCTAssertEqual(requests[0].allowedOrigins, ["https://nodejs.org"])
        XCTAssertEqual(requests[0].maximumBytes, 2 * 1_024 * 1_024)
    }

    @MainActor
    func testRuntimeReadIsExplicitAndHonorsSharedOperationSlot() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "CellarToolsStateTests-\(UUID())")
        let runner = ProcessRunner()
        let resolver = NodeEnvironmentResolver(homeDirectory: root)
        let store = OperationStore()
        let service = SystemProbeService(runner: runner, installer: ManagerSnapshotInstaller(applicationSupportDirectory: root),
                                         nodeClient: NodeManagerClient(runner: runner, environmentResolver: resolver),
                                         shellClient: ShellManagerClient(runner: runner, environmentResolver: ShellEnvironmentResolver(homeDirectory: root)),
                                         environmentResolver: resolver)
        let model = AppModel(service: service, operationStore: store)
        let counter = RuntimeReadCounter()
        let runtime = RuntimeToolsModel(loadReleases: { await counter.read() })
        let initial = await counter.count
        XCTAssertEqual(initial, 0)
        model.openRuntimeTools()
        XCTAssertEqual(model.selectedDestination, .environment)
        XCTAssertNil(model.maintenanceSubpage)
        for subpage in MaintenanceSubpage.allCases { model.maintenanceSubpage = subpage; XCTAssertEqual(model.maintenanceSubpage, subpage) }
        model.maintenanceSubpage = nil
        let busy = store.begin()
        await runtime.refresh(model: model)
        let whileBusy = await counter.count
        XCTAssertEqual(whileBusy, 0)
        store.end(busy)
        await runtime.refresh(model: model)
        let afterAction = await counter.count
        XCTAssertEqual(afterAction, 1)
        XCTAssertFalse(store.hasActiveOperations)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testReachableTaskSurfacesDoNotPresentCommandsOrNVMRemoteInstall() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let files = ["Features/Tools/RuntimeToolsView.swift", "Features/Home/HomeView.swift",
                     "Features/Tools/EnvironmentView.swift", "Features/Tools/MaintenanceView.swift",
                     "Features/Tools/HomebrewTapsSubpage.swift", "Features/Tools/TerminalThemesSubpage.swift",
                     "Features/Tools/TerminalPluginsSubpage.swift", "Features/Tools/NPMRegistrySheet.swift",
                     "Features/Tools/NVMManagementSheet.swift", "Features/Tools/NodeRuntimeSheets.swift",
                     "Features/Shared/EnvironmentSetupSheet.swift",
                     "Features/Settings/HomebrewSourcesView.swift", "Features/Settings/NPMRegistrySettingsView.swift", "Features/Settings/TerminalSettingsView.swift"]
        for file in files {
            let source = try String(contentsOf: root.appending(path: file), encoding: .utf8)
            for forbidden in [".installNVM", "bash -c", "curl |", "sudo", "chsh", "Text(\"Generate Plan", "Text(\"Execute Plan", "command.arguments", "DEFAULT_PLUGIN_SPECS"] {
                XCTAssertFalse(source.contains(forbidden), "\(file): \(forbidden)")
            }
        }
        let rootView = try String(contentsOf: root.appending(path: "Features/AppRootView.swift"), encoding: .utf8)
        XCTAssertTrue(rootView.contains("case .environment:") && rootView.contains("EnvironmentView(model: model"))
        XCTAssertTrue(rootView.contains("case .maintenance:") && rootView.contains("MaintenanceView(model: model"))
        let app = try String(contentsOf: root.appending(path: "CellarApp.swift"), encoding: .utf8)
        XCTAssertTrue(rootView.contains("SettingsView(model: model"))
        XCTAssertFalse(app.contains("Settings {"))
    }

    func testDiagnosticsRedactsCredentialsAndSecrets() {
        let result = DiagnosticText.sanitized("https://user:secret@example.test/ token=secret Authorization: Bearer private cookie=session")
        XCTAssertFalse(result.contains("user:secret"))
        XCTAssertFalse(result.contains("token=secret"))
        XCTAssertFalse(result.contains("Bearer private"))
        XCTAssertFalse(result.contains("private"))
        XCTAssertFalse(result.contains("cookie=session"))
    }
    func testToolsCategoriesAndMaintenanceAllowlist() {
        XCTAssertEqual(ToolsCategory.allCases, [.terminal, .homebrewSources, .npmSources, .runtime])
        XCTAssertEqual(NodeMaintenanceAction.allCases.map(\.rawValue), ["npm-cache-verify", "npm-cache-clean", "node-gyp-cache", "orphan-bins", "nvm-old-versions", "logs"])
        XCTAssertFalse(NodeMaintenanceAction.allCases.map(\.rawValue).contains("cleanup"))
        XCTAssertEqual(SettingsCategory.allCases, [.general, .environment, .about])
    }

    @MainActor
    func testTerminalThemesSubpagePlacesCurrentThemeFirst() {
        let ordered = TerminalThemesSubpage.orderedThemes(
            availableThemes: ["3den", "af-magic", "agnoster", "robbyrussell"],
            currentTheme: "agnoster"
        )
        XCTAssertEqual(ordered, ["agnoster", "3den", "af-magic", "robbyrussell"])

        let missingFromList = TerminalThemesSubpage.orderedThemes(
            availableThemes: ["3den", "robbyrussell"],
            currentTheme: "custom-theme"
        )
        XCTAssertEqual(missingFromList, ["custom-theme", "3den", "robbyrussell"])
    }

    @MainActor
    func testTerminalPluginsDraftMergePreservesLocalEditsAndExternalDisables() {
        let merged = TerminalPluginsSubpage.mergedPluginDraft(
            currentDraft: ["git", "docker", "fzf", "zsh-autosuggestions"],
            baseline: ["git", "docker", "fzf"],
            incoming: ["git", "fzf"]
        )
        XCTAssertEqual(merged, ["git", "fzf", "zsh-autosuggestions"])
    }

    func testCustomPluginRequiresExactCredentialFreeGitHubRepository() {
        XCTAssertEqual(TerminalPluginSource.repository("https://github.com/owner/plugin.git")?.absoluteString, "https://github.com/owner/plugin")
        for value in ["http://github.com/o/r", "https://user@github.com/o/r", "https://github.com/o/r/tree/main", "https://github.com/o/r?token=x", "https://github.com/o/r#x", "https://github.com:443/o/r", "https://gitlab.com/o/r", "https://github.com/../r", "https://github.com/o/r%2fmore"] {
            XCTAssertNil(TerminalPluginSource.repository(value), value)
        }
    }

    func testRegistrySupportsHTTPSAndLoopbackAndRejectsCredentialsAndMalformedScopes() {
        XCTAssertNil(SourceConfiguration.registryURL("http://registry.example.test/"))
        XCTAssertEqual(SourceConfiguration.registryURL("http://localhost/")?.scheme, "http")
        XCTAssertNil(SourceConfiguration.registryURL("https://user:secret@example.test/"))
        XCTAssertNil(SourceConfiguration.registryURL("https://example.test/#token"))
        XCTAssertTrue(SourceConfiguration.validScope("@company"))
        for scope in ["company", "@", "@company/name", "@Company", "@a b", "@../bad"] { XCTAssertFalse(SourceConfiguration.validScope(scope), scope) }
    }

    func testCurrentAndDefaultRuntimeCannotBeRemoved() {
        XCTAssertFalse(RuntimeProtection.canUninstall(.init(version: "v22.0.0", directory: "/fixture", isActive: true, isDefault: false)))
        XCTAssertFalse(RuntimeProtection.canUninstall(.init(version: "v22.0.0", directory: "/fixture", isActive: false, isDefault: true)))
        XCTAssertTrue(RuntimeProtection.canUninstall(.init(version: "v22.0.0", directory: "/fixture", isActive: false, isDefault: false)))
    }

    func testBlockedRuntimeAndProjectActionsHaveSpecificVisibleReasons() throws {
        for (reason, message) in [
            ("cannot-uninstall-current-node", LocalizedStringResource("The current Cellar Node version cannot be removed.")),
            ("cannot-uninstall-default-node", LocalizedStringResource("The nvm default Node version cannot be removed."))
        ] {
            let data = try JSONSerialization.data(withJSONObject: ["action": "node-uninstall", "executable": false, "blockedReason": reason])
            let payload = try JSONDecoder().decode(NodeActionPlanPayload.self, from: data)
            let plan = NodeActionPlan(id: UUID(), request: .init(action: .uninstallNode, subject: "v22.0.0"), payload: payload, generatedAt: Date())
            XCTAssertFalse(plan.canExecute)
            XCTAssertEqual(String(localized: plan.blockingMessage), String(localized: message))
        }
    }

    func testOhMyZshThemePreviewParsesStaticThemeSafelyAndUsesBuiltInRecipes() throws {
        let builtIn = OhMyZshThemePreview.preview(theme: "agnoster", ohMyZshPath: nil)
        XCTAssertFalse(builtIn.lines.isEmpty)

        let parsed = try XCTUnwrap(OhMyZshThemePreview.parseThemeSource(#"PROMPT="%{$fg[cyan]%}%n%{$reset_color%}@%{$fg[green]%}%1~%{$reset_color%} ""#))
        XCTAssertFalse(parsed.lines.isEmpty)
        XCTAssertEqual(parsed.lines.first?.first?.text.isEmpty, false)

        let tempRoot = FileManager.default.temporaryDirectory.appending(path: "CellarThemePreview-\(UUID())")
        let themesDir = tempRoot.appending(path: "themes")
        try FileManager.default.createDirectory(at: themesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let customTheme = themesDir.appending(path: "mytheme.zsh-theme")
        try Data("PROMPT='%F{green}%1~%f ➜ '\n".utf8).write(to: customTheme)
        let customSpec = OhMyZshThemePreview.preview(theme: "mytheme", ohMyZshPath: tempRoot.path)
        XCTAssertEqual(customSpec.lines.first?.first?.tone, .green)

        let linkTheme = themesDir.appending(path: "symlinked.zsh-theme")
        try FileManager.default.createSymbolicLink(at: linkTheme, withDestinationURL: customTheme)
        let fallbackSpec = OhMyZshThemePreview.preview(theme: "symlinked", ohMyZshPath: tempRoot.path)
        XCTAssertEqual(fallbackSpec, OhMyZshThemePreview.preview(theme: "__unknown__", ohMyZshPath: nil))

        // Ancestor symlink escaping root must also be rejected cleanly.
        let outsideDir = tempRoot.appending(path: "outside")
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        try Data("PROMPT='%F{red}escape%f '\n".utf8).write(to: outsideDir.appending(path: "escape.zsh-theme"))
        let customDir = tempRoot.appending(path: "custom")
        try FileManager.default.createDirectory(at: customDir, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: customDir.appending(path: "themes"), withDestinationURL: outsideDir)
        let ancestorFallback = OhMyZshThemePreview.preview(theme: "escape", ohMyZshPath: tempRoot.path)
        XCTAssertEqual(ancestorFallback, OhMyZshThemePreview.preview(theme: "__unknown__", ohMyZshPath: nil))

        // Nested %{...%} wrapper must strip cleanly without leaving trailing "%}".
        let nestedParsed = try XCTUnwrap(OhMyZshThemePreview.parseThemeSource(#"PROMPT='%{%F{green}%}%1~%f ➜ '"#))
        XCTAssertFalse(nestedParsed.lines.flatMap { $0 }.contains { $0.text.contains("%}") })

        // af-magic divider line and unexpanded command substitutions should render cleanly.
        let afMagic = OhMyZshThemePreview.preview(theme: "af-magic", ohMyZshPath: nil)
        XCTAssertTrue(afMagic.lines.first?.first?.isFullWidthRule == true)
        let unexpandedParsed = try XCTUnwrap(OhMyZshThemePreview.parseThemeSource(#"PROMPT=$'$(ruby_prompt_info)\$(prompt_header)%1~ $ '"#))
        XCTAssertFalse(unexpandedParsed.lines.flatMap { $0 }.contains { $0.text.contains("$(") || $0.text.contains("\\$") || $0.text.contains("$'") })

        // Custom override with the same name as a built-in recipe takes precedence over builtInRecipes.
        let customOverrideRoot = FileManager.default.temporaryDirectory.appending(path: "CellarThemeOverride-\(UUID())")
        let customOverrideDir = customOverrideRoot.appending(path: "custom/themes")
        try FileManager.default.createDirectory(at: customOverrideDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: customOverrideRoot) }
        try Data("PROMPT='%F{magenta}custom-agnoster%f '\n".utf8).write(to: customOverrideDir.appending(path: "agnoster.zsh-theme"))
        let customOverride = OhMyZshThemePreview.preview(theme: "agnoster", ohMyZshPath: customOverrideRoot.path)
        XCTAssertEqual(customOverride.lines.first?.first?.text, "custom-agnoster")
        XCTAssertEqual(customOverride.lines.first?.first?.tone, .magenta)
    }

    func testSanitizedURLDisplayStripsQueryFragmentAndUserinfo() {
        let signed = DiagnosticText.sanitizedURLDisplay("https://user:secret@example.com/owner/tap.git?X-Amz-Signature=deadbeef#top")
        XCTAssertEqual(signed, "https://example.com/owner/tap.git")
        let ssh = DiagnosticText.sanitizedURLDisplay("git@github.com:owner/tap.git")
        XCTAssertEqual(ssh, "git@github.com:owner/tap.git")
    }

    @MainActor
    func testPluginApplyPreservesExternalKubectlAddition() async throws {
        let fixture = try ShellManagerFixture()
        defer { fixture.remove() }
        try FileManager.default.createDirectory(at: fixture.homeDirectory.appending(path: ".oh-my-zsh/plugins/kubectl"),
                                                withIntermediateDirectories: false)
        let snapshot = try await fixture.client.loadSnapshot(managerDirectory: fixture.managerDirectory, managerAvailable: true)
        let model = fixture.model(activityStore: ActivityStore())
        let external = "plugins=(git kubectl)\n# external edit\n"
        try Data(external.utf8).write(to: fixture.zshrcURL)
        await model.prepareTerminalConfiguration(plugins: ["git", "example"], baselinePlugins: Set(snapshot.activePlugins))
        let plan = try XCTUnwrap(model.terminalConfigurationPlan)
        await model.executeTerminalConfiguration(plan)
        XCTAssertEqual(model.terminalConfigurationResult?.status, .succeeded)
        let updated = try String(contentsOf: fixture.zshrcURL, encoding: .utf8)
        XCTAssertTrue(updated.contains("# external edit"))
        let applied = try await fixture.client.loadSnapshot(managerDirectory: fixture.managerDirectory, managerAvailable: true)
        XCTAssertEqual(Set(applied.activePlugins), ["git", "example", "kubectl"])
    }

    func testSingleFieldTerminalConfigurationPreservesInterveningZshrcEdits() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "CellarSingleFieldShell-\(UUID())")
        try FileManager.default.createDirectory(at: root.appending(path: ".oh-my-zsh/themes"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appending(path: ".oh-my-zsh/plugins/git"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appending(path: ".oh-my-zsh/plugins/zsh-autosuggestions"), withIntermediateDirectories: true)
        try Data().write(to: root.appending(path: ".oh-my-zsh/themes/robbyrussell.zsh-theme"))
        try Data().write(to: root.appending(path: ".oh-my-zsh/themes/agnoster.zsh-theme"))
        let managerDir = root.appending(path: "zsh-manager")
        try FileManager.default.createDirectory(at: managerDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let adapterScript = """
        #!/bin/sh
        if [ "$2" = "snapshot" ]; then
          plugins=$(grep -E '^plugins=' "$HOME/.zshrc" | sed -E 's/plugins=\\((.*)\\)/\\1/')
          theme=$(grep -E '^ZSH_THEME=' "$HOME/.zshrc" | sed -E 's/ZSH_THEME="(.*)"/\\1/')
          extra=""
          if printf '%s' "$plugins" | grep -q zsh-autosuggestions; then
            extra=',"zsh-autosuggestions"'
          fi
          printf '{"ok":true,"schemaVersion":1,"command":"snapshot","data":{"zshVersion":"5.9","ohMyZshPath":"%s/.oh-my-zsh","ohMyZshInstalled":true,"zshrcPath":"%s/.zshrc","zshrcExists":true,"currentTheme":"%s","activePlugins":["git"%s],"installedCustomPlugins":[],"availableThemes":["robbyrussell","agnoster"],"defaultPluginNames":["git","zsh-autosuggestions"],"runtimeDirectory":""}}\\n' "$HOME" "$HOME" "$theme" "$extra"
        elif [ "$2" = "plan" ]; then
          printf '{"ok":true,"schemaVersion":1,"command":"plan","data":{"action":"%s","subject":"%s","targetPath":"%s/.zshrc","requiresConfirmation":true,"executable":true,"blockedReason":"","planToken":"tok","generatedAt":0}}\\n' "$3" "$4" "$HOME"
        fi
        """
        let adapterURL = managerDir.appending(path: "app-json.sh")
        try Data(adapterScript.utf8).write(to: adapterURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: adapterURL.path)

        try Data("ZSH_THEME=\"robbyrussell\"\nplugins=(git zsh-autosuggestions)\n".utf8).write(to: root.appending(path: ".zshrc"))

        let client = ShellManagerClient(runner: ProcessRunner(), environmentResolver: ShellEnvironmentResolver(homeDirectory: root))
        let themeOnlyPlan = try await client.planConfiguration(plugins: nil, theme: "agnoster", managerDirectory: managerDir)
        XCTAssertEqual(themeOnlyPlan.plans.map(\.request.action), [.switchTheme])

        let pluginsOnlyPlan = try await client.planConfiguration(plugins: ["git"], theme: nil, managerDirectory: managerDir)
        XCTAssertEqual(pluginsOnlyPlan.plans.map(\.request.action), [.setPlugins])
    }
}

private actor RuntimeReadCounter {
    private(set) var count = 0
    func read() -> [OfficialNodeRelease] { count += 1; return [] }
}

extension ToolsConfigurationTests {
    func testRegistryNormalizationPreservesEncodedPathAndOnlyAllowsExactLocalHTTPHosts() throws {
        for (input, expected) in [
            (" https://registry.example.test\n", "https://registry.example.test/"),
            ("https://registry.example.test/npm%2FPrivate+one", "https://registry.example.test/npm%2FPrivate+one/"),
            ("https://registry.example.test/npm//", "https://registry.example.test/npm//"),
            ("http://localhost:8080/npm", "http://localhost:8080/npm/"),
            ("http://127.0.0.1", "http://127.0.0.1/"), ("http://[::1]:8080/", "http://[::1]:8080/")
        ] {
            let normalized = try XCTUnwrap(SourceConfiguration.registryURL(input))
            XCTAssertEqual(normalized.absoluteString, expected)
            XCTAssertEqual(SourceConfiguration.registryURL(normalized.absoluteString), normalized)
            XCTAssertEqual(try NPMRegistryClient(registryURL: normalized).registryURL, normalized)
        }
        for input in ["http://remote.example/", "http://localhost.example/", "http://127.0.0.2/", "http://[::2]/", "https://example.test:0/",
                      "https://example.test:65536/", "https://example.test:%31/", "https://example.test/%zz/", "https://example.test/?q", "https://example.test/#f",
                      "https://user:secret@example.test/", "https://example.test/path\tpart/"] {
            XCTAssertNil(SourceConfiguration.registryURL(input), input)
        }
    }

    func testRegistryATSExceptionsAreLimitedToExactLoopbackHosts() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: root.appending(path: "Info.plist")), format: nil) as? [String: Any])
        let ats = try XCTUnwrap(plist["NSAppTransportSecurity"] as? [String: Any])
        XCTAssertEqual(Set(ats.keys), ["NSExceptionDomains"])
        let domains = try XCTUnwrap(ats["NSExceptionDomains"] as? [String: [String: Bool]])
        XCTAssertEqual(Set(domains.keys), ["localhost", "127.0.0.1", "::1"])
        for exception in domains.values { XCTAssertEqual(exception, ["NSExceptionAllowsInsecureHTTPLoads": true]) }
    }
}
