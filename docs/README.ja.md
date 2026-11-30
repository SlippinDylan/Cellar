<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>Homebrew、Node.js、Zsh ツールをひとつにまとめるネイティブ macOS アプリ。</p>
  <p>
    <a href="../README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a> ·
    <a href="README.zh-TW.md">繁體中文</a> ·
    <strong>日本語</strong> ·
    <a href="README.ko.md">한국어</a> ·
    <a href="README.de.md">Deutsch</a> ·
    <a href="README.fr.md">Français</a> ·
    <a href="README.es.md">Español</a>
  </p>
</div>

Cellar は、Homebrew の Formula / Cask、グローバル npm パッケージ、nvm で管理された Node.js バージョン、そして Oh My Zsh の設定をひとつの macOS アプリに統合します。コマンドラインのオプションを覚えたりターミナルを行き来したりすることなく、導入済みツールの確認、安全なアップデート、不要キャッシュの整理が行えます。

**[macOS 版をダウンロード](https://github.com/SlippinDylan/Cellar/releases)** · [開発ガイド](development.md)

> [!NOTE]
> Cellar は現在 **macOS 26 (Tahoe) 以降**・**Apple Silicon** 向けのパブリックベータ（`v0.1.0-beta`）です。ベータ版では Sparkle によるアプリ内アップデートと beta Cask での配布に対応しています。

## 主な機能

- **ホームとセットアップ案内** — Homebrew、Node.js、npm、nvm、ターミナルの状態を一目で確認できます。未導入の環境では Command Line Tools の導入案内、署名・SHA-256 を検証した公式 `Homebrew.pkg` のインストール（`~/.zprofile` への PATH 自動追記を含む）、Node.js のワンクリック導入を行えます。
- **ライブラリ** — インストール済みの Formula、Cask、グローバル npm パッケージをひとつの画面で一覧・検索・絞り込みできます。個別アップデートや絞り込み一括アップデートに対応し、アンインストール前には削除対象（検証済み Cask 関連データを含む）を確認できます。
- **ディスカバー** — カテゴリをまたいで Homebrew と npm を検索し、カードからそのままインストールできるほか、ツールバーの **一括インストール** から同種パッケージをまとめて追加できます。
- **環境設定** — Oh My Zsh テーマ（読み取り専用プレビュー付き）とプラグイン、Homebrew Tap、npm のデフォルト／スコープ別レジストリ、nvm によるグローバル Node.js バージョンを管理します。
- **チェックとメンテナンス** — Homebrew 診断の実行、検証と削除をまとめた npm `_cacache` クリア、容量見積もり付き Homebrew キャッシュ削除、Zsh 補完キャッシュとバックアップ整理（保存先カスタム可）、`node-gyp` キャッシュ・壊れた npm リンク・未使用 nvm バージョンの整理に対応します。

Cellar はシステム設定に追従する **8 言語**（英語、簡体字中国語、繁体字中国語、日本語、韓国語、ドイツ語、フランス語、スペイン語）と、**Sparkle** によるアプリ内アップデートに対応しています。

## インストール

動作要件は **macOS 26 (Tahoe) 以降** および **Apple Silicon (`arm64`)** です。Homebrew、Node.js、npm、nvm はアプリに同梱されず、お使いの Mac 上の環境を管理します。

### Homebrew（Beta）

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG

[GitHub Releases](https://github.com/SlippinDylan/Cellar/releases) から `Cellar-<version>.dmg` をダウンロードして開き、`Cellar.app` を **アプリケーション（Applications）** へドラッグしてください。

> [!IMPORTANT]
> リリース版は Apple Development 証明書で署名されていますが、Apple による公証（Notarization）は受けていません。初回起動時に Gatekeeper でブロックされた場合は、`Applications` へ移動したあと次のコマンドで検疫属性を解除してください。
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## 安全性とプライバシー

- **ローカル完結・テレメトリなし** — アカウント、解析、独自バックエンドは一切ありません。検索や導入は公式レジストリまたは設定済みの接続先にのみ通信し、ローカルの `.app` アイコンが見つからない場合のみ公式 Cask アイコンを `cdn.jsdelivr.net` 経由で [CaskFlow](https://github.com/alielsokary/CaskFlow) から取得します。
- **変更前の事前プレビュー** — 一括操作、アンインストール、キャッシュ削除、Zsh 整理、設定変更はすべて実行前に対象範囲を明示します。Homebrew の `autoremove`、プロジェクト単位の `.nvmrc` やローカル `node_modules` には触れず、パスワードも収集しません（管理者認証とフルディスクアクセスは macOS 標準 UI が処理します）。

| ローカルデータ | 保存先 |
|---|---|
| 同梱 Manager ランタイムのコピー | `~/Library/Application Support/Cellar/Managers/<version>/` |
| ログ（生のコマンドや出力は除外） | `~/Library/Logs/Cellar/` |
| キャッシュされたアプリアイコン | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## ソースからのビルド

<details>
<summary>ソースビルド手順を表示</summary>

**macOS 26 以降** と **Xcode 26 以降** が必要です。Debug ビルドはローカルアドホック署名（`Sign to Run Locally`）を使用するため、Apple 開発者アカウントは不要です。

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

Xcode で **Cellar** スキーム、**My Mac**、**Debug** を選択して **⌘R** で実行します。

コマンドラインからビルドする場合：

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

ビルド成果物は `build/DerivedData-Debug/Build/Products/Debug/Cellar.app` に生成されます。テストや設計、リリースパッケージ手順は[開発ガイド](development.md)および[ドキュメント一覧](README.md)（中国語）を参照してください。

</details>
