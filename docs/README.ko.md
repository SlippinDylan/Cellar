<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>Homebrew, Node.js, Zsh 도구를 한곳에서 관리하는 네이티브 macOS 앱.</p>
  <p>
    <a href="../README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a> ·
    <a href="README.zh-TW.md">繁體中文</a> ·
    <a href="README.ja.md">日本語</a> ·
    <strong>한국어</strong> ·
    <a href="README.de.md">Deutsch</a> ·
    <a href="README.fr.md">Français</a> ·
    <a href="README.es.md">Español</a>
  </p>
</div>

Cellar는 Homebrew Formula 및 Cask, 전역 npm 패키지, nvm으로 관리되는 Node.js 버전, 그리고 Oh My Zsh 설정을 하나의 macOS 앱으로 통합합니다. 명령줄 플래그를 외우거나 여러 터미널을 오가지 않고도 설치된 도구를 확인하고 안전하게 업데이트하며 불필요한 캐시를 정리할 수 있습니다.

**[macOS용 다운로드](https://github.com/SlippinDylan/Cellar/releases)** · [개발 가이드](development.md)

> [!NOTE]
> Cellar는 현재 **Apple Silicon** 및 **macOS 26 (Tahoe) 이상**을 지원하는 공개 베타(`v0.1.0-beta`) 단계입니다. 베타 빌드에는 Sparkle 인앱 업데이트와 beta Cask 배포가 포함되어 있습니다.

## 주요 기능

- **홈 및 초기 설정 안내** — Homebrew, Node.js, npm, nvm, 터미널 상태를 한눈에 확인합니다. 새 Mac에서는 Command Line Tools 시스템 설치 요청, 서명과 SHA-256이 검증된 공식 `Homebrew.pkg` 설치(`~/.zprofile` PATH 자동 설정 포함), Node.js 원클릭 설치를 진행할 수 있습니다.
- **라이브러리** — 설치된 Formula, Cask, 전역 npm 패키지를 한 화면에서 탐색·검색·필터링합니다. 개별 또는 필터링된 일괄 업데이트를 지원하며, 제거 전에는 검증된 Cask 관련 데이터를 포함한 삭제 대상을 미리 확인할 수 있습니다.
- **탐색** — 여러 분류에 걸쳐 Homebrew와 npm을 검색하고 카드에서 바로 설치하거나, 도구 막대의 **일괄 설치**로 같은 유형의 패키지를 한 번에 대기열에 추가할 수 있습니다.
- **환경 설정** — Oh My Zsh 테마(읽기 전용 미리보기 지원)와 플러그인, Homebrew Tap, npm 기본 및 스코프별 레지스트리, nvm 기반 전역 Node.js 버전을 관리합니다.
- **점검 및 유지 관리** — Homebrew 진단 실행, 검증과 정리를 묶은 npm `_cacache` 비우기, 디스크 사용량 예측과 함께하는 Homebrew 캐시 정리, Zsh 자동완성 캐시 및 백업 정리(사용자 지정 경로 지원), `node-gyp` 캐시·깨진 npm 링크·미사용 nvm 버전 정리를 제공합니다.

Cellar는 시스템 설정을 기본으로 따르는 **8개 언어**(영어, 중국어 간체, 중국어 번체, 일본어, 한국어, 독일어, 프랑스어, 스페인어)와 **Sparkle** 기반 인앱 업데이트를 지원합니다.

## 설치

**macOS 26 (Tahoe) 이상** 및 **Apple Silicon (`arm64`)** Mac이 필요합니다. Homebrew, Node.js, npm, nvm은 앱에 내장되지 않으며 사용자의 Mac 환경을 직접 관리합니다.

### Homebrew (Beta)

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG

[GitHub Releases](https://github.com/SlippinDylan/Cellar/releases)에서 `Cellar-<version>.dmg`를 다운로드하여 디스크 이미지를 연 뒤 `Cellar.app`을 **응용 프로그램(Applications)** 폴더로 드래그하세요.

> [!IMPORTANT]
> 릴리스 빌드는 Apple Development 인증서로 서명되었으나 Apple 공증(Notarization)은 받지 않았습니다. 처음 실행 시 macOS Gatekeeper가 차단하는 경우, 응용 프로그램 폴더로 옮긴 후 다음 명령으로 격리 속성을 제거하세요:
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## 안전 및 개인정보 보호

- **로컬 우선, 텔레메트리 없음** — 계정, 분석 수집, 자체 백엔드 서버가 없습니다. 조회 및 설치는 공식 레지스트리 또는 사용자가 지정한 소스와만 통신하며, 로컬 `.app` 아이콘이 없을 때만 공식 Homebrew Cask 아이콘을 `cdn.jsdelivr.net`을 통해 [CaskFlow](https://github.com/alielsokary/CaskFlow)에서 가져옵니다.
- **변경 전 미리보기** — 일괄 작업, 제거, 캐시 정리, Zsh 정리, 설정 변경은 실행 전 항상 정확한 대상 범위를 보여줍니다. Cellar는 Homebrew `autoremove`를 실행하거나 프로젝트별 `.nvmrc` 및 로컬 `node_modules`를 건드리지 않으며, 비밀번호도 수집하지 않습니다(관리자 인증과 전체 디스크 접근 권한은 macOS가 직접 처리합니다).

| 로컬 데이터 | 저장 위치 |
|---|---|
| 번들된 Manager 런타임 복사본 | `~/Library/Application Support/Cellar/Managers/<version>/` |
| 로그(원본 명령 및 출력 제외) | `~/Library/Logs/Cellar/` |
| 캐시된 소프트웨어 아이콘 | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## 소스에서 빌드하기

<details>
<summary>소스 빌드 안내 보기</summary>

**macOS 26 이상**과 **Xcode 26 이상**이 필요합니다. Debug 빌드는 로컬 임시 서명(`Sign to Run Locally`)을 사용하므로 Apple 개발자 계정이 필요하지 않습니다.

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

Xcode에서 **Cellar** 스킴, **My Mac**, **Debug** 구성을 선택한 뒤 **⌘R**을 누르세요.

또는 명령줄에서 빌드할 수 있습니다:

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

빌드된 앱은 `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`에 생성됩니다. 테스트, 아키텍처 및 릴리스 패키징은 [개발 가이드](development.md)와 [문서 색인](README.md)(중국어)을 참고하세요.

</details>
