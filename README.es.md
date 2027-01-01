<h1 align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg"><img src="docs/images/logo.svg" alt="Scion" height="96"></picture></h1>

[![CI](https://github.com/inigo99/scion/actions/workflows/ci.yml/badge.svg)](https://github.com/inigo99/scion/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/inigo99/scion)](https://github.com/inigo99/scion/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Windows%20x64%20%7C%20Linux%20x86__64%20%7C%20Linux%20aarch64-0078D6)
![macOS binaries](https://img.shields.io/badge/runs-x86__64%20%7C%20arm64%20Mach--O-555)

**Ejecuta apps de macOS en Windows y Linux.** Scion carga programas de macOS (Mach-O, de Intel y de Apple Silicon)
directamente en un proceso de Windows o de Linux: sin Mac, sin máquina virtual y sin instalar macOS. Hoy funcionan herramientas de línea de
comandos, apps de AppKit y SwiftUI y gráficos Metal, para un conjunto de programas que no deja de crecer.

[Web](https://inigo99.github.io/scion/) · [Read in English](README.md) · [বাংলায় পড়ুন](README.bn.md) · [简体中文](README.zh-CN.md)

<p align="center"><a href="../../releases/latest"><img src="https://img.shields.io/badge/Windows-setup.exe-1f9d6b?style=for-the-badge" alt="Windows: setup.exe"></a> <a href="../../releases/latest"><img src="https://img.shields.io/badge/Linux-AppImage-333333?style=for-the-badge" alt="Linux: AppImage"></a><br><sub>En la página de la versión: <code>scion-&lt;versión&gt;-windows-x64-setup.exe</code> para Windows, <code>.AppImage</code> para Linux. Los demás archivos son para gestores de paquetes y scripts.</sub></p>

<p align="center"><img src="docs/images/demo-windows.gif" alt="Scion en Windows: «Consigue apps» trae Hex Fiend y Maccy, y las dos se abren" width="816"><br><sub>En Windows: Scion trae Hex Fiend y Maccy de sus autores, y se abren. Programas de Mac tal cual, sin Mac y sin máquina virtual.</sub></p>

<p align="center"><img src="docs/images/demo.gif" alt="PureMac, Hex Fiend y un cubo Metal girando en Linux con Scion" width="900"><br><sub>PureMac (SwiftUI), Hex Fiend (AppKit) y una ventana Metal: binarios de macOS sin modificar en el host nativo de Linux. Grabado por <a href=".github/workflows/demo.yml">un workflow</a>.</sub></p>

> **Estado: experimental.** Scion ejecuta apps reales de terceros (Maccy, Hex Fiend, Itsycal, CalendarX, FancyTool; probadas solo en Linux por ahora, MacPass, Boop,
> Keka, Sequel Ace, iTerm2, TextMate y CotEditor) y unos cuarenta programas de línea de comandos, y pasa su propia batería de pruebas, pero a la mayoría de las apps de macOS todavía les falta algo. Crece
> app a app, como hizo Wine. Las contribuciones son muy bienvenidas: mira [CONTRIBUTING.md](CONTRIBUTING.md). Mira
> [qué apps funcionan](docs/compatibility.md#known-to-work), y si pruebas una, [cuéntanos cómo va](../../issues/new?template=app_compatibility.yml).

## Qué hace

| | |
|---|---|
| **Las dos arquitecturas de Mac** | Los programas x86_64 se ejecutan de forma nativa. Los arm64 (Apple Silicon), junto con las versiones arm64 de las bibliotecas de Scion, se traducen a x86_64 mientras se ejecutan con [dynarmic](https://github.com/azahar-emu/dynarmic); todo lo que está detrás de la tabla de llamadas al anfitrión (ventanas, GPU, ficheros, audio) sigue siendo nativo. Los binarios universales usan x86_64 salvo que pidas arm64. |
| **Su propio runtime de macOS** | dyld, libSystem (POSIX, Mach, GCD, señales), el runtime de Objective-C, Foundation, CoreFoundation, libc++, AppKit, CoreGraphics, GameController, AudioToolbox y más, escritos desde cero. |
| **Metal sobre Vulkan** | Los shaders compilados por Apple (`.metallib`, bitcode AIR) se traducen a SPIR-V; el código Metal Shading Language se compila en tiempo de ejecución con Clang. Cómputo, render, ventanas (`CAMetalLayer`, `MTKView`), parte de Metal 4 y MetalFX. |
| **Swift** | El runtime y la biblioteca estándar de Swift, los overlays de Darwin, Dispatch y Foundation, Swift Concurrency, y Combine y SwiftUI propios de Scion. |
| **Lo que usan las apps** | Páginas web (`WKWebView`, que pinta el Edge o el Chromium que tengas, o WebKitGTK en Linux), JavaScriptCore, texto RTF y HTML, ortografía con los idiomas de tu sistema, filtros de Core Image, imágenes PDF y SVG, ICU, SQLite y los servicios que una app lleva dentro (XPC). |
| **Se siente como Windows** | Ventanas Win32 reales, menús, diálogos de archivo, iconos en el área de notificación, teclado, ratón, mandos XInput con vibración y audio WASAPI. Un instalador de un solo archivo, una ventana con tus apps de Mac (para añadir una, suéltala), accesos en el menú Inicio con el icono y los tipos de archivo de cada app, y errores en palabras claras. |
| **Parte de tu escritorio** | Una app se abre una sola vez, con sus propios enlaces (`myapp://`), atajos globales y «abrir al iniciar sesión». Sigue el modo claro u oscuro y la distribución de tu teclado, acepta archivos que sueltes sobre ella y cuenta a los lectores de pantalla qué hay en sus ventanas (UI Automation, AT-SPI). |
| **Nativo en Linux** | Sin Wine: ventanas SDL2, una ventana con tus apps (añadir, ejecutar, quitar), barra de menús, iconos en la bandeja del escritorio con menús D-Bus, HiDPI con una escala por pantalla, notificaciones y entradas de menú con `scion install`. x86_64 y aarch64 (Raspberry Pi, portátiles ARM), en tarball o AppImage. Mira [En Linux](#en-linux). |

## Empezar

**En Windows**, tres clics y sin terminal:

1. Descarga `scion-<versión>-windows-x64-setup.exe` desde la página de [Releases](../../releases) y ejecútalo. Se instala para
   tu usuario (sin administrador), añade una entrada al menú Inicio y, si las dejas marcadas, Scion en el PATH, la entrada
   **Open with Scion** al hacer clic derecho en una carpeta `.app` y los `.dmg` que se abren con Scion al hacer doble clic. El instalador aún no está firmado, así que
   Windows puede avisar de que no conoce al editor: comprueba el archivo ([más abajo](#comprueba-tu-descarga)) y elige **Más información** > **Ejecutar de todas formas**.
2. Abre **Scion** desde el menú Inicio (o haz doble clic en `scion.exe`). Una ventana muestra tus apps de macOS con sus iconos.
3. ¿No tienes ninguna app de Mac a mano? **Conseguir apps** trae algunas que funcionan, con un clic, de sus autores. O suelta la tuya sobre la ventana, tal como la descargaste: un `.dmg`, un `.zip`, un `.pkg` o una carpeta `App.app`. Scion
   la añade y te ofrece abrirla. (**Añadir una app** hace lo mismo desde un diálogo; un doble clic en un `.dmg` en el Explorador la añade y la abre). Haz doble clic en ella en la lista para
   ejecutarla; el clic derecho tiene lo demás: su versión Intel o Apple Silicon, arreglos que probar, su registro, sus ajustes. **Ejecutar un archivo una vez** ejecuta un programa sin
   añadirlo, y **Quitar** deshace una instalación.

<p align="center"><img src="docs/images/screenshot.png" alt="Hex Fiend, un cubo 3D con Metal e Itsycal ejecutándose en Windows 11 con Scion" width="760"><br><sub>Hex Fiend (AppKit), una ventana Metal (<code>CAMetalLayer</code>) y el calendario de la barra de menús de Itsycal en Windows 11.</sub></p>

Cuando falta algo, Scion lo dice con palabras claras en vez de fallar en silencio: una imagen de disco está dañada, una carpeta no
es una App.app, falta una biblioteca o el driver de Vulkan. Si una app se cierra por un fallo, ofrece reabrirla o informar; y si se queda colgada en Windows y la abres otra vez, ofrece cerrarla y empezar de nuevo. La ventana de la biblioteca lo comprueba al abrirse, y
`scion doctor` lo hace desde una terminal. **Actualizaciones** (`scion update`) actualiza el Scion instalado en Windows y la AppImage en Linux, cuando lo
descargado coincide con el SHA-256 que tiene GitHub; en una copia de un gestor de paquetes o del zip abre la página de la versión.
También busca versiones nuevas de tus apps de Mac donde las publican sus autores, y tú eliges cuáles instalar; la versión que tenías se guarda, y con el clic derecho
sobre la app se vuelve a ella. **Informar de un problema** (`scion report`) escribe y copia un único archivo de texto con la versión, lo que
encuentra doctor, tus apps instaladas y las últimas líneas del registro, listo para pegar en un issue. Con una app elegida ofrece además **Esta app no funciona**: la ejecuta 20 segundos, anota lo que
pide y Scion no tiene, y abre el formulario de compatibilidad. Las ventanas y los errores de Scion están en inglés, o en español cuando tu sistema lo está
(`SCION_LANG=es` o `en` fuerza uno).

**El aspecto de cristal** de macOS 26, para cualquier app: se activa en **Ajustes**, o en el menú de una sola app. Los botones, las barras y los paneles laterales son de cristal y, en Windows 11 (22H2 o
posterior), el escritorio se ve a través de las ventanas.

<p align="center"><img src="docs/images/glass.png" alt="La ventana de Scion y NetNewsWire con el aspecto de cristal, en Linux" width="760"><br><sub>La ventana de Scion y NetNewsWire con el aspecto de cristal, en Linux</sub></p>

**Atajos globales.** En ellos Command es la tecla Windows (Super): el de Maccy es Win+Mayús+C. En Windows, si otro programa tiene el atajo, Scion usa Ctrl+Alt en
lugar de la tecla Windows (Ctrl+Alt+Mayús+C) y te lo dice.

### Comprueba tu descarga

Descarga solo de [Releases](../../releases), nunca de otras webs ni de versiones reempaquetadas: cada versión incluye un
archivo `SHA256SUMS` para comprobar la tuya (`Get-FileHash archivo.zip` en Windows, `sha256sum -c SHA256SUMS --ignore-missing`
en Linux). Las apps con Metal necesitan un driver de GPU con Vulkan 1.3 (los actuales de NVIDIA, AMD e Intel lo tienen).

**Desde una terminal** (el zip también vale: descomprímelo donde quieras):

```powershell
scion.exe ruta\a\herramienta --help          # un programa de línea de comandos
scion.exe "ruta\a\Una App.app"               # una app (también: suéltala sobre scion.exe)
scion.exe "ruta\a\Una App.dmg"               # un .dmg, un zip o un .pkg instalador que contenga una App.app
scion.exe install "ruta\a\Una App.app"       # acceso en el menú Inicio, icono, "Abrir con" y entrada para desinstalar
scion.exe uninstall "ruta\a\Una App.app"
scion.exe library --list                      # las apps instaladas (también en Linux)
scion.exe doctor                              # lo que Scion necesita y qué arreglar
scion.exe get                                 # apps que funcionan, de sus autores ("get maccy")
scion.exe update                              # la última versión de Scion
scion.exe update apps                         # versiones nuevas de tus apps ("all" las instala)
```

Con [Scoop](https://scoop.sh/), `scoop install https://raw.githubusercontent.com/inigo99/scion/main/packaging/scoop/scion.json`
pone `scion` y `scionw` en tu PATH ([packaging/](packaging/README.md) explica los demás gestores de paquetes).

`scionw.exe` hace lo mismo sin ventana de consola (lo usan los accesos del menú Inicio; los errores salen en un cuadro de
mensaje y la salida va a `%LOCALAPPDATA%\scion\logs`). Con `SCION_ARCH=arm64` se ejecuta la parte Apple Silicon de un binario
universal. El resto de opciones están en [docs/environment.md](docs/environment.md).

Scion ejecuta programas que ya tienes. No contiene nada de macOS (solo código que Apple publica como software libre, con
sus licencias abiertas), y no necesitas un Mac ni el SDK de Apple.

## En Linux

<p align="center"><img src="docs/images/library-linux.png" width="640" alt="La ventana de Scion en Linux, con los iconos de las apps instaladas: eul, Hex Fiend, KeepingYouAwake, Maccy, PureMac, Reminders MenuBar y Whisky"></p>

Scion tiene un host nativo de Linux: sin Wine y con los mismos programas y apps de macOS. Descarga
`scion-<versión>-linux-x86_64.tar.xz` desde [Releases](../../releases), descomprímelo donde quieras y ejecuta `scion`
desde ahí. Necesita una distribución reciente (se compila en Ubuntu 24.04) con SDL2, FreeType, fontconfig, libpng,
libjpeg, libcurl, Vulkan y LLVM 20, y un driver de Vulkan para las apps que usan Metal:

```sh
sudo apt install libsdl2-2.0-0 libfreetype6 libfontconfig1 libpng16-16 libjpeg-turbo8 libcurl4 libvulkan1 libllvm20 \
                 mesa-vulkan-drivers zenity libnotify-bin xdg-utils libwebkit2gtk-4.1-0 hunspell-es   # Debian/Ubuntu
tar xf scion-<versión>-linux-x86_64.tar.xz && cd scion-<versión>-linux-x86_64
./scion ruta/a/herramienta --help           # un programa de línea de comandos
./scion "ruta/a/Una App.app"                # una app
SCION_ARCH=arm64 ./scion "ruta/a/Una App.app"   # la mitad Apple Silicon de un binario universal
./scion install "ruta/a/Una App.app"        # entrada en el menú de aplicaciones, icono y tipos de archivo (freedesktop.org)
./scion doctor                              # lo que Scion necesita en esta máquina y qué arreglar
./scion report                              # un archivo de texto con los datos para un informe de error, copiado por ti
./scion uninstall "ruta/a/Una App.app"
./scion bundle ruta/a/ejecutable --icon icono.png   # una App.app con un programa compilado con el SDK de Swift
```

Los diálogos de abrir y guardar son los del escritorio (xdg-desktop-portal), o los de zenity si no tiene portal; las
notificaciones van al escritorio (con notify-send de libnotify-bin si no tiene servicio de notificaciones) y xdg-utils
abre los enlaces y documentos que las apps pasan al escritorio. `scion library` (o Scion desde el menú de aplicaciones, o un doble clic en el AppImage) abre una ventana con tus apps de macOS instaladas: doble clic para ejecutar una, **Añadir una app** para instalar otra (una App.app, o un `.dmg`, `.zip` o `.pkg` que la contenga), o suéltala
sobre ella. Esos archivos también se abren desde la línea de comandos. Funcionan
programas de línea de comandos, apps de AppKit y SwiftUI y Metal, de Intel y de Apple Silicon, y toda la batería de
pruebas pasa en el host de Linux; apps reales como Whisky y PureMac abren sus ventanas, con su barra de menús, sus
iconos en la bandeja del escritorio y HiDPI.

O usa `scion-<versión>-x86_64.AppImage` (desde la 0.3.0): un solo archivo que lleva SDL2, FreeType, LLVM y lo demás,
así que del sistema solo hacen falta glibc y el driver de Vulkan. Dale permiso de ejecución con `chmod +x` y úsalo como
`scion` (`./scion-<versión>-x86_64.AppImage "Una App.app"`); `install` crea entradas de menú que arrancan la AppImage.

O el Flatpak (desde la 0.4.1): `flatpak install --user scion-<versión>-x86_64.flatpak` (descarga
su runtime de Flathub) y luego `flatpak run io.github.inigo99.Scion "Una App.app"`, o Scion desde el menú de
aplicaciones, que pide la app. Ve tu carpeta personal; [packaging/README.md](packaging/README.md) explica qué más.

En máquinas Linux ARM (aarch64), como una Raspberry Pi o un portátil ARM, Scion ejecuta los programas arm64 (Apple
Silicon) y la mitad arm64 de los universales, Metal incluido: descarga `scion-<versión>-linux-aarch64.tar.xz` o
`scion-<versión>-aarch64.AppImage` desde [Releases](../../releases) (desde la 0.3.0), o compila el host como explica
[docs/building.md](docs/building.md).

## Programas de Mac en tu CI, sin un Mac

¿Publicas un programa en Go, Rust o Swift para Mac y lo compilas en Linux? Scion lo ejecuta en ese mismo trabajo de Linux o Windows, para que sepas que arranca antes que tus
usuarios. Un runner de macOS cuesta [unas diez veces](https://docs.github.com/en/billing/reference/actions-runner-pricing) lo que uno de Linux.

```yaml
- run: GOOS=darwin GOARCH=arm64 go build -o mitool .
- uses: inigo99/scion@v0.7.0
- run: scion ./mitool --version
```

[Para desarrolladores](docs/for-developers.md#in-your-ci-without-a-mac-runner) lo cuenta para Rust y para apps con ventanas. `gh`, `ripgrep`, `jq`, `fzf`, `deno`, `pandoc` y unos treinta más
[funcionan](docs/compatibility.md#command-line-programs).

## Cómo funciona

```
   programa de macOS (Mach-O, x86_64 o arm64)
          │  lo carga y lo enlaza el dyld de Scion
          ▼
 ┌─────────────── lado invitado: bibliotecas Mach-O compiladas desde este repo ───────────────┐
 │  libSystem · libobjc · Foundation · AppKit · Metal · GameController · AudioToolbox         │
 │  libc++ · runtime de Swift · Combine · SwiftUI                                             │
 └─────────────────────────────────────────────┬──────────────────────────────────────────────┘
                                               │  llamadas al anfitrión: hilos, memoria, ficheros, ventanas, GPU…
 ┌─────────────────────────────────────────────┴──────────────────────────────────────────────┐
 │  scion.exe: cargador, JIT arm64 → x86_64, ventanas Win32, entrada, audio                   │
 │  scion-metal.dll: Metal sobre Vulkan, AIR → SPIR-V · scion-msl.dll: compilador de MSL      │
 └────────────────────────────────────────────────────────────────────────────────────────────┘
```

Las bibliotecas del lado invitado son dylibs Mach-O de verdad que implementan las API y el ABI de Apple, así que el
binario de una app se enlaza con ellas igual que en macOS. Todo lo que necesita al sistema pasa por una única tabla
estrecha de llamadas a `scion.exe`. [docs/architecture.md](docs/architecture.md) explica las piezas.

## Scion, WSM, Darling y XNULinux

Todos ejecutan software de macOS en otro sistema, de maneras distintas:

| | Scion | [WSM](https://github.com/mxhm11cr/WSM) | [Darling](https://www.darlinghq.org/) | [XNULinux](https://github.com/AFK-surf/xnulinux) |
|---|---|---|---|---|
| Cómo | sus propias bibliotecas de macOS (AppKit, SwiftUI, Metal…) en un proceso normal | una máquina virtual con macOS, cuyas ventanas se ven en tu escritorio | el userland de código abierto de macOS, con un servidor en el papel del kernel | XNU, el kernel de macOS, como módulo del kernel de Linux |
| Sistemas | Windows x64, Linux x86_64 y ARM | Windows (en ARM, con una emulación más lenta) | Linux x86_64 y ARM | Linux arm64 |
| Necesita de Apple | nada | macOS, que descarga su instalación | nada | tu propia instalación de macOS y un Mac para prepararla |
| Antes de la primera app | un instalador de 36 MB | unos 20 GB y de 40 a 60 minutos, según su README | un paquete | preparar la instalación |
| Apps que funcionan | [una lista corta](https://inigo99.github.io/scion/apps.html) | muchas más, incluidas las de Apple; no las que son solo para Apple Silicon | más, y crece deprisa: Steam, VLC, juegos, apps antiguas de Mac, los primeros pasos de Xcode | muchas más |

Lo que lleva macOS dentro ejecuta más apps. Scion no lleva nada: ocupa poco, abre una app en menos de un segundo y cada app es una ventana más,
con tus menús, bandeja y diálogos. A cambio, cada app necesita lo que Scion tenga escrito hasta ahora. Si necesitas Xcode o GarageBand en
Windows, usa WSM; si estás en Linux y una app no se abre con Scion, prueba Darling, que [avanza deprisa](https://blog.darlinghq.org/). (A diciembre de 2026.)

## Documentación

La documentación técnica está en inglés:

- [Arquitectura](docs/architecture.md): cómo un programa de macOS acaba ejecutándose en Windows y Linux
- [Compilación](docs/building.md): compilar todo desde el código fuente en Linux
- [Pruebas](docs/testing.md): la batería de pruebas, en el host de Linux, en Windows y con Wine
- [Preguntas frecuentes](docs/faq.md): si es legal, si es seguro, en qué se diferencia de Wine y Darling, qué no se ejecutará nunca
- [Compatibilidad](docs/compatibility.md): qué funciona, qué no y cómo averiguar por qué falla una app
- [Hacer funcionar una app](docs/porting-an-app.md): el ciclo para llevar una app que se detiene hasta que se ejecute
- [Shims y perfiles](docs/shims.md): hacer que una app funcione respondiendo en un archivo de texto lo que pide y Scion no tiene
- [Plugins](docs/plugins.md): añadir las clases y métodos que una app necesita desde una biblioteca tuya, sin recompilar Scion
- [Superficie de API](docs/api-surface.md): cuánto implementa cada biblioteca, contado desde el código fuente
- [Variables de entorno](docs/environment.md): opciones para ejecutar, trazar y perfilar
- [Rendimiento](docs/performance.md): medir Scion, dónde está y qué falta por acelerar
- [Para desarrolladores](docs/for-developers.md): compilar y probar tu app Swift de Mac en Linux y Windows
- [Swift SDK](docs/swift-sdk.md): compilar apps de Mac en Linux con SwiftPM y las bibliotecas de Scion, sin el SDK de Apple
- [Compilar con xtool](docs/xtool.md): compilar una app de Mac en Linux con xtool y ejecutarla con Scion
- [Hoja de ruta](docs/roadmap.md): hacia dónde va el proyecto

## Contribuir

Son bienvenidos los informes de errores con un caso reproducible, las correcciones y las API nuevas. La forma más fácil
de empezar es una app que casi funciona: `python3 scripts/trace-report.py -- bin/scion "Some App.app"` lista lo que le falta, lo más pedido primero; implementa lo primero y añade una prueba ([Hacer funcionar una app](docs/porting-an-app.md)).
Antes, lee [CONTRIBUTING.md](CONTRIBUTING.md): explica la regla de "sala limpia" que mantiene el proyecto seguro desde el
punto de vista legal.

## Licencia

Scion se publica con la [licencia MIT](LICENSE). Se apoya en otros proyectos de código abierto con sus propias licencias
(dynarmic, Indium, LLVM, Swift, las cabeceras de código abierto de Apple y otros); consulta
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Aviso legal

Scion es un proyecto independiente. No está afiliado a Apple Inc., ni cuenta con su respaldo o patrocinio. Apple, macOS,
Metal, Swift, SwiftUI, AppKit, Xcode y Apple Silicon son marcas de Apple Inc., que aquí solo se usan para describir la
compatibilidad. Scion no contiene código ni binarios del software propietario de Apple. Eres responsable de respetar las
licencias de los programas que ejecutes con él.

## Agradecimientos

Scion no existiría sin [dynarmic](https://github.com/azahar-emu/dynarmic), [Indium](https://github.com/darlinghq/indium)
y darling-metal del proyecto [Darling](https://www.darlinghq.org/), [LLVM](https://llvm.org/),
[Swift](https://www.swift.org/), las cabeceras SPIR-V de [Khronos](https://www.khronos.org/),
[MinGW-w64](https://www.mingw-w64.org/) y [Wine](https://www.winehq.org/), y sin todas las personas que han documentado
cómo funciona macOS.
