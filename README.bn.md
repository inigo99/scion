<h1 align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg"><img src="docs/images/logo.svg" alt="Scion" height="96"></picture></h1>

[![CI](https://github.com/inigo99/scion/actions/workflows/ci.yml/badge.svg)](https://github.com/inigo99/scion/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/inigo99/scion)](https://github.com/inigo99/scion/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Windows%20x64%20%7C%20Linux%20x86__64%20%7C%20Linux%20aarch64-0078D6)
![macOS binaries](https://img.shields.io/badge/runs-x86__64%20%7C%20arm64%20Mach--O-555)

**Windows ও Linux-এ macOS অ্যাপ চালান।** Scion macOS প্রোগ্রাম (Mach-O, Intel ও Apple Silicon) সরাসরি একটি
Windows বা Linux প্রসেসে লোড করে: Mac লাগে না, virtual machine লাগে না, macOS ইনস্টলও লাগে না। Command-line টুল, AppKit ও SwiftUI অ্যাপ এবং Metal গ্রাফিক্স আজই কাজ করে, ক্রমবর্ধমান সংখ্যক প্রোগ্রামের ক্ষেত্রে।

[ওয়েবসাইট](https://inigo99.github.io/scion/) · [Read in English](README.md) · [Leer en español](README.es.md) · [简体中文](README.zh-CN.md)

<p align="center"><a href="../../releases/latest"><img src="https://img.shields.io/badge/Windows-setup.exe-1f9d6b?style=for-the-badge" alt="Windows: setup.exe"></a> <a href="../../releases/latest"><img src="https://img.shields.io/badge/Linux-AppImage-333333?style=for-the-badge" alt="Linux: AppImage"></a><br><sub><code>scion-&lt;version&gt;-windows-x64-setup.exe</code> (Windows), <code>.AppImage</code> (Linux)</sub></p>

<p align="center"><img src="docs/images/demo-windows.gif" alt="Windows-এ Scion: Hex Fiend ও Maccy" width="816"><br><sub>Hex Fiend + Maccy · Windows</sub></p>

<p align="center"><img src="docs/images/demo.gif" alt="PureMac, Hex Fiend ও ঘূর্ণায়মান একটি Metal cube Linux-এ Scion দিয়ে চলছে" width="900"><br><sub>PureMac (SwiftUI), Hex Fiend (AppKit) ও একটি Metal উইন্ডো: অপরিবর্তিত macOS বাইনারি native Linux host-এ। রেকর্ড করেছে <a href=".github/workflows/demo.yml">একটি workflow</a>।</sub></p>

> **অবস্থা: পরীক্ষামূলক (experimental)।** Scion বাস্তব third-party অ্যাপ চালায় (Maccy, Hex Fiend, Itsycal, CalendarX, FancyTool; এখন পর্যন্ত শুধু Linux-এ পরীক্ষিত MacPass, Boop, Keka, Sequel Ace, iTerm2, TextMate ও CotEditor)
> ও প্রায় চল্লিশটি command-line প্রোগ্রাম, এবং নিজের test suite পাস করে, তবে বেশিরভাগ macOS অ্যাপের এখনো এমন কিছু দরকার যা এতে নেই। এটি অ্যাপ ধরে ধরে বড় হয়, যেমনটা Wine হয়েছিল। অবদান খুবই স্বাগত; [CONTRIBUTING.md](CONTRIBUTING.md) দেখুন। দেখুন
> [কোন অ্যাপগুলো কাজ করে বলে জানা আছে](docs/compatibility.md#known-to-work), আর কোনো অ্যাপ চেষ্টা করেছেন? [জানান](../../issues/new?template=app_compatibility.yml)।

## এটি কী করে

| | |
|---|---|
| **Mac-এর দুই আর্কিটেকচারই** | x86_64 প্রোগ্রাম native-ভাবে চলে। arm64 (Apple Silicon) প্রোগ্রাম, Scion-এর লাইব্রেরির arm64 build-সহ, run time-এ [dynarmic](https://github.com/azahar-emu/dynarmic) দিয়ে x86_64-এ অনুবাদ হয়; host-call table-এর পেছনের সবকিছু (উইন্ডো, GPU, ফাইল, অডিও) native-ই থাকে। Universal বাইনারি x86_64 ব্যবহার করে, যদি না আপনি arm64 চান। |
| **নিজস্ব macOS runtime** | dyld, libSystem (POSIX, Mach, GCD, signals), Objective-C runtime, Foundation, CoreFoundation, libc++, AppKit, CoreGraphics, GameController, AudioToolbox ও আরও অনেক কিছু, একদম শুরু থেকে লেখা। |
| **Vulkan-এর উপর Metal** | Apple-এর কম্পাইল করা shader (`.metallib`, AIR bitcode) SPIR-V-তে অনুবাদ হয়; Metal Shading Language সোর্স run time-এ Clang দিয়ে কম্পাইল হয়। Compute, render, উইন্ডো (`CAMetalLayer`, `MTKView`), Metal 4 ও MetalFX-এর কিছু অংশ। |
| **Swift** | Swift-এর runtime ও standard library, Darwin/Dispatch/Foundation overlay, Swift Concurrency, এবং Scion-এর নিজস্ব Combine ও SwiftUI। |
| **অ্যাপের যা যা লাগে** | ওয়েব পেজ (`WKWebView`, আপনার Edge বা Chromium দিয়ে আঁকা, Linux-এ WebKitGTK-ও), JavaScriptCore, RTF ও HTML টেক্সট, আপনার সিস্টেমের ভাষায় বানান পরীক্ষা, Core Image filter, PDF ও SVG ছবি, ICU, SQLite, এবং অ্যাপের নিজের service (XPC)। |
| **Windows-এর মতোই লাগে** | আসল Win32 উইন্ডো, মেনু, file dialog, notification-area আইকন, কীবোর্ড, মাউস, rumble-সহ XInput gamepad, WASAPI অডিও। `scion install` একটি অ্যাপকে তার আইকন ও file type-সহ Start menu-তে যোগ করে। |
| **আপনার ডেস্কটপের অংশ** | একটি অ্যাপ একবারই খোলে, নিজের লিংক (`myapp://`), global shortcut ও "open at login"-সহ। এটি light ও dark mode এবং আপনার কীবোর্ড layout মেনে চলে, উইন্ডোর ওপর ছেড়ে দেওয়া ফাইল নেয় এবং উইন্ডোতে কী আছে তা screen reader-কে জানায় (UI Automation, AT-SPI)। |
| **Linux-এ native** | Wine নেই: SDL2 উইন্ডো, আপনার অ্যাপের উইন্ডো (যোগ, চালানো, সরানো), menu bar, D-Bus মেনুসহ ডেস্কটপের tray-তে status item, স্ক্রিনপ্রতি scale-সহ HiDPI, notification, `scion install` মেনু এন্ট্রি। x86_64 ও aarch64 (Raspberry Pi, ARM ল্যাপটপ), tarball বা AppImage হিসেবে। [Linux-এ](#linux-এ) দেখুন। |

## দ্রুত শুরু

**Windows-এ** তিন ক্লিক, টার্মিনাল ছাড়াই:

1. [Releases](../../releases) পেজ থেকে `scion-<version>-windows-x64-setup.exe` ডাউনলোড করে চালান। এটি শুধু আপনার ব্যবহারকারীর জন্য install হয়
   (administrator লাগে না), Start menu-তে একটি এন্ট্রি যোগ করে এবং টিক রাখলে PATH-এ Scion, `.app` ফোল্ডারে right-click
   **Open with Scion** এন্ট্রি এবং ডাবল-ক্লিকে `.dmg` খোলা যোগ করে। Installer-টি এখনো sign করা নয়, তাই Windows অজানা publisher-এর সতর্কতা দেখাতে পারে: আগে `SHA256SUMS` দিয়ে ফাইলটি মিলিয়ে নিন,
   তারপর **More info** > **Run anyway**।
2. Start menu থেকে **Scion** খুলুন (বা `scion.exe`-তে ডাবল-ক্লিক করুন)। একটি উইন্ডোতে আপনার macOS অ্যাপগুলো আইকনসহ দেখা যায়।
3. **Add an app** চেপে একটি `App.app` ফোল্ডার, অথবা তা ধারণকারী `.dmg`, `.zip` বা `.pkg` বেছে নিন। বা অ্যাপটি উইন্ডোর ওপর ছেড়ে দিন (drag and drop)।
   তালিকায় ডাবল-ক্লিক করলে সেটি চলে। **Run a file once** কোনো প্রোগ্রাম যোগ না করেই চালায়, আর **Remove** install ফিরিয়ে নেয়।

<p align="center"><img src="docs/images/screenshot.png" alt="Hex Fiend, একটি Metal 3D cube ও Itsycal Windows 11-এ Scion দিয়ে চলছে" width="760"><br><sub>Hex Fiend (AppKit), একটি Metal উইন্ডো (<code>CAMetalLayer</code>) ও Itsycal-এর menu bar ক্যালেন্ডার Windows 11-এ।</sub></p>

কিছু না থাকলে Scion চুপচাপ ব্যর্থ না হয়ে সহজ ভাষায় বলে দেয়: disk image নষ্ট, ফোল্ডারটি App.app নয়, কোনো library বা Vulkan driver নেই।
উইন্ডো খোলার সময়ই এটি যাচাই করে, আর টার্মিনালে `scion doctor` সেটা করে। কোনো অ্যাপ crash করলে সেটি আবার খোলার বা জানানোর সুযোগ দেয়; Windows-এ আটকে যাওয়া অ্যাপ আবার খুললে সেটি বন্ধ করে নতুন করে চালানোর সুযোগ দেয়।
**Updates** (`scion update`) Windows-এ install করা Scion ও Linux-এ AppImage আপডেট করে, যদি ডাউনলোড করা ফাইল GitHub-এর SHA-256-এর সঙ্গে মেলে; package manager বা zip থেকে নেওয়া কপির জন্য release পেজ খোলে।
এটি আপনার Mac অ্যাপগুলোর নতুন version-ও খোঁজে, যেখানে তাদের নির্মাতারা প্রকাশ করেন; কোনগুলো install হবে তা আপনি বেছে নেন। আগের version রাখা থাকে, অ্যাপে right-click করে সেটিতে ফেরা যায়।
**Report a problem** (`scion report`) version, doctor-এর ফলাফল, install করা অ্যাপ ও log-এর শেষ লাইনগুলো একটি টেক্সট ফাইলে লিখে copy করে দেয়, issue-তে paste করার জন্য।
Windows স্প্যানিশ ভাষায় থাকলে উইন্ডো স্প্যানিশে কথা বলে (`SCION_LANG=es` বা `en` দিয়ে ভাষা বাধ্য করা যায়)।

**Global shortcut।** এতে Command মানে Windows (Super) key: Maccy-র shortcut Win+Shift+C। Windows-এ অন্য কোনো প্রোগ্রাম সেটি ব্যবহার করলে Scion Windows key-এর বদলে Ctrl+Alt ব্যবহার করে
(Ctrl+Alt+Shift+C) এবং আপনাকে তা জানায়।

শুধু [Releases](../../releases) থেকে ডাউনলোড করুন, অন্য সাইট বা repackage করা build থেকে নয়: প্রতিটি release-এ আপনারটি মেলানোর জন্য একটি `SHA256SUMS` ফাইল আছে
(Windows-এ `Get-FileHash file.zip`, Linux-এ `sha256sum -c SHA256SUMS --ignore-missing`)। Metal অ্যাপের জন্য Vulkan 1.3 সমর্থিত GPU driver লাগে (বর্তমান NVIDIA, AMD ও Intel driver-এ আছে)।

**টার্মিনাল থেকে** (zip-ও চলে: যেকোনো জায়গায় unzip করুন):

```powershell
scion.exe path\to\tool --help             # একটি command-line প্রোগ্রাম
scion.exe "path\to\Some App.app"          # একটি app bundle (scion.exe-র ওপর ছেড়ে দিলেও চলে)
scion.exe "path\to\Some App.dmg"          # App.app ধারণকারী একটি .dmg, zip বা installer .pkg
scion.exe install "path\to\Some App.app"  # Start menu shortcut, আইকন, "Open with" ও uninstall এন্ট্রি
scion.exe uninstall "path\to\Some App.app"
scion.exe library --list                   # install করা অ্যাপের তালিকা (Linux-এও)
scion.exe doctor                           # Scion-এর কী দরকার ও কী ঠিক করতে হবে
```

[Scoop](https://scoop.sh/) দিয়ে `scoop install https://raw.githubusercontent.com/inigo99/scion/main/packaging/scoop/scion.json`
`scion` ও `scionw`-কে আপনার PATH-এ রাখে ([packaging/](packaging/README.md)-এ অন্য package manager-গুলো আছে)।

`scionw.exe` একই কাজ console উইন্ডো ছাড়া করে (Start menu shortcut-গুলো এটি ব্যবহার করে; ত্রুটি message box-এ দেখায়, আউটপুট যায়
`%LOCALAPPDATA%\scion\logs`-এ)। Universal বাইনারির Apple Silicon অংশ চালাতে `SCION_ARCH=arm64` সেট করুন। আরও switch আছে
[docs/environment.md](docs/environment.md)-এ।

Scion আপনার কাছে থাকা প্রোগ্রামই চালায়। এতে macOS-এর নিজের কিছু নেই (শুধু Apple যেসব কোড open source হিসেবে
তার open license-এর অধীনে প্রকাশ করে), এবং আপনার Mac বা Apple SDK দরকার নেই।

## Linux-এ

<p align="center"><img src="docs/images/library-linux.png" width="640" alt="Linux-এ Scion-এর window: eul, Hex Fiend, KeepingYouAwake, Maccy, PureMac, Reminders MenuBar ও Whisky-র আইকনসহ"></p>

Scion-এর একটি native Linux host আছে: Wine নেই, একই macOS প্রোগ্রাম ও app bundle। [Releases](../../releases) থেকে
`scion-<version>-linux-x86_64.tar.xz` ডাউনলোড করে যেকোনো জায়গায় unpack করুন এবং সেখান থেকে `scion` চালান। এর জন্য
সাম্প্রতিক একটি distribution দরকার (এটি Ubuntu 24.04-এ build করা), সঙ্গে SDL2, FreeType, fontconfig, libpng, libjpeg, libcurl,
Vulkan ও LLVM 20, আর Metal অ্যাপের জন্য একটি Vulkan driver:

```sh
sudo apt install libsdl2-2.0-0 libfreetype6 libfontconfig1 libpng16-16 libjpeg-turbo8 libcurl4 libvulkan1 libllvm20 \
                 mesa-vulkan-drivers zenity libnotify-bin xdg-utils   # Debian/Ubuntu
tar xf scion-<version>-linux-x86_64.tar.xz && cd scion-<version>-linux-x86_64
./scion path/to/tool --help                # একটি command-line প্রোগ্রাম
./scion "path/to/Some App.app"             # একটি app bundle
SCION_ARCH=arm64 ./scion "path/to/Some App.app"   # universal বাইনারির Apple Silicon অংশ
./scion install "path/to/Some App.app"     # application menu এন্ট্রি, আইকন ও file type (freedesktop.org)
./scion uninstall "path/to/Some App.app"
./scion bundle path/to/executable --icon icon.png   # Swift SDK দিয়ে build করা প্রোগ্রামের চারপাশে একটি App.app
```

Open ও save dialog ডেস্কটপের নিজের (xdg-desktop-portal), অথবা portal না থাকলে zenity-র; notification
ডেস্কটপে যায় (notification service না থাকলে libnotify-bin-এর notify-send), এবং xdg-utils অ্যাপের দেওয়া লিংক ও
ডকুমেন্ট ডেস্কটপে খোলে। `scion library` (বা অ্যাপ্লিকেশন মেনু থেকে Scion, বা AppImage-এ ডাবল-ক্লিক) আপনার install করা macOS অ্যাপগুলোর একটি উইন্ডো খোলে: ডাবল-ক্লিকে অ্যাপ চলে, **Add an app** দিয়ে আরেকটি যোগ করা যায় (একটি App.app, বা তা ধারণকারী `.dmg` / `.zip` / `.pkg`), অথবা একটি App.app উইন্ডোর ওপর ছেড়ে দিন। Command-line প্রোগ্রাম, AppKit ও SwiftUI
অ্যাপ এবং Metal চলে, Intel ও Apple Silicon দুটোই, এবং পুরো test suite Linux host-এ পাস করে; Whisky ও PureMac-এর মতো
বাস্তব অ্যাপ তাদের menu bar, ডেস্কটপের tray-তে status item ও HiDPI-সহ উইন্ডো খোলে।

অথবা `scion-<version>-x86_64.AppImage` নিন (0.3.0 থেকে): একটি ফাইল যা SDL2, FreeType, LLVM
ও বাকি সব বহন করে, ফলে সিস্টেম থেকে শুধু glibc ও Vulkan driver আসে। এটিকে `chmod +x` করে `scion` হিসেবে চালান
(`./scion-<version>-x86_64.AppImage "Some App.app"`); `install` এমন মেনু এন্ট্রি তৈরি করে যা AppImage চালু করে।

অথবা Flatpak (0.4.1 থেকে): `flatpak install --user scion-<version>-x86_64.flatpak` (এটি Flathub থেকে
তার runtime আনে), তারপর `flatpak run io.github.inigo99.Scion "Some App.app"`, অথবা application
menu থেকে Scion, যা অ্যাপটি চাইবে। এটি আপনার home ফোল্ডার দেখতে পায়; আর কী কী, তা [packaging/README.md](packaging/README.md) বলে।

ARM (aarch64) Linux মেশিনে, যেমন Raspberry Pi বা ARM ল্যাপটপে, Scion arm64 (Apple Silicon)
প্রোগ্রাম ও universal প্রোগ্রামের arm64 অংশ চালায়, Metal-সহ: [Releases](../../releases) থেকে `scion-<version>-linux-aarch64.tar.xz` বা
`scion-<version>-aarch64.AppImage` ডাউনলোড করুন (0.3.0 থেকে), অথবা [docs/building.md](docs/building.md) যেভাবে
ব্যাখ্যা করে সেভাবে host build করুন।

## এটি কীভাবে কাজ করে

```
   macOS program (Mach-O, x86_64 or arm64)
          │  loaded and linked by Scion's dyld
          ▼
 ┌──────────────────── guest side: Mach-O libraries built from this repo ─────────────────────┐
 │  libSystem · libobjc · Foundation · AppKit · Metal · GameController · AudioToolbox         │
 │  libc++ · Swift runtime · Combine · SwiftUI                                                │
 └─────────────────────────────────────────────┬──────────────────────────────────────────────┘
                                               │  host calls: threads, memory, files, windows, GPU…
 ┌─────────────────────────────────────────────┴──────────────────────────────────────────────┐
 │  scion.exe: loader, arm64 → x86_64 JIT, Win32 windows, input, audio                        │
 │  scion-metal.dll: Metal on Vulkan, AIR → SPIR-V · scion-msl.dll: MSL compiler              │
 └────────────────────────────────────────────────────────────────────────────────────────────┘
```

Guest লাইব্রেরিগুলো আসল Mach-O dylib, যা Apple-এর API ও ABI বাস্তবায়ন করে, ফলে একটি অ্যাপের বাইনারি সেগুলোর সঙ্গে
ঠিক macOS-এর মতোই link হয়। Host-এর যা দরকার, তা host call-এর একটি সরু table দিয়ে `scion.exe`-তে যায়।
[docs/architecture.md](docs/architecture.md) অংশগুলো ব্যাখ্যা করে।

## Scion, Darling ও XNULinux

তিনটিই অন্য সিস্টেমে macOS সফটওয়্যার চালায়, ভিন্ন ভিন্নভাবে:

| | Scion | [Darling](https://www.darlinghq.org/) | [XNULinux](https://github.com/AFK-surf/xnulinux) |
|---|---|---|---|
| চালায় | macOS অ্যাপ, একবারে একটি | macOS প্রোগ্রাম, ক্রমশ বেশি GUI অ্যাপ-সহ | পুরো macOS, Linux-এর ভেতরে |
| কীভাবে | একটি সাধারণ প্রসেসে নিজস্ব macOS লাইব্রেরি (AppKit, SwiftUI, Metal…) | macOS-এর open-source userland, kernel-এর জায়গায় একটি server (darlingserver) সহ | XNU, macOS-এর kernel, Linux kernel module হিসেবে |
| Host | Linux (x86_64 ও ARM) ও Windows | Linux (x86_64 ও ARM) | Linux arm64 |
| Apple থেকে দরকার | কিছুই না | কিছুই না | আপনার নিজের macOS ইনস্টলেশন ও তা প্রস্তুত করতে একটি Mac |
| অ্যাপ দেখতে | আপনার ডেস্কটপের উইন্ডো, তার মেনু, tray ও dialog-সহ | Linux ডেস্কটপের উইন্ডো (Steam, VLC, গেম…) | আলাদা একটি macOS ডেস্কটপ |

XNULinux Apple-এর নিজের সিস্টেম চালায়, ফলে অনেক বেশি অ্যাপ কাজ করে; Scion Apple-এর কিছু ছাড়াই, বেশি মেশিনে চলে, এবং
প্রতিটি অ্যাপ আপনার ডেস্কটপে যোগ দেয়।

## ডকুমেন্টেশন

- [Architecture](docs/architecture.md): একটি macOS প্রোগ্রাম কীভাবে Windows ও Linux-এ চলতে থাকে
- [Building](docs/building.md): Linux-এ সোর্স থেকে সবকিছু build করা
- [Testing](docs/testing.md): regression suite, Linux host-এ, Windows-এ ও Wine-এর অধীনে
- [FAQ](docs/faq.md): এটি কি বৈধ, কতটা নিরাপদ, Wine ও Darling থেকে কীভাবে আলাদা, কোন অ্যাপ কখনো চলবে না
- [Compatibility](docs/compatibility.md): কী কাজ করে, কী করে না, এবং একটি অ্যাপ কেন ব্যর্থ হয় তা কীভাবে বের করবেন
- [Making an app work](docs/porting-an-app.md): যে অ্যাপ মাঝপথে থেমে যায় তাকে চালু করার ধাপ
- [Shims and profiles](docs/shims.md): একটি টেক্সট ফাইলে অ্যাপ যা চায় অথচ Scion-এ নেই তার উত্তর দিয়ে অ্যাপ চালু করা
- [Plugins](docs/plugins.md): Scion আবার বিল্ড না করে নিজের তৈরি লাইব্রেরি থেকে অ্যাপের দরকারি ক্লাস ও মেথড যোগ করা
- [API surface](docs/api-surface.md): প্রতিটি লাইব্রেরি কতটুকু বাস্তবায়ন করেছে, সোর্স থেকে গোনা
- [Environment variables](docs/environment.md): চালানো, tracing ও profiling-এর switch
- [Performance](docs/performance.md): Scion মাপা, এটি কোথায় আছে, কী দ্রুত করা বাকি
- [For developers](docs/for-developers.md): আপনার Swift Mac অ্যাপ Linux ও Windows-এ build ও test করুন
- [Swift SDK](docs/swift-sdk.md): SwiftPM ও Scion-এর লাইব্রেরি দিয়ে Linux-এ Mac অ্যাপ build করুন, Apple SDK ছাড়াই
- [Building with xtool](docs/xtool.md): xtool দিয়ে Linux-এ একটি Mac অ্যাপ build করে Scion দিয়ে চালান
- [Roadmap](docs/roadmap.md): প্রজেক্টটি কোথায় যাচ্ছে

## অবদান রাখা

পুনরাবৃত্তিযোগ্য case-সহ bug report, fix ও নতুন API — সবই স্বাগত। ঢোকার সবচেয়ে সহজ পথ এমন একটি অ্যাপ যা প্রায়
কাজ করে: `python3 scripts/trace-report.py -- bin/scion "Some App.app"` চালান, সবচেয়ে বেশি দরকারি অনুপস্থিত অংশ বাস্তবায়ন করুন এবং একটি test যোগ করুন ([Making an app work](docs/porting-an-app.md))। অনুগ্রহ করে আগে
[CONTRIBUTING.md](CONTRIBUTING.md) পড়ুন; এটি সেই clean-room নিয়ম ব্যাখ্যা করে যা প্রজেক্টটিকে আইনগতভাবে নিরাপদ রাখে।

## লাইসেন্স

Scion [MIT License](LICENSE)-এর অধীনে প্রকাশিত। এটি অন্য open-source প্রজেক্টের উপর তাদের নিজ নিজ লাইসেন্সে দাঁড়িয়ে
(dynarmic, Indium, LLVM, Swift, Apple-এর open-source header ও অন্যান্য); [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) দেখুন।

## দায় অস্বীকার (Disclaimer)

Scion একটি স্বাধীন প্রজেক্ট। এটি Apple Inc.-এর সঙ্গে যুক্ত, তাদের দ্বারা অনুমোদিত বা পৃষ্ঠপোষকতাপ্রাপ্ত নয়। Apple, macOS, Metal,
Swift, SwiftUI, AppKit, Xcode ও Apple Silicon Apple Inc.-এর trademark, এখানে শুধু compatibility বর্ণনা করতে ব্যবহৃত।
Scion-এ Apple-এর closed-source সফটওয়্যারের কোনো কোড বা বাইনারি নেই। আপনি যেসব প্রোগ্রাম এটি দিয়ে চালান, সেগুলোর লাইসেন্স
মানার দায়িত্ব আপনার।

## কৃতজ্ঞতা

Scion হতো না [dynarmic](https://github.com/azahar-emu/dynarmic),
[Darling](https://www.darlinghq.org/) প্রজেক্টের [Indium](https://github.com/darlinghq/indium) ও darling-metal,
[LLVM](https://llvm.org/), [Swift](https://www.swift.org/), [Khronos](https://www.khronos.org/) SPIR-V header,
[MinGW-w64](https://www.mingw-w64.org/) ও [Wine](https://www.winehq.org/) ছাড়া, এবং যারা macOS কীভাবে কাজ করে তা নথিভুক্ত করেছেন তাদের ছাড়া।
