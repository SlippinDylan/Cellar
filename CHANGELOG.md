# Changelog

All notable user-facing changes to Cellar are documented in this file.

## [Unreleased]

## [0.1.0-beta.5] - 2026-11-30

### Added

- Added selectable Homebrew cache cleanup categories (`Outdated & Stale Archives` and `Current & Recent Package Downloads`) with live item counts, size estimates, and scope preview.

### Improved

- Aligned Cask uninstall footer warnings inline with the action buttons and hid them once uninstallation completes.
- Added `Cancel` and `Retry` actions alongside the official Homebrew website link when Homebrew setup fails.

### Fixed

- Verified global package uninstalls under npm 11 when `dependencies` is omitted from `npm ls -g --json`, while still detecting broken global `bin` symlink residues.
- Coordinated pre- and post-installation refreshes around Homebrew Node installation and guarded `AppModel.refresh()` synchronously against concurrent re-entrancy.

## [0.1.0-beta.4] - 2026-11-30

### Added

- Added Homebrew cache cleanup with dry-run preview, per-item disk usage estimates, download reference checks, and partial-completion tracking.
- Added custom cache and backup directory selection for Zsh file tidying, plus static read-only previews for Oh My Zsh themes.
- Split Environment and Maintenance into dedicated sidebar destinations, merged About into Settings, flattened Library scope tabs, and moved Batch Install into the Discover toolbar.

### Improved

- Unified npm Cache verification and cleanup into a single verify-then-clean flow, with accurate non-empty `_cacache` disk usage previews and without exposing internal manager log retention controls.
- Updated eight-language localization coverage and automated localization validation across all presentation views.

### Fixed

- Hardened Homebrew cache cleanup against symlinked or newly referenced downloads, thousands-separated file counts in `brew cleanup -n` output, and mid-run cancellations.
- Hardened Zsh file tidying and Oh My Zsh plugin updates with safe directory descriptor checks, atomic `0o600` backups, case-insensitive reserved path guards, clean cancellation rollback, and delta-based plugin merging.
- Shared a single package update queue across Library and Discover, tracked modal presentation on the Settings diagnostics sheet, locked running maintenance checks against dismissal, and added the official Homebrew website link when Homebrew setup fails.

## [0.1.0-beta.3] - 2026-11-27

### Improved

- Aligned modal body content, omitted empty footers on loading sheets, replaced plain-text running footers with disabled action buttons, and removed the redundant box wrapper on clean npm cache verification results.
- Redesigned the Batch Install sheet with a taller package editor, a top-right header progress counter, the sequential execution note below the item grid, zero-jump in-place status transitions, and preserved npm context through execution and results.
- Redesigned the Uninstall sheet into a narrower 500pt vertical header layout with grouped Cask removal sections, shortened SHA-256 download cache names with parent directories, full-width warnings, and stable footer buttons.

### Fixed

- Fixed preparing global npm package uninstalls when the bundled manager reports `alreadyInstalled: true`.
- Animated the toolbar refresh indicator during initial and background Library update checks.

## [0.1.0-beta.2] - 2026-11-27

### Improved

- Compacted confirmation, completion, and progress sheets across Terminal, Tap, npm, Node, Home setup, and Maintenance views so short content hugs tightly without excess blank boxes.
- Simplified the Oh My Zsh and Zsh tidy confirmation sheets by folding target paths directly into the description when no file list is needed.
- Redesigned all Batch Install stages (checking indicator in footer, compact two-column review grid, live per-item spinners during execution, and unified result tiles).
- Removed the duplicate spinner inside the Formula and npm uninstall modal.

### Fixed

- Retried transient GitHub API errors, shared ETag caching when verifying the official Homebrew installer, and reported API rate limits explicitly.
- Fixed installing uninstalled global npm packages (such as `@antfu/ni`) on npm 11 when `npm ls -g <pkg> --depth=0 --json` omits the `dependencies` object.
- Preserved Discover search query, scope, and results across sidebar switches, fixed Homebrew cards remaining stuck on Uninstall after removal, and tinted uninstall card spinners red.
- Prevented the Batch Install package editor from clipping the last line horizontally after deleting rows.

## [0.1.0-beta.1] - 2026-11-27

### Added

- Native macOS 26+ Apple Silicon app with task-oriented Home, Library, Discover, Environment, Maintenance, Settings, and About navigation.
- Unified management for Homebrew Formulae and Casks, global npm packages bound to explicit Node environments, nvm-managed Node.js runtimes, Homebrew Taps, npm registries, and Oh My Zsh themes and plugins.
- First-run onboarding guide with animated intro and completion celebration, four-step environment check, auto-closing Full Disk Access permission guidance, Command Line Tools polling, silent verified `Homebrew.pkg` installation, automatic Terminal PATH setup (`~/.zprofile`), and one-click Node.js installation via Homebrew.
- App Store-style horizontal catalog cards with inline pending-update grouping, trailing circular progress indicators, sequential install/update queueing on Discover and Library cards, and global Discover search prioritizing the active tab while caching other scopes in the background.
- Enhanced Homebrew Cask uninstall with ownership-verified related-data cleanup, bounded confirmation plans, and optional one-shot macOS administrator authorization.
- Unified Maintenance grid with Homebrew diagnostics, npm cache verification, batch installation, bounded cleanup modals, and native macOS-style section footers across settings and environment forms.
- Configurable local file logging, session diagnostics redaction, Sparkle signed updates, drag-to-install DMG packaging, and full eight-language interface localization following system preferences by default.

### Improved

- Unified uninstall, terminal, tap, npm registry, Node, and update-all sheets so confirmation, progress, and completion stay within a single modal dialog constrained to the parent window width.
- Simplified the npm Registry settings layout with localized Chinese/English section headings and merged scope actions, and refined the uninstall sheet footer layout.
- Unified onboarding setup cards with trailing install actions, active spinners, right-aligned completion checkmarks, and inline progress bars.

### Fixed

- Fixed Library refresh timing so pending updates reload after a manual refresh, treated `brew outdated` as authoritative for updates, and displayed actual installed `.app` versions for auto-updating Casks.
- Locked onboarding navigation and window/app quit while installation or checks are running (with a single-button "Got It" alert), prevented Homebrew status from flashing "Not Installed" after silent installation, and cleared stale onboarding banners.
- Hardened app termination, read-only subprocess cancellation, clean-machine startup without Node/npm or Command Line Tools, and sheet confirmation guards.
- Removed the redundant global top task feedback banner, inline result cards, and Setup Guide entries from Settings and the menu bar.
