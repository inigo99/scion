# Environment variables

Scion reads these from the environment of `scion.exe`. On Windows: `set SCION_TRACE=1` (cmd) or
`$env:SCION_TRACE = '1'` (PowerShell) before running it. The program being run sees the rest of the environment as its
own (`HOME` points to your user profile).

## Running

| Variable | Effect |
|---|---|
| `SCION_LIBRARY_SHOT=<file.bmp>` | `scion library` draws its window once, saves it as a BMP and exits (the tests, screenshots); `SCION_LIBRARY_SIZE=800x500` gives its size, `SCION_SCALE=2` the scale. |
| `SCION_APPEARANCE=light\|dark` | The appearance apps see, instead of the system's. |
| `SCION_GLASS=1\|0` | The glass look (buttons, bars and side panels like those of macOS 26) for this run, whatever Settings and the app's menu in Scion's window say. Those are kept in the file `glass` of [the configuration folder](shims.md). |
| `SCION_WEB_BROWSER=NAME` | The browser that paints the web pages of apps: a program in the `PATH`, or its whole path, or `webview2` on Windows. Without it: on Windows Edge, Chrome, Brave, Opera or Chromium, the first there is, and else the WebView2 of the system; on Linux WebKitGTK, and Chromium or Chrome where there is none. `SCION_WEB_LOG=1` writes what Scion and that browser say to each other. |
| `SCION_MACOS=26.0` | The version of macOS that apps are told, instead of 14.6: those that ask before they use what is new (glass, for one) do. What Scion does not have yet of it makes them fail. For one app only, an `env SCION_MACOS=26.0` line in [its profile](shims.md). |
| `SCION_UPDATE_TEST=http://127.0.0.1:PORT` | Tests: `scion update` asks that server instead of GitHub (`tests/update.py`). |
| `SCION_NO_PORTAL=1` | Linux: do not use the desktop's portals: dialogs are zenity's, and apps are light. |
| `SCION_NO_A11Y=1` | Linux: tell screen readers nothing. |
| `SCION_LANG=es\|en` | The language of the messages and the library window. English by default; Spanish when Windows' display language or the Linux locale (`LC_ALL`, `LC_MESSAGES`, `LANG`) is. |
| `SCION_ARCH=arm64` | Run the arm64 (Apple Silicon) slice of a universal binary instead of x86_64. `x86_64` forces the other one. |
| `SCION_SCALE=<list>` | Linux: the screens' scale for HiDPI, a comma-separated list: a number is every screen's (`2`, `1.5`...), `name=n` one screen's, named as RandR names it (`DP-1=2,HDMI-1=1`, what `xrandr --listmonitors` shows), as SDL does, or by its index (`0=2`). Without a number, the other screens take `GDK_SCALE` or the X server's `Xft.dpi`. A window moved to a screen of another scale keeps its size in points. |
| `SCION_AUDIO_NULL=1` | No sound device: audio output goes to a silent sink paced like a real one. |
| `SCION_GEOCODER=nominatim\|<URL>` | Lets CoreLocation's `CLGeocoder` answer: `nominatim` asks the public OpenStreetMap server (https://nominatim.openstreetmap.org, with its [usage policy](https://operations.osmfoundation.org/policies/nominatim/): at most one request a second, which Scion keeps), a URL asks a Nominatim-compatible server of your own. The address or place an app looks up is sent there. Unset or `off`: every lookup ends with "no result" and nothing is sent. |
| `SCION_LOCATION=<lat>,<lon>[,<accuracy m>[,<altitude m>]]` | The location CoreLocation reports, instead of the host's location service (GeoClue on Linux, the Geolocator on Windows). `off`: no location (apps are denied). |
| `SCION_JIT_MB=<n>` | Size of each arm64 thread's translated-code cache in MB (dynarmic's default is 128; when it fills, code is translated again). |
| `SCION_JIT_CACHE=0` | arm64 threads compile all their code themselves instead of copying what another thread, or an earlier run of the same program, has already compiled. `nodisk`: share between threads but keep nothing on disk (`%LOCALAPPDATA%\scion\jit`, `~/.cache/scion/jit`; deleting it is always safe). `stats`: print the cache's counters at exit. `verify`: compile anyway and report on stderr any difference from the copy (testing). `selftest`: run every block from a relocated copy (testing). |

## Diagnosing apps

| Variable | Effect |
|---|---|
| `SCION_TRACE=1` | Log image loading, binding and every host call to stderr. Verbose. |
| `SCION_SHIMS=<file>[\|<file>]` | Files of `shim -[Class selector] = value` lines: what an Objective-C message nothing implements returns ([shims.md](shims.md)). Scion sets it from your `shims.conf` and the app's profile; setting it yourself adds files. |
| `SCION_PLUGINS=<lib>[\|<lib>]` | Mach-O libraries loaded before the program, to add classes and methods ([plugins.md](plugins.md)). |
| `SCION_CONFIG_DIR=<dir>` | Where `shims.conf` and `profiles/` are read from (default `%APPDATA%\scion`, `~/.config/scion`). |
| `SCION_TRACE_MSG=1` | Log the first time each Objective-C selector is sent to each class, and whether it was found. `2`: every message, which is slow. |
| `SCION_TOLERANT=1` | An unrecognized Objective-C message logs `[tolerant]` and returns 0 instead of raising, to see how far an app gets without the missing methods. |
| `SCION_SWIFTUI_TRACE=1` | Log every SwiftUI view the engine resolves (path and type). |
| `SCION_SWIFTUI_DUMP=1` | Print each SwiftUI host's node tree after its first layout; `=2` after every update. |

## Metal

| Variable | Effect |
|---|---|
| `SCION_METAL_INFO=1` | Show the Vulkan device, its memory types, presentation details and MSL compiler errors. |
| `SCION_METAL_VALIDATION=1` | Enable the Vulkan validation layer (it must be installed, e.g. with the Vulkan SDK). |
| `SCION_METAL_TRACE=1` | Log every Metal call that crosses into the host. |
| `SCION_METAL_NOCOPY=0` | Always copy `newBufferWithBytesNoCopy` buffers instead of importing the app's memory (for comparisons). |
| `SCION_MSL_NOCACHE=1` | Do not use the on-disk cache of compiled MSL. |
| `SCION_AIR_NOCACHE=1` | Do not use the on-disk cache of AIR → SPIR-V translations (`~/.cache/scion/air2spv`, `%LOCALAPPDATA%\scion\air2spv`). With `SCION_METAL_INFO=1` each hit and miss is reported. |
| `SCION_MSL_DUMP=1` | Print the MSL source and the LLVM IR it compiles to. |
| `AIR2SPV_DUMP=1` | Print each shader function's LLVM IR as the AIR → SPIR-V translator sees it. |
| `AIR2SPV_SPV=<dir>` | Write every translated SPIR-V module to `<dir>` (for `spirv-val` and `spirv-dis`). |

## Performance

| Variable | Effect |
|---|---|
| `SCION_PROF=1` | Host profiler: every millisecond, samples where busy guest threads are (translated code, Scion's libraries, the host, Windows DLLs) and prints a breakdown every 60 s and at exit. |
| `SCION_SAMPLE=<ms>[,<s>]` | arm64 guests: a histogram of guest program counters, sampled every `<ms>` ms (and printed every `<s>` s). |
| `SCION_THREAD_DUMP=<s>` | Every `<s>` seconds, where each guest thread is (pc, return address, frame chain by image and offset), with slow memory accesses and newly translated instructions per second. On Linux: arm64 guests, without the per-second counters. |
| `SCION_EXCLUSIVE_MONITOR=1` | arm64: exclusives and atomics through dynarmic's global monitor (a lock and every processor's reservation) instead of a host compare-and-swap; slower, for debugging lock-free code that depends on ABA being noticed. |
| `SCION_NOFASTMEM=1` | arm64: route every memory access through callbacks instead of direct access (slow; for debugging the JIT). |
| `SCION_OPT=<hex>` | arm64: dynarmic's optimization flags, as a hexadecimal mask (for debugging the JIT). |

## Tests

These are used by the test suite and by anyone checking a GUI app without clicking it.

| Variable | Effect |
|---|---|
| `SCION_TEST_GUI=<s>` | After `<s>` seconds, print `APP OK:` with the visible windows (titles), open documents and status icons, and quit. |
| `SCION_TEST_CLICK=<s>` | After `<s>` seconds, left-click the app's first status item (its popover then counts as a window). |
| `SCION_TEST_FRAMES=1` | With `SCION_TEST_GUI`, also print each window's frame and content frame. |
