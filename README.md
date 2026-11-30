<div align="center">
  <img src="docs/images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>A native macOS home for your Homebrew, Node.js, and Zsh tools.</p>
  <p>
    <strong>English</strong> ·
    <a href="docs/README.zh-CN.md">简体中文</a> ·
    <a href="docs/README.zh-TW.md">繁體中文</a> ·
    <a href="docs/README.ja.md">日本語</a> ·
    <a href="docs/README.ko.md">한국어</a> ·
    <a href="docs/README.de.md">Deutsch</a> ·
    <a href="docs/README.fr.md">Français</a> ·
    <a href="docs/README.es.md">Español</a>
  </p>
</div>

Cellar brings Homebrew Formulae and Casks, global npm packages, nvm-managed Node.js versions, and Oh My Zsh configuration together in a single macOS app. See what is installed, update or clean up safely, and configure your environment without memorizing flags or juggling terminals.

**[Download for macOS](https://github.com/SlippinDylan/Cellar/releases)** · [Development Guide](docs/development.md)

> [!NOTE]
> Cellar is currently in public beta (`v0.1.0-beta`) for **macOS 26 (Tahoe) or later** on **Apple Silicon**. Beta builds include Sparkle updates and Homebrew distribution via the beta cask.

## What you can do

- **Home & Guided Setup** — Check Homebrew, Node.js, npm, nvm, and Zsh status at a glance. Install Command Line Tools, verified official `Homebrew.pkg` (with automatic `~/.zprofile` PATH setup), and Node.js directly when starting on a clean Mac.
- **Library** — Browse, search, and filter installed Formulae, Casks, and global npm packages in one view. Update single items or filtered batches, and review exact targets—including verified related data for Casks—before uninstalling.
- **Discover** — Search Homebrew and npm across categories, install directly from package cards, or queue multiple packages of the same type with **Batch Install** from the toolbar.
- **Environment** — Manage Oh My Zsh themes (with read-only previews) and plugins, Homebrew Taps, default and scoped npm Registries, and nvm-managed global Node.js installations.
- **Maintenance** — Run Homebrew diagnostics, verify and clear npm `_cacache` in one unified flow, preview and clean Homebrew caches with disk-usage estimates, tidy Zsh compdumps and backups (with custom cache/backup directories), and clean up `node-gyp` caches, broken npm links, or unused nvm versions.

Cellar speaks **8 languages** (English, Simplified Chinese, Traditional Chinese, Japanese, Korean, German, French, and Spanish), following your macOS setting by default, and supports automatic in-app updates via **Sparkle**.

## Install

Requires **macOS 26 (Tahoe) or later** on **Apple Silicon (`arm64`)**. Cellar manages Homebrew, Node.js, npm, and nvm on your Mac rather than bundling them inside the app.

### Homebrew (Beta)

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG

Download `Cellar-<version>.dmg` from [GitHub Releases](https://github.com/SlippinDylan/Cellar/releases), open the disk image, and drag `Cellar.app` to **Applications**.

> [!IMPORTANT]
> Releases are signed with an Apple Development certificate and are not notarized by Apple. If macOS Gatekeeper blocks the first launch, clear the quarantine attribute after moving `Cellar.app` to Applications:
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## Safety and privacy

- **Local-first, zero telemetry** — Cellar has no accounts, analytics, or backend. Queries and installs talk only to official registries or sources you configure; fallback Cask icons are fetched from [CaskFlow](https://github.com/alielsokary/CaskFlow) via `cdn.jsdelivr.net` only when a local `.app` icon is unavailable.
- **Preview before changing** — Batch actions, uninstalls, cache cleanup, Zsh tidying, and configuration edits always present their exact scope first. Cellar never runs Homebrew `autoremove`, never touches per-project `.nvmrc` or local `node_modules`, and never collects passwords (macOS handles admin authorization and Full Disk Access natively).

| Local data | Location |
|---|---|
| Bundled Manager runtime copies | `~/Library/Application Support/Cellar/Managers/<version>/` |
| Logs (excluding raw commands/output) | `~/Library/Logs/Cellar/` |
| Cached software icons | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## Build from source

<details>
<summary>Show source build instructions</summary>

Requires **macOS 26+** and **Xcode 26+**. Debug builds use local ad-hoc signing (`Sign to Run Locally`), so no Apple developer account is needed.

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

Select the **Cellar** scheme, **My Mac**, and **Debug**, then press **⌘R**.

Or build from the command line:

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

The built app is placed at `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`. For tests, architecture, and release packaging details, see the [Development Guide](docs/development.md) and [Documentation Index](docs/README.md) (Chinese).

</details>
