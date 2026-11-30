<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>在單一原生 macOS 應用程式中，輕鬆管理 Homebrew、Node.js 與 Zsh 工具鏈。</p>
  <p>
    <a href="../README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a> ·
    <strong>繁體中文</strong> ·
    <a href="README.ja.md">日本語</a> ·
    <a href="README.ko.md">한국어</a> ·
    <a href="README.de.md">Deutsch</a> ·
    <a href="README.fr.md">Français</a> ·
    <a href="README.es.md">Español</a>
  </p>
</div>

Cellar 將 Homebrew Formula 與 Cask、npm 全域套件、nvm 管理的 Node.js 版本，以及 Oh My Zsh 設定整合到一個原生 Mac 應用程式之中。無需死記指令參數或來回切換終端機，即可檢視已安裝工具、安全更新並清理多餘快取。

**[下載 macOS 版本](https://github.com/SlippinDylan/Cellar/releases)** · [開發指南](development.md)

> [!NOTE]
> Cellar 目前處於公開測試階段（`v0.1.0-beta`），僅支援執行 **macOS 26 (Tahoe) 或更新版本** 的 **Apple Silicon Mac**。測試版內建 Sparkle 更新，並可透過 beta Cask 安裝。

## 功能一覽

- **首頁與環境引導** — 一眼掌握 Homebrew、Node.js、npm、nvm 與終端機狀態。在全新環境中，可直接引導系統安裝 Command Line Tools、驗證後安裝官方 `Homebrew.pkg`（自動設定 `~/.zprofile` PATH）及安裝 Node.js。
- **軟體庫** — 在單一視圖中瀏覽、搜尋並篩選已安裝的 Formula、Cask 與 npm 全域套件；支援單項或依篩選條件批次更新，並在解除安裝前清楚預覽移除範圍（包含經核驗的 Cask 關聯資料）。
- **探索** — 跨分類搜尋 Homebrew 與 npm 套件，直接從卡片安裝，或透過工具列的 **批次安裝** 一次排程安裝多個同類型工具。
- **環境設定** — 管理 Oh My Zsh 主題（支援唯讀預覽）與外掛、Homebrew Tap、npm 預設與 Scope 來源，以及由 nvm 管理的全域 Node.js 版本。
- **檢查與維護** — 執行 Homebrew 診斷、透過「先驗證後清理」流程清空 npm `_cacache`、搭配磁碟空間估算預覽並清理 Homebrew 快取、整理 Zsh 補全快取與歷史備份（支援自訂目錄），以及清理 `node-gyp` 快取、失效 npm 連結或未使用的 nvm 版本。

Cellar 原生支援 **8 種介面語言**（英文、簡體中文、繁體中文、日語、韓語、德語、法語、西班牙語），預設跟隨系統語言，並支援透過 **Sparkle** 進行應用程式內更新。

## 安裝

需要執行 **macOS 26 (Tahoe) 或更新版本** 的 **Apple Silicon (`arm64`)** Mac。Homebrew、Node.js、npm 與 nvm 由 Cellar 管理，不隨應用程式捆綁。

### Homebrew（Beta）

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG 安裝檔

從 [GitHub Releases](https://github.com/SlippinDylan/Cellar/releases) 下載 `Cellar-<version>.dmg`，開啟映像檔後將 `Cellar.app` 拖入 **應用程式（Applications）**。

> [!IMPORTANT]
> 發佈版本採用 Apple Development 憑證簽署，尚未經過 Apple 公證（Notarized）。若首次開啟遭到 macOS Gatekeeper 阻擋，請在移至應用程式資料夾後執行以下指令解除隔離屬性：
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## 安全與隱私

- **本機優先，零遙測** — 無帳號、無統計追蹤、無自有後端伺服器。查詢與安裝僅連線至官方來源或你自訂的位址；僅當本機找不到 `.app` 圖示時，官方 Homebrew Cask 圖示才會透過 `cdn.jsdelivr.net` 從 [CaskFlow](https://github.com/alielsokary/CaskFlow) 取得。
- **先預覽，後變更** — 批次操作、解除安裝、快取清理、Zsh 整理與設定修改皆會在執行前呈現確切範圍。Cellar 絕不執行 Homebrew `autoremove`、不管理單一專案的 `.nvmrc` 或本機 `node_modules`，也不會蒐集密碼（管理員授權與完全磁碟取用權限均由 macOS 原生處理）。

| 本機資料 | 存放路徑 |
|---|---|
| 隨應用程式附帶的 Manager 執行副本 | `~/Library/Application Support/Cellar/Managers/<version>/` |
| 日誌（不含原始指令與輸出內容） | `~/Library/Logs/Cellar/` |
| 快取的軟體圖示 | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## 從原始碼建置

<details>
<summary>展開查看原始碼建置步驟</summary>

需要 **macOS 26+** 與 **Xcode 26+**。Debug 組態使用本機臨時簽署（`Sign to Run Locally`），無需登入 Apple 開發者帳號。

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

在 Xcode 中選擇 **Cellar** scheme、**My Mac** 與 **Debug** 組態，按下 **⌘R** 執行。

或使用命令列建置：

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

建置產物位於 `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`。測試、架構與發佈打包詳見[開發指南](development.md)與[文件索引](README.md)（簡體中文）。

</details>
