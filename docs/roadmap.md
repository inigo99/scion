# Roadmap

Scion's goal is simple to state: a macOS app should run on Windows the way a Windows app runs on Linux with Wine.
Getting there is a long road, walked one app at a time. This page says where the project stands and what would move it
furthest.

## How it got here

| Milestone | What it proved |
|---|---|
| Mach-O on Windows | A macOS binary (x86_64 natively, arm64 through dynarmic) loads, links and runs inside a Windows process. |
| Command-line programs | Real Go (esbuild) and Rust (Biome) tools run, for both architectures. |
| Runtime | Signals, Mach memory and threads, multi-image dyld, Blocks and GCD, an Objective-C runtime and Foundation of Scion's own. |
| Full arm64 | C++ with exceptions, Objective-C exceptions, guest JITs, `vm_remap`; class-dump runs as an arm64-only app. |
| Metal | Compute and rendering on Vulkan; a translator for modern AIR; MSL compiled at run time; windows with `CAMetalLayer`. |
| GUI | AppKit windows, drawing, controls, menus, keyboard and mouse, controllers with rumble, audio. |
| Metal 4 | Enough of the `MTL4*` API, bindless argument buffers and imported memory for a real game engine's graphics tests. |
| Swift | The Swift runtime and overlays; SwiftFormat (built by Apple) runs; Hex Fiend and Itsycal run. |
| Concurrency and SwiftUI | Swift Concurrency; Scion's own Combine and SwiftUI with the ABI of Apple's, enough for Reminders MenuBar, and later Whisky, PureMac, eul and, with SwiftData, Maccy. |
| Open source | Renamed Scion, MIT-licensed, English documentation, a reproducible build and test suite. |
| CI and releases | Every pull request is built and tested on Wine, the Linux host and Windows, with the file readers fuzzed; `v*` tags publish releases. |
| Linux | A native Linux host (no Wine): command-line programs, AppKit and SwiftUI apps and Metal, x86_64 and arm64. On ARM (aarch64) Linux machines, arm64 programs, Metal included. On Android, a command-line host built with the NDK. |
| Easy to use | A Windows installer, a window with your installed apps (add by dropping, double-click to run), right-click "Open with Scion", `.dmg`, `.zip` and `.pkg` opening, a notice when an app crashes, `scion doctor` and `scion report`, plain-words errors, a Spanish interface; the same window on Linux. Scion updates itself, and the apps. CoreLocation answers heading (none, as on a Mac without a compass) and, opt-in, geocoding. |
| At home on the desktop | Apps open once and come to the front, with their links, global shortcuts and opening at login; light and dark, keyboard layouts, files dropped on windows, screen readers. |
| Everyday apps | Editors, database clients, terminals and password managers: web pages, JavaScriptCore, Auto Layout solved as on a Mac, Cocoa bindings, undo, spelling, RTF and HTML, XPC to an app's own services, other programs' windows and keys when you allow it, and the glass look of macOS 26. |
| Fast arm64 | dynarmic compiles twice as fast; threads share translated code, and it is kept on disk, so an arm64 app starts about twice as fast from its second run. |

## Next

These are the areas where work has the most effect. Each is self-contained enough for one contributor to own.

**Linux** (`src/host_linux.cpp`, `src/ui_linux.cpp`)
- Publishing packages in distributions (Fedora, Debian, Nix); `scripts/deb-rpm.sh` already builds a `.deb` and an
  `.rpm`. The menu bar, menus, the tray (with D-Bus menus), HiDPI (a scale
  per screen), portal dialogs, an AppImage and a Flatpak are there.
- Android (on hold): an APK around the command-line host (SDL2 for windows, the phone's location for CoreLocation). Apple's own services (Find My, iCloud) are out of scope: they need Apple's servers and an Apple device's identity.

**Run more apps**
- Networking: WebSockets and a URL cache in `URLSession`; TLS and Bonjour in `Network.framework`; GCD sources on Windows pipes. Sockets,
  HTTP(S) `URLSession` with cookies and authentication, TCP and UDP connections, and GCD sources are there.
- Child processes: `fork` where it can be had (Linux); signals delivered to children's handlers on Windows.
- Text: real glyphs and shaping (DirectWrite, HarfBuzz) for outlines, features and right-to-left text; input methods, and showing
  what one is composing; rich-text editing commands in `NSTextView`. CoreText layout, styled text, undo and spelling are there.
- Animations and shadows of CoreAnimation's layers; Core Data; events of other programs that an app changes (LinearMouse), and what is inside their windows.
- AVFoundation playback; audio input.
- More of SwiftUI: what real window apps need (Whisky and PureMac open their windows, eul shows its menu bar icon; notification actions and replies; blur, shadows and the drawing order of `zIndex`; an SMC for eul's sensors; `top -l` and other macOS-only command-line tools apps run; other processes' info (only this process is visible); Charts' bar and other marks; resizable split views; table sorting, matched geometry...); more modifiers, toolbar customization. Navigation, grids, animations,
  transitions, custom layouts and toolbars are there.

**Graphics**
- Time the shader caches ([performance.md](performance.md#shaders)) on real Metal apps and, if the driver's own cache is
  not enough, keep a Vulkan pipeline cache next to them (Indium creates its pipelines with none).
- Metal ray tracing (`VK_KHR_ray_tracing_pipeline`), mesh shaders (`VK_EXT_mesh_shader`), `simdgroup_matrix` on
  cooperative matrices.
- Tile shaders and imageblocks emulated on desktop GPUs; programmable blending ordered within a draw
  (`VK_EXT_rasterization_order_attachment_access`).
- A Direct3D 12 back end, for machines whose Vulkan drivers are poor.

**Easier still**
- A signed Windows installer, so that Windows does not warn about it, and Scion in winget's own repository.
- Screen readers: the menus Scion draws and its library window on Linux, `NSAccessibilityElement`, text by character on Windows (TextPattern).
- Views that light up while files are dragged over them.
- A visual check of the library window on real desktops: it is covered by compile and CI only, so reports are welcome.

**Developers**
- **Mac and iPhone apps without a Mac.** Building for the Mac is there ([Swift SDK](swift-sdk.md)). For the iPhone, [xtool](https://github.com/xtool-org/xtool) builds, signs and installs
  SwiftPM apps from Linux and WSL, from the user's own copy of Xcode. What it lacks is what Scion could add: `actool` and `ibtool` (asset catalogs, storyboards) are Mac programs, and an open
  replacement for them would serve both. First step: a guide tried from an empty machine to an app on an iPhone. To settle before: what Xcode's license allows outside a Mac.
- `xcodebuild`-compatible builds with Apple's open-source Swift Build, so Xcode projects build on Windows.

## Proposing something

Open an issue describing the app or the API, what you plan to do, and how you will test it. Larger changes (a new
framework, a new host back end) are best discussed before the code is written.
