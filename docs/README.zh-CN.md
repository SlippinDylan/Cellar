<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>在一个原生 macOS 应用里，轻松管理 Homebrew、Node.js 与 Zsh 工具链。</p>
  <p>
    <a href="../README.md">English</a> ·
    <strong>简体中文</strong> ·
    <a href="README.zh-TW.md">繁體中文</a> ·
    <a href="README.ja.md">日本語</a> ·
    <a href="README.ko.md">한국어</a> ·
    <a href="README.de.md">Deutsch</a> ·
    <a href="README.fr.md">Français</a> ·
    <a href="README.es.md">Español</a>
  </p>
</div>

Cellar 将 Homebrew Formula 与 Cask、npm 全局包、nvm 管理的 Node.js 版本以及 Oh My Zsh 配置整合到一个原生 Mac 应用中。不用记命令行参数，也不用在不同终端之间来回切换，即可查看已装工具、安全更新并清理冗余缓存。

**[下载 macOS 版本](https://github.com/SlippinDylan/Cellar/releases)** · [开发指南](development.md)

> [!NOTE]
> Cellar 目前处于公开测试阶段（`v0.1.0-beta`），仅支持运行 **macOS 26 (Tahoe) 及以上版本** 的 **Apple Silicon Mac**。测试版支持 Sparkle 应用内更新，并可通过 beta Cask 安装。

## 你可以做什么

- **首页与环境引导** — 一目了然查看 Homebrew、Node.js、npm、nvm 和终端状态。在新机或缺失环境下，可一键发起 Command Line Tools 系统安装、经校验的官方 `Homebrew.pkg` 安装（自动配置 `~/.zprofile` PATH）及 Node.js 安装。
- **软件库** — 在同一视图中浏览、搜索并筛选已安装的 Formula、Cask 与 npm 全局包；支持单项或按筛选批量更新，并在卸载前清晰预览待移除范围（包括 Cask 经核验的关联数据）。
- **发现** — 跨分类搜索 Homebrew 与 npm 软件包，从卡片直接安装，或通过工具栏的 **批量安装** 一次排队安装多个同类型工具。
- **环境配置** — 管理 Oh My Zsh 主题（支持只读预览）与插件、Homebrew Tap、npm 默认及 Scope 软件源，以及由 nvm 管理的全局 Node.js 版本。
- **检查与维护** — 运行 Homebrew 诊断，在「先校验后清理」的统一流程中清理 npm `_cacache`，按体积估算预览并清理 Homebrew 缓存，整理 Zsh 自动补全缓存与历史备份（支持自定义目录），以及清理 `node-gyp` 缓存、失效 npm 链接或未使用的 nvm 版本。

Cellar 原生支持 **8 种界面语言**（英文、简体中文、繁体中文、日语、韩语、德语、法语、西班牙语），默认跟随系统语言，并内置 **Sparkle** 应用内更新。

## 安装

需要运行 **macOS 26 (Tahoe) 及以上版本** 的 **Apple Silicon (`arm64`)** Mac。Homebrew、Node.js、npm 和 nvm 由 Cellar 负责管理，不随应用捆绑。

### Homebrew（Beta）

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG 安装包

从 [GitHub Releases](https://github.com/SlippinDylan/Cellar/releases) 下载 `Cellar-<version>.dmg`，打开镜像后将 `Cellar.app` 拖入 **应用程序（Applications）**。

> [!IMPORTANT]
> 发布包使用 Apple Development 证书签名，尚未经过 Apple 公证（Notarized）。首次打开若被 macOS Gatekeeper 拦截，可在移入应用程序目录后执行以下命令移除隔离属性：
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## 安全与隐私

- **本地优先，零遥测** — 无账号体系、无统计埋点、无自有后端。工具查询与安装仅连接官方源或你自行配置的地址；仅当本地找不到 `.app` 图标时，官方 Homebrew Cask 图标才通过 `cdn.jsdelivr.net` 从 [CaskFlow](https://github.com/alielsokary/CaskFlow) 获取。
- **先预览，再改动** — 批量操作、卸载、缓存清理、Zsh 整理与配置修改均会在执行前展示精确处理范围。Cellar 从不执行 Homebrew `autoremove`，不干涉单项目的 `.nvmrc` 或本地 `node_modules`，也不收集任何密码（管理员授权与完全磁盘访问均由 macOS 原生界面接管）。

| 本地数据 | 存放位置 |
|---|---|
| 随应用分发的 Manager 运行副本 | `~/Library/Application Support/Cellar/Managers/<version>/` |
| 日志（不含原始命令与标准输出） | `~/Library/Logs/Cellar/` |
| 缓存的软件图标 | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## 从源码构建

<details>
<summary>展开查看源码构建步骤</summary>

需要 **macOS 26+** 与 **Xcode 26+**。Debug 配置使用本地临时签名（`Sign to Run Locally`），无需登录 Apple 开发者账号。

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

在 Xcode 中选择 **Cellar** scheme、**My Mac** 和 **Debug** 配置，按 **⌘R** 运行。

或使用命令行构建：

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

构建产物位于 `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`。测试、架构设计与发布打包说明请参阅[开发指南](development.md)与[文档索引](README.md)。

</details>
