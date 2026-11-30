<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>Une application macOS native pour vos outils Homebrew, Node.js et Zsh.</p>
  <p>
    <a href="../README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a> ·
    <a href="README.zh-TW.md">繁體中文</a> ·
    <a href="README.ja.md">日本語</a> ·
    <a href="README.ko.md">한국어</a> ·
    <a href="README.de.md">Deutsch</a> ·
    <strong>Français</strong> ·
    <a href="README.es.md">Español</a>
  </p>
</div>

Cellar rassemble les Formulae et Casks Homebrew, les paquets npm globaux, les versions de Node.js gérées par nvm ainsi que la configuration Oh My Zsh dans une seule application macOS. Visualisez ce qui est installé, mettez à jour ou nettoyez en toute sécurité et configurez votre environnement sans mémoriser d'options ni jongler entre plusieurs terminaux.

**[Télécharger pour macOS](https://github.com/SlippinDylan/Cellar/releases)** · [Guide de développement](development.md)

> [!NOTE]
> Cellar est actuellement en bêta publique (`v0.1.0-beta`) pour **macOS 26 (Tahoe) ou ultérieur** sur **Apple Silicon**. Les versions bêta intègrent les mises à jour Sparkle et la distribution via le cask bêta.

## Fonctionnalités

- **Accueil et configuration guidée** — État de Homebrew, Node.js, npm, nvm et Zsh en un coup d'œil. Sur un Mac vierge, Cellar lance l'installation des Command Line Tools, installe le paquet officiel vérifié `Homebrew.pkg` (avec ajout automatique du PATH dans `~/.zprofile`) et permet d'installer Node.js.
- **Bibliothèque** — Parcourez, recherchez et filtrez vos Formulae, Casks et paquets npm globaux au même endroit. Mettez à jour un paquet ou un lot filtré, et vérifiez la portée exacte — y compris les données associées vérifiées pour les Casks — avant toute désinstallation.
- **Découvrir** — Recherchez dans Homebrew et npm, installez directement depuis les cartes ou mettez en file d'attente plusieurs paquets d'un même type via **Installation par lot** dans la barre d'outils.
- **Environnement** — Gérez les thèmes Oh My Zsh (avec aperçu en lecture seule) et les plugins, les Homebrew Taps, les registres npm par défaut ou par scope, ainsi que les versions globales de Node.js via nvm.
- **Maintenance** — Lancez les diagnostics Homebrew, vérifiez et videz le `_cacache` npm en un flux unifié, estimez et nettoyez le cache Homebrew, rangez les fichiers Zsh (compdumps et sauvegardes avec dossiers personnalisables) et supprimez le cache `node-gyp`, les liens npm cassés ou les versions nvm inutilisées.

Cellar prend en charge **8 langues** (anglais, chinois simplifié, chinois traditionnel, japonais, coréen, allemand, français et espagnol), suit par défaut la langue de macOS et reçoit ses mises à jour via **Sparkle**.

## Installation

Nécessite **macOS 26 (Tahoe) ou ultérieur** sur **Apple Silicon (`arm64`)**. Homebrew, Node.js, npm et nvm ne sont pas embarqués dans l'application : Cellar gère les outils installés sur votre Mac.

### Homebrew (Bêta)

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG

Téléchargez `Cellar-<version>.dmg` depuis [GitHub Releases](https://github.com/SlippinDylan/Cellar/releases), ouvrez l'image disque et glissez `Cellar.app` dans **Applications**.

> [!IMPORTANT]
> Les versions publiées sont signées avec un certificat Apple Development sans notarisation Apple. Si Gatekeeper bloque le premier lancement, supprimez l'attribut de quarantaine après avoir copié l'app dans Applications :
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## Sécurité et confidentialité

- **Local d'abord, zéro télémétrie** — Aucun compte, aucune analyse, aucun serveur propre. Les requêtes et installations contactent uniquement les registres officiels ou vos sources configurées ; en l'absence d'icône `.app` locale, les icônes officielles des Casks sont récupérées depuis [CaskFlow](https://github.com/alielsokary/CaskFlow) via `cdn.jsdelivr.net`.
- **Aperçu avant chaque modification** — Installations par lot, désinstallations, nettoyages de cache, rangement Zsh et réglages affichent toujours leur portée avant exécution. Cellar n'exécute jamais Homebrew `autoremove`, ne touche pas aux `.nvmrc` ou `node_modules` de projet et ne collecte aucun mot de passe (macOS gère nativement l'autorisation administrateur et l'accès complet au disque).

| Données locales | Emplacement |
|---|---|
| Copies d'exécution Manager embarquées | `~/Library/Application Support/Cellar/Managers/<version>/` |
| Journaux (sans commandes ni sorties brutes) | `~/Library/Logs/Cellar/` |
| Icônes d'applications en cache | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## Compiler depuis les sources

<details>
<summary>Afficher les instructions de compilation</summary>

Nécessite **macOS 26+** et **Xcode 26+**. Les builds Debug utilisent la signature locale ad-hoc (`Sign to Run Locally`), sans compte développeur Apple requis.

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

Dans Xcode, sélectionnez le schéma **Cellar**, **My Mac** et **Debug**, puis appuyez sur **⌘R**.

Ou en ligne de commande :

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

L'application compilée se trouve dans `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`. Pour les tests, l'architecture et l'empaquetage des releases, consultez le [Guide de développement](development.md) et l'[Index de la documentation](README.md) (en chinois).

</details>
