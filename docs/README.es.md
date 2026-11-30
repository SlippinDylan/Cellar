<div align="center">
  <img src="images/readme/app-icon.png" width="160" height="160" alt="Cellar">
  <h1>Cellar</h1>
  <p>Una app nativa de macOS para tus herramientas Homebrew, Node.js y Zsh.</p>
  <p>
    <a href="../README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a> ·
    <a href="README.zh-TW.md">繁體中文</a> ·
    <a href="README.ja.md">日本語</a> ·
    <a href="README.ko.md">한국어</a> ·
    <a href="README.de.md">Deutsch</a> ·
    <a href="README.fr.md">Français</a> ·
    <strong>Español</strong>
  </p>
</div>

Cellar reúne tus Formulae y Casks de Homebrew, paquetes globales de npm, versiones de Node.js gestionadas por nvm y la configuración de Oh My Zsh en una sola app de macOS. Consulta lo que tienes instalado, actualiza o limpia con seguridad y configura tu entorno sin memorizar opciones ni alternar entre terminales.

**[Descargar para macOS](https://github.com/SlippinDylan/Cellar/releases)** · [Guía de desarrollo](development.md)

> [!NOTE]
> Cellar se encuentra actualmente en beta pública (`v0.1.0-beta`) para **macOS 26 (Tahoe) o posterior** en **Apple Silicon**. Las compilaciones beta incluyen actualizaciones con Sparkle y distribución mediante el cask beta.

## Qué puedes hacer

- **Inicio y configuración guiada** — Revisa el estado de Homebrew, Node.js, npm, nvm y Zsh de un vistazo. En un Mac recién configurado, Cellar inicia la instalación del sistema de Command Line Tools, instala el paquete oficial verificado `Homebrew.pkg` (configurando automáticamente el PATH en `~/.zprofile`) e instala Node.js directamente.
- **Biblioteca** — Explora, busca y filtra Formulae, Casks y paquetes globales de npm en una sola vista. Actualiza paquetes individuales o lotes filtrados y revisa el alcance exacto — incluidos los datos relacionados verificados para Casks — antes de desinstalar.
- **Descubrir** — Busca en Homebrew y npm entre categorías, instala directamente desde las tarjetas o pon en cola varios paquetes del mismo tipo con **Instalación por lotes** en la barra de herramientas.
- **Entorno** — Gestiona temas (con vista previa de solo lectura) y plugins de Oh My Zsh, Homebrew Taps, registros de npm predeterminados y por scope, y versiones globales de Node.js con nvm.
- **Mantenimiento** — Ejecuta diagnósticos de Homebrew, verifica y vacía `_cacache` de npm en un único flujo, previsualiza y limpia la caché de Homebrew con estimación de espacio, ordena archivos Zsh (compdumps y copias de seguridad con carpetas personalizables) y elimina caché de `node-gyp`, enlaces npm rotos o versiones de nvm sin uso.

Cellar incluye **8 idiomas** (inglés, chino simplificado, chino tradicional, japonés, coreano, alemán, francés y español), sigue por defecto el idioma de macOS y se actualiza desde la propia app mediante **Sparkle**.

## Instalación

Requiere **macOS 26 (Tahoe) o posterior** en **Apple Silicon (`arm64`)**. Homebrew, Node.js, npm y nvm no vienen integrados dentro de la app; Cellar gestiona las herramientas instaladas en tu Mac.

### Homebrew (Beta)

```bash
brew tap slippindylan/tap
brew install --cask slippindylan/tap/cellar@beta
```

### DMG

Descarga `Cellar-<version>.dmg` desde [GitHub Releases](https://github.com/SlippinDylan/Cellar/releases), abre la imagen de disco y arrastra `Cellar.app` a **Aplicaciones (Applications)**.

> [!IMPORTANT]
> Las versiones publicadas están firmadas con un certificado Apple Development y no cuentan con notarización de Apple. Si Gatekeeper bloquea la primera apertura, elimina el atributo de cuarentena tras mover la app a Aplicaciones:
>
> ```bash
> sudo xattr -rd com.apple.quarantine /Applications/Cellar.app
> ```

## Seguridad y privacidad

- **Local primero, cero telemetría** — Sin cuentas, sin analíticas ni servidor propio. Las consultas e instalaciones solo contactan registros oficiales o fuentes que tú configures; cuando falta el icono local de `.app`, los iconos oficiales de Cask se obtienen desde [CaskFlow](https://github.com/alielsokary/CaskFlow) a través de `cdn.jsdelivr.net`.
- **Vista previa antes de cambiar** — Las acciones por lotes, desinstalaciones, limpiezas de caché, ordenación de Zsh y cambios de configuración muestran siempre su alcance exacto antes de ejecutarse. Cellar nunca ejecuta Homebrew `autoremove`, no modifica `.nvmrc` ni `node_modules` locales de proyectos y nunca recopila contraseñas (macOS gestiona de forma nativa la autorización de administrador y el acceso total al disco).

| Datos locales | Ubicación |
|---|---|
| Copias de ejecución Manager incluidas | `~/Library/Application Support/Cellar/Managers/<version>/` |
| Registros (sin comandos ni salidas sin procesar) | `~/Library/Logs/Cellar/` |
| Iconos de software en caché | `~/Library/Caches/com.dylanwang.Cellar/CatalogIcons/` |

## Compilar desde el código fuente

<details>
<summary>Mostrar instrucciones de compilación</summary>

Requiere **macOS 26+** y **Xcode 26+**. Las compilaciones Debug usan firma local ad-hoc (`Sign to Run Locally`), por lo que no se necesita una cuenta de desarrollador de Apple.

```bash
git clone https://github.com/SlippinDylan/Cellar.git
cd Cellar
open Cellar.xcodeproj
```

En Xcode, selecciona el esquema **Cellar**, **My Mac** y **Debug**, y pulsa **⌘R**.

O desde la línea de comandos:

```bash
xcodebuild build \
  -project Cellar.xcodeproj \
  -scheme Cellar \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData-Debug
```

La app compilada se genera en `build/DerivedData-Debug/Build/Products/Debug/Cellar.app`. Consulta las pruebas, la arquitectura y el empaquetado de versiones en la [Guía de desarrollo](development.md) y en el [Índice de documentación](README.md) (en chino).

</details>
