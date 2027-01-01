# Compatibility

Scion is young. It runs the programs below, and its libraries implement the APIs those programs (and the test suite)
use. Most other macOS apps will stop somewhere, usually at an Objective-C method or a C function Scion does not have yet.
That is expected, and it is the best way to contribute: each missing piece added makes the next app more likely to run.

## Known to work

Checked by the test suite (`tests/cases.txt`), on Windows, on the native Linux host and under Wine, for both
architectures unless noted.

| Program | Kind | What is checked |
|---|---|---|
| [esbuild](https://esbuild.github.io/) 0.28.2 | Go, command line | `--version`, bundling a TypeScript project |
| [Biome](https://biomejs.dev/) 2.6.2 | Rust, command line | `--version`, formatting a file |
| [SwiftFormat](https://github.com/nicklockwood/SwiftFormat) 0.64.5 | Swift (built by Apple's toolchain), universal | linting clean and dirty files |
| [class-dump](https://github.com/nygard/class-dump) 3.5 | Objective-C + Foundation, arm64 | dumping an Objective-C binary |
| [Hex Fiend](https://hexfiend.com/) 2.18.1 | AppKit, document-based | opens a file in a document window; by hand: scrolling, a new window when it is opened again |
| [Itsycal](https://www.mowglii.com/itsycal/) 0.15.15 | AppKit, menu bar | status icon, its calendar popover, images from `Assets.car` |
| [KeepingYouAwake](https://keepingyouawake.app/) 1.6.8 | AppKit, menu bar, Sparkle | status icon, and a click that turns it on (`caffeinate`, below) |
| [Maccy](https://maccy.app/) 2.8.0 | SwiftUI, SwiftData, App Intents, menu bar | opens its history; by hand: copies from other programs, search, choosing one, preferences, its global shortcut (opening and closing it again and again, 0.6.3). Text only: no images or files |
| [Reminders MenuBar](https://github.com/DamascenoRafael/reminders-menubar) 2.2.0 | SwiftUI, menu bar | status icon and its SwiftUI popover |
| [Whisky](https://github.com/Whisky-App/Whisky) 2.3.5 | SwiftUI (macOS 14), arm64, Sparkle | opens its main window |
| [PureMac](https://github.com/momenbasel/PureMac) 3.4.0 | SwiftUI (macOS 13), Charts, CryptoKit, x86_64 and arm64 | opens its main window |
| [Alacritty](https://alacritty.org/) 0.15.1 | winit (Rust), OpenGL 3.3, a pseudo-terminal | on Linux: a shell, typing, colors, a new size, `exit`. On Windows it stops when it opens the shell |
| [iTerm2](https://iterm2.com/) 3.7.10 | Objective-C and Swift, Metal, a helper program of its own, x86_64 | on Linux, by hand: a shell, typing, colors, Unicode, tabs, split panes. Its web browser, AI, password manager and video do not work. Windows has no pseudo-terminals for Mac programs yet: it cannot open a shell there |
| [TextMate](https://macromates.com/) 2.0.23 | Objective-C++, x86_64 | on Linux, by hand: opens a file, edits, undoes, saves, menus. The line numbers are cut; its HTML output windows are not tested |
| [CalendarX](https://github.com/ZzzM/CalendarX) 2.3.7 | SwiftUI, menu bar, x86_64 and arm64 | on Linux and Windows 11, by hand: the calendar with its lunar dates, other months, a day, its settings. Its widget has no desktop to be on |
| [FancyTool](https://github.com/FancyTool/FancyToolApp) 1.1.0 | SwiftUI (Xcode 26), Charts, menu bar, x86_64 and arm64 | on Linux and Windows 11, by hand: the animated icon, its menu, its settings. Screenshots, screen recording and the Wi-Fi part do not work |
| [MacPass](https://github.com/MacPass/MacPass) 0.8.2 | AppKit, bindings, KeePassKit | opens a KDBX 4 database (Argon2, AES) with its password; groups, entries, the inspector, toolbar. No autotype into other apps |
| [Clocker](https://github.com/n0shake/Clocker) 26.13 | AppKit in Swift, menu bar | its setup, the status icon and its panel: the calendar, the places and their times, the slider. Some details of a row are out of place |
| [MacDown](https://github.com/MacDownApp/macdown) 0.7.3 | AppKit, documents, x86_64 | on Linux, by hand: opens a file, edits it with its colors, saves it, its preferences; the preview, which follows the editor (with WebKitGTK or Chromium; on Windows with Edge) |
| [KeyCastr](https://github.com/keycastr/keycastr) 0.11.1 | AppKit, menu bar | shows the keys pressed in any program, once allowed (X11; not tested on Windows) |
| [Boop](https://github.com/IvanMathy/Boop) 1.4.0 | AppKit in Swift, storyboard | edits and colors text, and its 72 scripts run (on JavaScriptCore) |
| [Keka](https://www.keka.io/) | AppKit, Objective-C | compresses and extracts with its own tools; asks once for each folder it writes to, as a sandboxed app does on a Mac |
| [Sequel Ace](https://sequel-ace.com/) 6.1.0 | AppKit, Objective-C and Swift, SwiftUI, the MySQL client | on Linux, by hand, with a MariaDB server: connects, lists tables, shows their structure and contents, runs queries with the SQL in colors. No SSH tunnel tried; each tab is a window |
| [NetNewsWire](https://github.com/Ranchero-Software/NetNewsWire) | AppKit in Swift, frameworks, SQLite | refreshes its feeds; smart feeds, the list of articles and what is read. The article itself, with WebKitGTK or Chromium (on Windows with Edge) |
| [Syntax Highlight](https://github.com/sbarex/SourceCodeSyntaxHighlight) 2.1.24 | AppKit in Swift, storyboard | its settings window, with what its own XPC service keeps: themes, fonts and formats. The Quick Look part is the Mac's |
| [TomatoBar](https://github.com/ivoronin/TomatoBar) 3.5.0 | SwiftUI, menu bar | status icon and its popover; the timer starts |
| [eul](https://github.com/gao-sun/eul) 1.6.2 | SwiftUI menu bar app, IOKit, x86_64 and arm64 | shows its icon (no SMC: no temperatures or fans) |

### Command-line programs

`tests/cli.sh` downloads the Mac versions of 37 popular programs from their authors and gives each a small job (`tests/cli.txt`: search a folder, turn Markdown into HTML, back a
folder up, serve a file...), on Intel and Apple Silicon builds.

- **All of them do it**: age, bat, bun, caddy, chezmoi, delta, deno, dust, fd, fzf, gh, golangci-lint, helix, hyperfine, jq, just, k9s, lazygit, micro, nushell, opentofu, pandoc, rclone, restic,
  ripgrep, ruff, ast-grep, shellcheck, shfmt, starship, trivy, typst, uv, xh, yq, zellij and zoxide.
- bun for Apple Silicon stops now and then in long programs: its compiler of hot JavaScript (`BUN_JSC_useDFGJIT=0` turns it off). The Intel one does not.
- helix, k9s, lazygit, micro and trivy are only asked to start.
- HTTPS works, for Go programs too: whether a server's certificate is good is asked of the host (Windows' own store; on Linux, OpenSSL with the system's CA files). Revocation is not looked at.
- zellij has no libcurl to download plugins with.

The windows of other programs can be found, read (title, place, size) and moved, once the user allows it to the app: Rectangle does
its work on Linux with X11, and the same is there for Windows. The keys and clicks given to other programs can be seen (event taps that only listen), and only after a question of its own that
"no" answers by default: **an app that you allow sees passwords too**, which a Mac would hide from it. It cannot change or stop them, so LinearMouse
cannot do its work yet. What is in other programs' windows, the notifications about them and the Mac's list of processes are not there, so neither can Sloth or Amethyst.

If you get another app running, please add it here (and, if it can be fetched from an official release, to
`tests/apps/fetch.sh` and `tests/cases.txt`).

## What is there

- **Binaries:** Mach-O x86_64 and arm64, thin or universal; classic binds and chained fixups; `@rpath` frameworks
  inside bundles; thread-local variables; Objective-C, Swift, C++, Go and Rust programs.
- **System:** files and directories, memory (`mmap`, `mprotect`, `mach_vm_*`, `vm_remap`), threads, locks, condition
  variables, Mach thread control, signals (with `sigaltstack`), GCD (queues, groups, semaphores, sources), clocks,
  `sysctl` basics, the machine's memory, CPU and load (`host_statistics`, `host_info`, `processor_set_statistics`,
  `getloadavg`). IOKit: an I/O Registry with the computer itself and nothing else (no SMC, sensors or devices) and real power sources (the host's
  battery, `IOPSCopyPowerSourcesInfo`).
- **Open-source libraries of macOS:** ICU 78 (`libicucore`, also what Foundation's transforms and `regcomp` use), SQLite 3.50, zlib, bzip2, libxml2, QuickJS (behind JavaScriptCore) and libncurses' terminfo calls.
- **AppKit for document apps:** Cocoa bindings (`NSArrayController`, `NSTreeController`, `NSObjectController`; KVO along a whole key path; no Core Data), tables and outlines of cells or views with
  headers that sort, toolbars (no customizing, no overflow menu), scrollers over the content, tab and split views, Auto Layout with stack views, grid views and layout guides, layers added to a view (no shadows).
- **Web pages:** `WKWebView` and the older `WebView`, with scripts both ways and the app's own schemes, painted by WebKitGTK (Linux) or by the Edge, Chrome, Brave, Opera or Chromium of the
  machine; Windows without any of them uses its WebView2.
- **JavaScriptCore:** the C interface and the Objective-C one (`JSContext`, `JSValue`, `JSExport`, blocks as functions), on QuickJS-ng: ES2023, no JIT, no inspector.
- **Core Image:** on the CPU, some thirty filters (color, blur, gradients, compositing, scaling, QR codes), affine transforms and contexts. No kernels of the app's own, no detectors
  (`CIDetector` finds nothing); colors are worked on in sRGB. A filter that is not there is said once and leaves the image as it was.
- **Swift modules:** the standard library, Concurrency, Observation, Synchronization, Regex and Foundation's formats (numbers, dates, lists, sizes, durations), Markdown and `AttributedString`.
- **When something is missing:** a C function that Scion lacks stops the program when it is called, with its name. A class or an Objective-C message of the system that it lacks
  is said once, `[scion] this program uses ..., which Scion does not have yet: it goes on without`, and answers nil, 0 or NO.
- **Networking:** BSD sockets (TCP and UDP, IPv4 and IPv6, Unix-domain on Linux), name resolution (`getaddrinfo`),
  non-blocking I/O with `poll`, `select`, kqueue (read, write and user events) and GCD read and write sources. HTTP
  and HTTPS with `URLSession` (data, upload and download tasks, completion handlers or a delegate), `NSURLConnection`
  and `NSData`/`NSString` URL loading, on the host's HTTP stack (WinHTTP on Windows, libcurl on Linux): its proxies,
  certificates and compression. Cookies (`NSHTTPCookieStorage`, kept between runs), redirects with the redirect
  delegate, and HTTP Basic authentication answered by the task's delegate or `NSURLCredentialStorage`.
- **Child processes:** `posix_spawn` (file actions, working directory, environment), `waitpid`, `kill`, `system`,
  `popen` and `NSTask` / Swift's `Process` (pipes, termination handler, readability handlers, `NSFileHandle`'s
  background reads and throwing methods). A macOS program runs in
  a new scion; anything else runs natively: on Linux any program, on Windows an `.exe`, where `/usr/bin/<name>` and
  the like find `<name>.exe` on the `PATH` and `/bin/sh -c` falls back to `cmd.exe` when there is no `sh.exe`.
  `/usr/bin/caffeinate` keeps the computer awake (`systemd-inhibit` on Linux, the power request API on Windows).
  `exec*` run the new program as a child and end with its status.
- **Foundation:** most of the everyday API: strings (Unicode), collections, run loops and timers, notifications,
  operation queues, JSON, property lists, keyed archiving, regular expressions, dates and calendars (time
  zones with their rules, the other calendars through ICU), URLs and file management, user defaults, bundles and localized strings, KVO,
  NSInvocation and forwarding, undo, XPC to the services in the app itself.
- **SwiftData:** `@Model` classes, relationships and their inverses, `#Predicate`, sorting, saving, autosave. The store is a file of
  Scion's own, rewritten on each save: right for thousands of objects; one made on a Mac is refused and left as it is. No CloudKit,
  `@Query`, custom migrations or model actors. **App Intents** load and are never run (there is no Shortcuts or Siri).
- **AppKit:** windows, views, controls (buttons, switches, sliders, segmented controls, text fields with a field editor and an
  `NSTextView` with styled text, undo, spelling and a layout manager of the app's own; caret, selection, copy and paste in both), menus and key equivalents, context menus, file dialogs, Auto Layout, stack views, view-based table views,
  status items and popovers, documents, compiled nibs, asset catalogs, images (PNG, JPEG, ICNS and more through WIC),
  CoreGraphics drawing, `MTKView`, `CVDisplayLink`; storyboards.
  The menu bar is a native one on Windows; on Linux Scion draws it at the top of each window, with its menus, submenus
  and context menus (pointer and keys), Metal windows included. HiDPI: per screen, on Windows from the system and on
  Linux from `SCION_SCALE` (X11 has no scale per screen of its own; else `GDK_SCALE` or `Xft.dpi` for all). Status items show in the notification
  area on Windows and in the tray on Linux desktops that have one (KDE, GNOME with the AppIndicator extension, XFCE...),
  as StatusNotifierItems on D-Bus; their menus go to the desktop as D-Bus menus (`com.canonical.dbusmenu`), drawn in
  its style and brought up to date (`menuNeedsUpdate:`) when they open.
  CoreBluetooth and IOBluetooth answer that there is no Bluetooth; WidgetKit's reloads do nothing.
- **The desktop around it:** an app opens once: a menu entry, a file or a link reaches the one that runs. Its URL schemes (`scion install` registers them), opening at login
  (`SMAppService`, `SMLoginItemSetEnabled`), global shortcuts (`RegisterEventHotKey`, on Windows and X11), light and dark with the system, files dropped on its
  windows, the clipboard with an app's own types, and notifications (UserNotifications; no action buttons or replies).
- **Accessibility:** AppKit and SwiftUI windows tell screen readers their texts, buttons, fields, sliders and lists, and can be operated by them (UI Automation on Windows,
  AT-SPI on Linux). Missing: menus Scion draws, `NSAccessibilityElement`, text by character on Windows.
- **OpenGL:** up to 3.3, shaders included, on the driver of your computer (`NSOpenGLContext`, CGL), and `NSOpenGLView` with the old fixed-function calls. One thread
  draws, contexts share nothing and the swap interval is not used. What a program draws outside an `NSOpenGLView` is read back on Linux to show it.
- **Terminals (Linux):** `openpty`, `forkpty`, `termios`, `/usr/bin/login` (the user is in already) and `SIGCHLD`. `/bin/zsh` is bash where there is no zsh.
- **Text:** attributed strings with runs of attributes (`NSAttributedString`, `CFAttributedString`), drawn and measured
  with their fonts, colors, underlines, backgrounds and paragraph styles (alignment, indents, spacing, line heights,
  wrapping and truncation). CoreText: fonts and descriptors, lines, runs, typesetters, framesetters and frames, and
  font files an app registers (`CTFontManagerRegisterFontsForURL`, `ATSApplicationFontsPath`). Fonts are the host's:
  a family the system has is used by its name, others get a look-alike. RTF and HTML are read and written as attributed strings (no tables or pictures).
- **Metal:** devices, queues, command buffers, compute and render pipelines, buffers, textures, samplers, depth/stencil,
  blits, argument buffers, function constants, indirect commands, heaps and fences, timestamps, visibility results,
  `CAMetalLayer`, parts of Metal 4 (`MTL4*`), MetalFX upscalers; shaders from `.metallib` files and from MSL source.
- **Swift:** the runtime and standard library (6.1), Concurrency, SwiftOnoneSupport (debug builds), Regex
  (`_StringProcessing`, `RegexBuilder`, regex literals), Observation
  (`@Observable`, which SwiftUI redraws for, with `@Bindable` and `@Environment(Model.self)`), the Darwin/ObjectiveC/
  Dispatch/CoreFoundation/CoreGraphics/Foundation overlays, Combine, and a SwiftUI that covers common views, stacks, lists, state and
  bindings, presentations, `MenuBarExtra` and `Settings`, navigation (`NavigationStack` with paths and
  `navigationDestination`, `NavigationLink`, `NavigationSplitView`, `NavigationView`, titles as the window's title) and
  grids (`Grid`, `GridRow`, `LazyVGrid`, `LazyHGrid`, lazy stacks), animations (`withAnimation`, `animation(_:value:)`,
  curves, springs, delays and repeats; frames, opacity, rotation and scale move between states) and transitions
  (opacity, move, slide, scale, offset, push, asymmetric, combined), an app's own layouts (`Layout`, `layoutValue`,
  `HStackLayout`, `VStackLayout`, `ZStackLayout`, `AnyLayout`) and toolbars (`ToolbarItem`, `ToolbarItemGroup` and
  plain views, gathered into one bar above the window's content), `PhaseAnimator`, keyframes (`KeyframeAnimator`,
  `KeyframeTimeline`, linear, cubic, spring and move keyframes), `Spring`, `UnitCurve`, the `Transition` protocol (the
  built-in transitions and an app's own, animated between their phases) and `CustomAnimation`; animatable shapes (an app's own
  `animatableData`, `trim(from:to:)`, `RoundedRectangle`'s corners) and an app's `Animatable` views and modifiers;
  form pieces (`GroupBox`, collapsible sections, lists with a set of selected rows, text field styles and formatters,
  `onSubmit`, `searchable`, `safeAreaInset`, `FocusState`, the two-value `onChange`, `StrokeShapeView`) and tables
  (`Table`, `TableColumn`, with a selection; clicking a column title does not sort yet), with Foundation's sort
  comparators, `FloatingPointFormatStyle`, `Date.ISO8601FormatStyle`, `URL(filePath:)`, `URLRequest`, key-path KVO,
  JSON5, attributes by key path, notifications as messages (`NotificationCenter.MainActorMessage`), `os.Logger`, `UniformTypeIdentifiers` (`UTType`) and `Symbols`; `Date.FormatStyle`, percent formats,
  interpolated `String(localized:)`, `Locale.Language`, CryptoKit (SHA-256, SHA-384 and SHA-512, HMAC, HKDF, AES-GCM, ChaCha20-Poly1305, Curve25519; no NIST curves) and
  Network (TCP and UDP, also with the types of macOS 26: `NetworkListener`, `NetworkConnection`; no TLS or Bonjour); `Transferable` (CoreTransferable); StoreKit, which answers that there is no store and nothing is for sale; Swift Charts (`Chart`, line, point and area marks over
  numbers, dates or categories, series, colors, symbols, the app's own axis marks and scale domains; no bar,
  rule or sector marks yet); desktop pieces (`HSplitView`, `DisclosureGroup`, `ViewThatFits`, `Stepper`,
  `FileDocument` with `fileExporter`, `Text(_:format:)`, `task(id:)`; linear gradients fill shapes (text and lines take their first color);
  `HSplitView` and `VSplitView` cannot be resized yet), `LabeledContentStyle` and `DisclosureGroupStyle` of the app's own, `TableRow` and sections in tables, `Tab`, `TimelineView`, `ContentUnavailableView`, `GestureState`, `position`, `zIndex` (recorded, not yet used for drawing order) and
  `rotation3DEffect` (seen face on); blur, brightness and shadows are accepted but not drawn. Context menus, `@FocusState`, `openWindow` and `dismiss` work;
  accessibility focus, move and exit commands, symbol variants and matched geometry are accepted but do nothing yet. Scion answers availability checks as macOS 14.6.
- **Location:** CoreLocation (`CLLocationManager`: authorization, one-shot and continuous updates, the distance filter;
  `CLLocation`), with the host's location: GeoClue on Linux, Windows' location service (when Settings > Privacy > Location lets
  desktop apps use it), or `SCION_LOCATION` (see [environment.md](environment.md)). Geocoding (`CLGeocoder`) is opt-in with `SCION_GEOCODER` and finds nothing without it; heading is reported as on a Mac without a compass. Not there yet: regions and visits.
- **Input and sound:** keyboard, mouse, XInput controllers with rumble (GameController, CoreHaptics), raw input
  (`GCKeyboard`, `GCMouse`), audio output (AudioUnit, AudioQueue), `NSSound` with WAV files (no AIFF, MP3 or AAC
  yet, nor the system's named sounds).

## Not there yet

These are the big gaps. Each is a good project for a contributor (see [roadmap.md](roadmap.md)).

- **Networking above sockets:** `Network.framework` has no TLS or Bonjour; `URLSession` keeps nothing in its cache and has no Digest/NTLM
  authentication or server-trust challenges, WebSocket or background sessions;
  credentials are not kept in a keychain. On Windows, GCD read and write sources fire for sockets only (a pipe or a
  file counts as always ready).
- **Child processes:** `fork` works on Linux, for a program that calls `exec` next. On Windows there is none, nor pseudo-terminals; a child gets descriptors 0-2 only, `kill` ends it without running its
  handlers, and processes cannot be stopped (`SIGSTOP`).
- **Text and fonts:** each run is drawn by the host's text renderer (GDI on Windows, FreeType on Linux), so there are no
  glyph outlines (`CTFontCreatePathForGlyph`), font features or vertical text, and lines are laid out left to right
  (no bidirectional reordering). A glyph is its character. No input methods. Spelling needs a dictionary: a language of Windows, or on Linux `libenchant-2-2` and `hunspell-en-us`, `hunspell-es`...
- **Graphics:** no OpenGL 4; CoreAnimation's layers are drawn where they end up, without animations or shadows; no text in PDF files.
- **Media:** no AVFoundation, video or audio input.
- **Services:** no iCloud, Keychain (its functions answer that nothing is stored), StoreKit or system XPC services (an app's own, in its `XPCServices`, do run: what crosses is what can be archived). App Intents never run.
- **Metal:** no ray tracing, mesh shaders or tile shaders; desktop GPUs are not tile-based, so imageblocks need
  emulation that does not exist yet. Programmable blending (a `[[color(n)]]` fragment input) works through Vulkan input
  attachments, ordered between draws but not between overlapping fragments of one draw.
- **Performance:** arm64 code is translated as it runs, so the first run of an arm64 program is the slowest; later runs
  reuse the translations kept on disk. x86_64 programs run natively and are faster: prefer the x86_64 half of a
  universal binary.
- **Code signing, sandboxing and hardened runtime** are ignored.

## When an app does not start

1. **Look at its log**: a right click on the app in Scion's window, **Show its log** (`%LOCALAPPDATA%\scion\logs` on Windows). Or run it from a console with `scion.exe`,
   not `scionw.exe`. Unimplemented imports, unknown
   Objective-C messages and crashes are reported there, crashes with a backtrace.
2. **List what is missing** before running anything: `python3 tests/missing_symbols.py "Some App.app" arm64` (on
   Linux, with `llvm-nm-18`) prints the functions the app and its frameworks import that Scion's libraries do not
   export, grouped by library. Zero means dyld can bind everything.
3. **One report:** `python3 scripts/trace-report.py -- bin/scion "Some App.app"` runs the app with the switches below and
   ranks the missing methods and imports ([porting-an-app.md](porting-an-app.md)).
   **Trace by hand:** `SCION_TRACE=1` logs loading, binding and every host call; `SCION_TRACE_MSG=1` logs the first send of
   each Objective-C selector to each class. `SCION_TOLERANT=1` turns unknown Objective-C messages into a log line and a
   zero result instead of an exception, to see how far the app gets.
4. **Metal:** `SCION_METAL_INFO=1` shows the GPU and shader compilation details; `SCION_METAL_VALIDATION=1` enables the
   Vulkan validation layer (if installed).
5. **Open an issue** with the app's name and version, where to get it, the architecture you ran, and the console output.
   The [app compatibility template](../.github/ISSUE_TEMPLATE/app_compatibility.yml) asks for exactly that.

All switches are listed in [environment.md](environment.md).
