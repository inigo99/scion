<h1 align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg"><img src="docs/images/logo.svg" alt="Scion" height="96"></picture></h1>

[![CI](https://github.com/inigo99/scion/actions/workflows/ci.yml/badge.svg)](https://github.com/inigo99/scion/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/inigo99/scion)](https://github.com/inigo99/scion/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Windows%20x64%20%7C%20Linux%20x86__64%20%7C%20Linux%20aarch64-0078D6)
![macOS binaries](https://img.shields.io/badge/runs-x86__64%20%7C%20arm64%20Mach--O-555)

**在 Windows 和 Linux 上运行 macOS 应用。** Scion 把 macOS 程序（Mach-O，Intel 和 Apple Silicon）直接加载进
Windows 或 Linux 进程：不需要 Mac，不需要虚拟机，不需要安装 macOS。命令行工具、AppKit 和 SwiftUI 应用、Metal 图形
如今都能运行，支持的程序越来越多。

[官网](https://inigo99.github.io/scion/) · [Read in English](README.md) · [Leer en español](README.es.md) · [বাংলায় পড়ুন](README.bn.md)

<p align="center"><a href="../../releases/latest"><img src="https://img.shields.io/badge/Windows-setup.exe-1f9d6b?style=for-the-badge" alt="Windows: setup.exe"></a> <a href="../../releases/latest"><img src="https://img.shields.io/badge/Linux-AppImage-333333?style=for-the-badge" alt="Linux: AppImage"></a><br><sub>在 release 页面：Windows 选 <code>scion-&lt;version&gt;-windows-x64-setup.exe</code>，Linux 选 <code>.AppImage</code>。</sub></p>

<p align="center"><img src="docs/images/demo-windows.gif" alt="Windows 上的 Scion:下载并打开 Hex Fiend 和 Maccy" width="816"><br><sub>Hex Fiend + Maccy · Windows</sub></p>

<p align="center"><img src="docs/images/demo.gif" alt="PureMac、Hex Fiend 和一个旋转的 Metal 立方体在 Linux 上通过 Scion 运行" width="900"><br><sub>PureMac (SwiftUI)、Hex Fiend (AppKit) 和一个 Metal 窗口：未经修改的 macOS 二进制文件在原生 Linux 主机上运行。由<a href=".github/workflows/demo.yml">一条 workflow</a> 录制。</sub></p>

> **状态：实验阶段。** Scion 能运行真实的第三方应用（Maccy、Hex Fiend、Itsycal、CalendarX、FancyTool；目前只在 Linux 上试过的有 MacPass、Boop、Keka、Sequel Ace、iTerm2、TextMate 和 CotEditor）
> 和约四十个命令行程序，并通过自己的测试套件，但大多数 macOS 应用仍然需要它尚不具备的东西。它会像
> Wine 那样一个应用一个应用地成长。非常欢迎贡献，见 [CONTRIBUTING.md](CONTRIBUTING.md)。查看
> [已知可用的应用](docs/compatibility.md#known-to-work)，试用过某个应用？[反馈给我们](../../issues/new?template=app_compatibility.yml)。

## 它能做什么

| | |
|---|---|
| **两种 Mac 架构** | x86_64 程序原生运行。arm64（Apple Silicon）程序借助 Scion 库的 arm64 构建，在运行时由 [dynarmic](https://github.com/azahar-emu/dynarmic) 翻译成 x86_64；宿主调用表之后的所有东西（窗口、GPU、文件、音频）都保持原生。通用二进制默认用 x86_64，除非你指定 arm64。 |
| **自己的 macOS 运行时** | dyld、libSystem（POSIX、Mach、GCD、信号）、Objective-C 运行时、Foundation、CoreFoundation、libc++、AppKit、CoreGraphics、GameController、AudioToolbox 等等，全部从头编写。 |
| **基于 Vulkan 的 Metal** | Apple 编译的着色器（`.metallib`、AIR 位码）被翻译成 SPIR-V；Metal Shading Language 源码在运行时用 Clang 编译。Compute、render、窗口（`CAMetalLayer`、`MTKView`）、部分 Metal 4 和 MetalFX。 |
| **Swift** | Swift 运行时和标准库、Darwin/Dispatch/Foundation 覆盖层、Swift Concurrency，以及 Scion 自研的 Combine 和 SwiftUI。 |
| **应用依赖的功能** | 网页（`WKWebView`，由你已有的 Edge 或 Chromium 绘制，Linux 上也可用 WebKitGTK）、JavaScriptCore、RTF 和 HTML 文本、使用系统语言的拼写检查、Core Image 滤镜、PDF 和 SVG 图像、ICU、SQLite，以及应用自带的服务（XPC）。 |
| **像 Windows 一样自然** | 真正的 Win32 窗口、菜单、文件对话框、通知区域图标、键盘、鼠标、带震动的 XInput 手柄、WASAPI 音频。单文件安装器，一个列出你 Mac 应用的窗口（拖入即可添加），带每个应用图标和文件类型的开始菜单项，以及大白话的错误提示。 |
| **融入你的桌面** | 应用只会打开一次，支持自己的链接（`myapp://`）、全局快捷键和“登录时打开”。它跟随浅色/深色模式和你的键盘布局，接受拖到窗口上的文件，并把窗口内容告诉屏幕阅读器（UI Automation、AT-SPI）。 |
| **Linux 原生运行** | 不用 Wine：SDL2 窗口，一个管理你应用的窗口（添加、运行、移除），菜单栏，带 D-Bus 菜单的桌面托盘状态项，逐屏幕缩放的 HiDPI，通知，`scion install` 菜单项。x86_64 和 aarch64（Raspberry Pi、ARM 笔记本），以 tarball 或 AppImage 形式提供。见 [在 Linux 上](#在-linux-上)。 |

## 快速上手

**在 Windows 上**，三次点击，无需终端：

1. 从 [Releases](../../releases) 页面下载 `scion-<version>-windows-x64-setup.exe` 并运行。它为你的
   用户安装（无需管理员权限），添加开始菜单项，并（如果保留勾选）把 Scion 加入 PATH，在 `.app` 文件夹的右键
   菜单中增加 **Open with Scion** 项，并让 `.dmg` 双击即用 Scion 打开。安装程序目前没有签名，Windows 可能会提示发布者未知：
   请先[校验文件](#校验你的下载)，再选择 **更多信息** > **仍要运行**。
2. 从开始菜单打开 **Scion**（或双击 `scion.exe`）。一个窗口会列出你的 macOS 应用及其图标。
3. 点击 **Add an app** 并选择一个 `App.app` 文件夹，或包含它的 `.dmg` / `.zip` / `.pkg`。也可以直接把应用
   拖进窗口。在列表中双击即可运行。**Run a file once** 不添加应用、直接运行一次程序，
   **Remove** 则撤销一次安装。

<p align="center"><img src="docs/images/screenshot.png" alt="Hex Fiend、一个 Metal 3D 立方体和 Itsycal 在 Windows 11 上通过 Scion 运行" width="760"><br><sub>Windows 11 上的 Hex Fiend (AppKit)、一个 Metal 窗口（<code>CAMetalLayer</code>）和 Itsycal 的菜单栏日历。</sub></p>

缺少什么时，Scion 会用大白话说出来，而不是悄悄失败：磁盘映像已损坏，文件夹不是 App.app，缺少某个库或缺少
Vulkan 驱动。库窗口在打开时会检查这些，`scion doctor` 可以在终端里检查。应用崩溃时，它会提供重新打开或反馈的选项；在 Windows 上，
应用卡死后再次打开它，Scion 会提供关闭并重新启动的选项。**Updates**（`scion update`）会更新 Windows 上已安装的 Scion 和 Linux 上的 AppImage，
前提是下载的文件与 GitHub 记录的 SHA-256 一致；通过包管理器或 zip 得到的版本则打开 release 页面。
它也会在作者发布的地方查找你的 Mac 应用的新版本，由你选择安装哪些；旧版本会保留，右键点击应用即可退回。**Report a problem**（`scion report`）会写出并复制一个文本文件，包含
版本号、doctor 的发现、你安装的应用和最近的日志行，可以直接粘贴到 issue 里。选中某个应用时还会
出现 **This app does not work**：它让应用运行 20 秒，记下它需要什么而 Scion 缺少什么，然后打开兼容性
表单。当 Windows 说西班牙语时，窗口也会说西班牙语
（`SCION_LANG=es` 或 `en` 可以强制指定）。

**全局快捷键。** Command 对应 Windows（Super）键：Maccy 的快捷键是 Win+Shift+C。在 Windows 上，如果另一个程序已占用该快捷键，Scion 会用 Ctrl+Alt 代替
Windows 键（Ctrl+Alt+Shift+C），并告诉你。

### 校验你的下载

只从 [Releases](../../releases) 下载，永远不要从其他网站或重新打包的版本下载：每个 release 都带有 `SHA256SUMS`
文件供你校验（Windows 上 `Get-FileHash file.zip`，Linux 上 `sha256sum -c SHA256SUMS --ignore-missing`）。Metal 应用
需要支持 Vulkan 1.3 的 GPU 驱动（当前 NVIDIA、AMD 和 Intel 的驱动都支持）。

**从终端**（zip 也可以：解压到任何地方）：

```powershell
scion.exe path\to\tool --help             # 命令行程序
scion.exe "path\to\Some App.app"          # 应用包（也可以：拖到 scion.exe 上）
scion.exe "path\to\Some App.dmg"          # 包含 App.app 的 .dmg、zip 或安装包 .pkg
scion.exe install "path\to\Some App.app"  # 开始菜单快捷方式、图标、“打开方式”和卸载项
scion.exe uninstall "path\to\Some App.app"
scion.exe library --list                   # 已安装的应用（Linux 上也可以）
scion.exe doctor                           # Scion 需要什么，以及要修复什么
scion.exe update                           # 更新到最新的 Scion
scion.exe update apps                      # 你的应用的新版本（"all" 全部安装）
```

配合 [Scoop](https://scoop.sh/)，`scoop install https://raw.githubusercontent.com/inigo99/scion/main/packaging/scoop/scion.json`
会把 `scion` 和 `scionw` 放到你的 PATH 上（其他包管理器见 [packaging/](packaging/README.md)）。

`scionw.exe` 功能相同但不带控制台窗口（开始菜单快捷方式使用它；错误显示在消息框中，
输出写入 `%LOCALAPPDATA%\scion\logs`）。设置 `SCION_ARCH=arm64` 可以运行通用二进制的 Apple Silicon 那一半。更多开关见 [docs/environment.md](docs/environment.md)。

Scion 运行的是你已经拥有的程序。它不包含 macOS 本身的任何内容（只有 Apple 以开源形式发布的代码，
遵循其开源许可证），你也不需要 Mac 或 Apple SDK。

## 在 Linux 上

<p align="center"><img src="docs/images/library-linux.png" width="640" alt="Linux 上的 Scion 窗口，显示已安装应用的图标：eul、Hex Fiend、KeepingYouAwake、Maccy、PureMac、Reminders MenuBar 和 Whisky"></p>

Scion 有原生的 Linux 主机：不用 Wine，同样的 macOS 程序和应用程序包。从
[Releases](../../releases) 下载 `scion-<version>-linux-x86_64.tar.xz`，解压到任何地方，从里面运行 `scion`。
它需要一个较新的发行版（基于 Ubuntu 24.04 构建），带 SDL2、FreeType、fontconfig、libpng、libjpeg、libcurl、
Vulkan 和 LLVM 20，以及供 Metal 应用使用的 Vulkan 驱动：

```sh
sudo apt install libsdl2-2.0-0 libfreetype6 libfontconfig1 libpng16-16 libjpeg-turbo8 libcurl4 libvulkan1 libllvm20 \
                 mesa-vulkan-drivers zenity libnotify-bin xdg-utils   # Debian/Ubuntu
tar xf scion-<version>-linux-x86_64.tar.xz && cd scion-<version>-linux-x86_64
./scion path/to/tool --help                # 命令行程序
./scion "path/to/Some App.app"             # 应用包
SCION_ARCH=arm64 ./scion "path/to/Some App.app"   # 通用二进制的 Apple Silicon 那一半
./scion install "path/to/Some App.app"     # 应用菜单项、图标和文件类型（freedesktop.org）
./scion doctor                             # 这台机器上 Scion 需要什么，以及要修复什么
./scion report                             # 一份供 bug 报告使用的文本文件，已替你复制
./scion uninstall "path/to/Some App.app"
./scion bundle path/to/executable --icon icon.png   # 用 Swift SDK 构建的程序，套一个 App.app
```

打开和保存对话框使用桌面自己的（xdg-desktop-portal），没有 portal 时用 zenity 的；通知
发到桌面（没有通知服务时用 libnotify-bin 的 notify-send），xdg-utils 负责打开应用交给桌面的
链接和文档。`scion library`（或从应用菜单打开 Scion，或双击 AppImage）会打开一个
窗口，列出你已安装的 macOS 应用：双击其一即可运行，**Add an app** 安装另一个（App.app，或包含它的 `.dmg` / `.zip` / `.pkg`），也可以把它
拖进去。这些文件同样可以从命令行打开。命令行程序、AppKit 和 SwiftUI
应用以及 Metal 都能运行，Intel 和 Apple Silicon 皆可，完整的测试套件在 Linux 主机上通过；Whisky 和
PureMac 这样的真实应用能打开自己的窗口，带菜单栏、桌面托盘状态项和 HiDPI。

或者使用 `scion-<version>-x86_64.AppImage`（0.3.0 起提供）：单个文件自带 SDL2、FreeType、LLVM
以及其余依赖，因此系统只需提供 glibc 和 Vulkan 驱动。`chmod +x` 之后像 `scion` 一样运行
（`./scion-<version>-x86_64.AppImage "Some App.app"`）；`install` 会创建启动 AppImage 的菜单项。

在 Debian、Ubuntu 或 RPM 系发行版上，还可以用 `scripts/deb-rpm.sh` 构建 `.deb` 或 `.rpm`
（[docs/building.md](docs/building.md)）；release 目前还不附带它们。

或者用 Flatpak（0.4.1 起提供）：`flatpak install --user scion-<version>-x86_64.flatpak`（它会
从 Flathub 获取运行时），然后 `flatpak run io.github.inigo99.Scion "Some App.app"`，或从应用菜单
打开 Scion，它会询问你要打开的应用。它能访问你的主目录；[packaging/README.md](packaging/README.md) 说明了其他细节。

在 ARM（aarch64）Linux 机器上，例如 Raspberry Pi 或 ARM 笔记本，Scion 运行 arm64（Apple Silicon）
程序以及通用二进制的 arm64 那一半，包括 Metal：从
[Releases](../../releases) 下载 `scion-<version>-linux-aarch64.tar.xz` 或
`scion-<version>-aarch64.AppImage`（0.3.0 起提供），或按 [docs/building.md](docs/building.md)
的说明构建主机。

## 工作原理

```
   macOS 程序 (Mach-O, x86_64 或 arm64)
          │  由 Scion 的 dyld 加载并链接
          ▼
 ┌──────────────────── 客户端：本仓库构建的 Mach-O 库 ────────────────────────────────────────┐
 │  libSystem · libobjc · Foundation · AppKit · Metal · GameController · AudioToolbox         │
 │  libc++ · Swift 运行时 · Combine · SwiftUI                                                 │
 └───────────────────────────────────────────────┬────────────────────────────────────────────┘
                                                │  宿主调用：线程、内存、文件、窗口、GPU…
 ┌───────────────────────────────────────────────┴────────────────────────────────────────────┐
 │  scion.exe: 加载器, arm64 → x86_64 JIT, Win32 窗口, 输入, 音频                             │
 │  scion-metal.dll: 基于 Vulkan 的 Metal, AIR → SPIR-V · scion-msl.dll: MSL 编译器           │
 └────────────────────────────────────────────────────────────────────────────────────────────┘
```

客户端库是真正的 Mach-O dylib，实现了 Apple 的 API 和 ABI，因此应用的二进制文件
链接它们的方式与在 macOS 上完全相同。凡是需要宿主的部分，都通过一张狭窄的宿主调用表进入 `scion.exe`。
[docs/architecture.md](docs/architecture.md) 解释了各个组成部分。

## Scion、Darling 与 XNULinux

三者都在另一套系统上运行 macOS 软件，方式各不相同：

| | Scion | [Darling](https://www.darlinghq.org/) | [XNULinux](https://github.com/AFK-surf/xnulinux) |
|---|---|---|---|
| 运行对象 | macOS 应用，一次一个 | macOS 程序，包括越来越多的图形应用 | 整个 macOS，装在 Linux 里 |
| 方式 | 自研 macOS 库（AppKit、SwiftUI、Metal…）跑在普通进程里 | macOS 的开源用户态，用一个服务器（darlingserver）代替内核的位置 | XNU（macOS 的内核）作为 Linux 内核模块 |
| 支持的主机 | Linux（x86_64 和 ARM）与 Windows | Linux（x86_64 和 ARM） | Linux arm64 |
| 需要 Apple 提供 | 什么都不需要 | 什么都不需要 | 你自有的 macOS 安装和一台用来准备的 Mac |
| 应用的样子 | 你桌面上的窗口，带其菜单、托盘和对话框 | Linux 桌面上的窗口（Steam、VLC、游戏……） | 一个独立的 macOS 桌面 |

XNULinux 运行的是 Apple 自己的系统，因此能用的应用多得多；Scion 不需要 Apple 的任何东西、能跑在更多机器上，
而且每个应用都融入你的桌面。

## 文档

- [架构](docs/architecture.md)：macOS 程序如何在 Windows 和 Linux 上跑起来
- [构建](docs/building.md)：在 Linux 上从源码构建一切
- [测试](docs/testing.md)：回归测试套件，在 Linux 主机、Windows 和 Wine 下
- [FAQ](docs/faq.md)：是否合法、是否安全、与 Wine 和 Darling 有何不同、什么永远跑不了
- [兼容性](docs/compatibility.md)：什么能用、什么不能用，以及如何查明某个应用为何失败
- [让一个应用跑起来](docs/porting-an-app.md)：把一个卡住的应用调通的循环
- [垫片与配置](docs/shims.md)：在文本文件里回答应用要什么、Scion 缺什么，让它跑起来
- [插件](docs/plugins.md)：从你自己构建的库中补上应用需要的类和方法，无需重新构建 Scion
- [API 覆盖面](docs/api-surface.md)：每个库实现到什么程度，按源码统计
- [环境变量](docs/environment.md)：运行、跟踪和剖析的开关
- [性能](docs/performance.md)：如何度量 Scion、目前处于什么水平、还有哪里可以提速
- [开发者指南](docs/for-developers.md)：在 Linux 和 Windows 上构建并测试你的 Swift Mac 应用
- [Swift SDK](docs/swift-sdk.md)：用 SwiftPM 和 Scion 的库在 Linux 上构建 Mac 应用，无需 Apple SDK
- [用 xtool 构建](docs/xtool.md)：用 xtool 在 Linux 上构建 Mac 应用并用 Scion 运行
- [路线图](docs/roadmap.md)：项目将走向何方

## 贡献

欢迎带可复现案例的 bug 报告、修复和新 API。最简单的入手方式是找一个几乎能跑的应用：
`python3 scripts/trace-report.py -- bin/scion "Some App.app"` 会列出它缺少什么，按急需程度排序；实现
最上面一条并加一个测试（[让一个应用跑起来](docs/porting-an-app.md)）。请先阅读
[CONTRIBUTING.md](CONTRIBUTING.md)；其中解释了让项目在法务上保持安全的 clean-room 规则。

## 许可证

Scion 以 [MIT License](LICENSE) 发布。它构建在其他开源项目之上，遵循它们各自的许可证
（dynarmic、Indium、LLVM、Swift、Apple 的开源头文件等）；见
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 免责声明

Scion 是一个独立项目。它与 Apple Inc. 无隶属关系，未获其认可或赞助。Apple、macOS、Metal、
Swift、SwiftUI、AppKit、Xcode 和 Apple Silicon 是 Apple Inc. 的商标，此处仅用于描述兼容性。
Scion 不包含 Apple 闭源软件的任何代码或二进制文件。使用它运行程序时，你需自行遵守这些程序的
许可证。

## 致谢

没有 [dynarmic](https://github.com/azahar-emu/dynarmic)、[Indium](https://github.com/darlinghq/indium)
以及 [Darling](https://www.darlinghq.org/) 项目的 darling-metal、[LLVM](https://llvm.org/)、
[Swift](https://www.swift.org/)、[Khronos](https://www.khronos.org/) SPIR-V 头文件、
[MinGW-w64](https://www.mingw-w64.org/) 和 [Wine](https://www.winehq.org/)，以及众多记录
macOS 工作原理的人，就没有 Scion。
