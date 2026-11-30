<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>Eine native macOS-App für Homebrew, Node.js und Zsh.</p>
  <p>
    <a href="../README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a> ·
    <a href="README.zh-TW.md">繁體中文</a> ·
    <a href="README.ja.md">日本語</a> ·
    <a href="README.ko.md">한국어</a> ·
    <strong>Deutsch</strong> ·
    <a href="README.fr.md">Français</a> ·
    <a href="README.es.md">Español</a>
  </p>
</div>

Cellar vereint Homebrew-Formulae und -Casks, globale npm-Pakete, über nvm verwaltete Node.js-Versionen sowie die Oh-My-Zsh-Konfiguration in einer einzigen macOS-App. Behalte installierte Werkzeuge im Blick, aktualisiere oder bereinige sie sicher und passe deine Umgebung an, ohne CLI-Optionen auswendig zu lernen oder zwischen Terminals zu wechseln.

**[Für macOS laden](https://github.com/SlippinDylan/Cellar/releases)** · [Entwicklerhandbuch](development.md)

> [!NOTE]
> Cellar befindet sich derzeit in der öffentlichen Beta (`v0.1.0-beta`) für **macOS 26 (Tahoe) oder neuer** auf **Apple Silicon**. Beta-Builds unterstützen In-App-Updates per Sparkle und die Installation über den Beta-Cask.

## Funktionsumfang

- **Startseite & Ersteinrichtung** — Status von Homebrew, Node.js, npm, nvm und Zsh auf einen Blick. Auf einem frischen Mac startet Cellar die Systeminstallation der Command Line Tools, installiert das verifizierte offizielle `Homebrew.pkg` (inklusive `~/.zprofile`-PATH-Einrichtung) und richtet Node.js direkt ein.
- **Bibliothek** — Installierte Formulae, Casks und globale npm-Pakete in einer Ansicht durchsuchen und filtern. Einzelne oder gefilterte Pakete im Stapel aktualisieren und vor dem Deinstallieren den genauen Umfang – einschließlich geprüfter zugehöriger Cask-Daten – einsehen.
- **Entdecken** — Homebrew und npm kategorieübergreifend durchsuchen, direkt über die Karten installieren oder über **Stapelinstallation** in der Symbolleiste mehrere Pakete desselben Typs einreihen.
- **Umgebung** — Oh-My-Zsh-Themes (mit schreibgeschützter Vorschau) und Plugins, Homebrew Taps, Standard- und Scope-spezifische npm-Registries sowie globale nvm-Node.js-Versionen verwalten.
- **Wartung** — Homebrew-Diagnosen ausführen, npm-`_cacache` in einem Schritt prüfen und leeren, Homebrew-Caches samt Größenabschätzung bereinigen, Zsh-Compdumps und Backups aufräumen (mit optionalen Zielordnern) sowie `node-gyp`-Caches, defekte npm-Links und ungenutzte nvm-Versionen entfernen.

Cellar unterstützt **8 Sprachen** (Englisch, Vereinfachtes Chinesisch, Traditionelles Chinesisch, Japanisch, Koreanisch, Deutsch, Französisch und Spanisch), folgt standardmäßig der macOS-Systemsprache und aktualisiert sich über **Sparkle**.

## Installation

Erfordert **macOS 26 (Tahoe) oder neuer** auf **Apple Silicon (`arm64`)**. Homebrew, Node.js, npm und nvm werden von Cellar verwaltet und nicht mit der App gebündelt.

### Homebrew (Beta)

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG

Lade `Cellar-<version>.dmg` aus den [GitHub Releases](https://github.com/SlippinDylan/Cellar/releases) herunter, öffne das Image und ziehe `Cellar.app` in **Programme (Applications)**.

> [!IMPORTANT]
> Releases sind mit einem Apple-Development-Zertifikat signiert, aber nicht von Apple notarisiert. Blockiert macOS Gatekeeper den ersten Start, entferne das Quarantäne-Attribut nach dem Kopieren in den Programme-Ordner:
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## Sicherheit und Datenschutz

- **Lokal zuerst, keine Telemetrie** — Keine Konten, kein Tracking, kein eigenes Backend. Abfragen und Installationen kommunizieren nur mit offiziellen Registries oder von dir konfigurierten Quellen; fehlende lokale Cask-Icons werden nur bei Bedarf über `cdn.jsdelivr.net` von [CaskFlow](https://github.com/alielsokary/CaskFlow) geladen.
- **Vorschau vor jeder Änderung** — Stapelaktionen, Deinstallationen, Cache-Bereinigungen, Zsh-Aufräumen und Konfigurationsänderungen zeigen vorab immer den exakten Umfang. Cellar führt niemals Homebrew `autoremove` aus, ändert keine projektbezogenen `.nvmrc`-Dateien oder lokalen `node_modules` und erfasst keine Passwörter (Administrator-Autorisierung und Festplattenvollzugriff laufen nativ über macOS).

| Lokale Daten | Speicherort |
|---|---|
| Mitgelieferte Manager-Laufzeitkopien | `~/Library/Application Support/Cellar/Managers/<version>/` |
| Protokolle (ohne Rohbefehle/-ausgaben) | `~/Library/Logs/Cellar/` |
| Zwischengespeicherte App-Icons | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## Aus dem Quellcode bauen

<details>
<summary>Anleitung für den Build aus dem Quellcode anzeigen</summary>

Erfordert **macOS 26+** und **Xcode 26+**. Debug-Builds nutzen lokale Ad-hoc-Signierung (`Sign to Run Locally`); ein Apple-Entwicklerkonto ist nicht nötig.

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

Wähle in Xcode das Scheme **Cellar**, **My Mac** sowie **Debug** und drücke **⌘R**.

Oder per Befehlszeile:

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

Die fertige App liegt unter `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`. Hinweise zu Tests, Architektur und Release-Paketen findest du im [Entwicklerhandbuch](development.md) und im [Dokumentationsindex](README.md) (Chinesisch).

</details>
