# Building Scion

Scion is cross-compiled on **Linux** (Ubuntu 24.04 is what the scripts are written for; other distributions work with
the same packages). Windows-only developers can use WSL2. The build never needs a Mac, Xcode or an Apple SDK: the guest
libraries are compiled with clang against the headers in `sdk/`.

There are three layers, from quick to slow:

| Layer | What it produces | Time | Needs |
|---|---|---|---|
| **Core** | `scion.exe`, `scionw.exe`, the C/Objective-C libraries in `bin/lib` | minutes | clang, lld, MinGW-w64, dynarmic |
| **Metal host** | `scion-metal.dll`, `scion-msl.dll` | hours (once) | LLVM/Clang 20 built for MinGW |
| **Swift** | `libswiftCore` and friends, Combine, SwiftUI in `bin/lib` | an hour or more | a Swift 6.1.3 toolchain for Linux |

Most changes only touch the core. If you work on the core, you can take `scion-metal.dll`, `scion-msl.dll` and the
Swift libraries from a release and drop them into `bin/`.

## 1. Packages

```sh
sudo apt install clang-18 lld-18 llvm-18 clang-20 llvm-20 mingw-w64 cmake ninja-build git python3 libboost-dev
# to run the tests (docs/testing.md); golang is optional
sudo apt install wine64 xvfb mesa-vulkan-drivers golang
# for the native Linux host (bin/scion)
sudo apt install libsdl2-dev libfreetype-dev libfontconfig-dev libpng-dev libjpeg-turbo8-dev libcurl4-openssl-dev
```

The host also needs Rust (cargo) for `scion-readers` (`src/readers`), the readers of the files an app brings (Mach-O, Info.plist, .icns):
`scripts/rust-targets.sh x86_64-pc-windows-gnu` installs rustup if it is missing and the Windows target's standard
library (add `aarch64-linux-android` for the Android build). `cargo test --manifest-path src/readers/Cargo.toml` runs its
unit tests.

`clang` and `clang++` must be clang 18 or newer. The scripts call versioned LLVM tools (`ld64.lld-18`, `llvm-lipo-18`,
`llvm-ar-18`, and `clang-20` for the Swift and test-shader parts), which is why both LLVM versions are listed.

## 2. Dependencies

```sh
scripts/fetch-deps.sh          # dynarmic, LLVM's libc++/libc++abi/libunwind, Indium -> deps/
scripts/build-dynarmic.sh      # dynarmic for Windows x64 -> deps/dynarmic/build-win
scripts/build-dynarmic.sh --linux   # and for the native Linux host (bin/scion) -> deps/dynarmic/build-linux
```

Every dependency is cloned from its upstream repository at a pinned revision, and Scion's patches (`patches/`) are
applied. Set `DEPS` to keep them somewhere else (all scripts honor it).

## 3. Core

```sh
src/build.sh                   # -> bin/scion.exe, bin/scionw.exe, bin/lib/*.dylib, bin/scion (native Linux host);
                               #    JOBS=n compilers at a time (default: the number of CPUs)
```

This compiles the host with MinGW-w64 (static, no runtime DLLs to ship; `scion-readers` is a `no_std` static library
that needs nothing else) and each guest library twice, for
`x86_64-apple-macos11` and `arm64-apple-macos11`, then links them into universal dylibs with `ld64.lld`.

**On an ARM (aarch64) Linux machine** only the host is built: the guest libraries are the same Mach-O files on any
host, so take `bin/lib` from an x86_64 build (or a release). There dynarmic uses its arm64 backend, and the host runs
arm64 programs only (an Intel-only program needs an x86_64 machine):

```sh
DYNARMIC_ONLY=1 scripts/fetch-deps.sh
scripts/build-dynarmic.sh --linux
HOST_ONLY=1 src/build.sh        # -> bin/scion for this machine
```

**For Android (arm64)** the same host builds with the Android NDK, on an x86_64 Linux machine, into one static
executable that runs command-line arm64 programs (no windows, HTTP or Metal yet; it also runs on any ARM Linux):

```sh
DYNARMIC_ONLY=1 scripts/fetch-deps.sh
scripts/build-dynarmic.sh --android "$ANDROID_NDK_HOME"     # -> deps/dynarmic/build-android
cd src && ANDROID="$ANDROID_NDK_HOME" sh build.sh          # -> bin/scion-android
```

Copy it with `bin/lib` to the device (for example to `/data/local/tmp` with `adb push`) and run it from `adb shell`.

## 4. Metal host (optional)

```sh
scripts/fetch-deps.sh --metal  # also LLVM 20.1.2 and the Vulkan headers
scripts/build-llvm-mingw.sh    # static LLVM + Clang 20 for MinGW -> deps/llvm20/build-win (slow)
src/build_metal.sh             # -> bin/scion-metal.dll, bin/scion-msl.dll
```

For the native Linux host, `scion-metal.so` builds in minutes against the system's LLVM 20 and Vulkan headers (no
LLVM build of your own). The MSL compiler, `scion-msl.so`, links the patched Clang libraries, built against that same
LLVM (about 20 minutes on two cores):

```sh
sudo apt install llvm-20-dev libvulkan-dev libzstd-dev
scripts/fetch-deps.sh --metal   # Indium, and the LLVM/Clang 20.1.2 sources with patches/clang-msl.patch
scripts/build-clang-linux.sh    # the patched Clang libraries -> deps/llvm20/build-linux
src/build_metal.sh --linux      # -> bin/scion-metal.so, bin/scion-msl.so
```

The same commands build them on an ARM (aarch64) Linux machine, for its host.

## 5. Swift (optional)

The Swift runtime is built from Apple's open-source Swift 6.1.3 with Swift's own compiler, targeting macOS 14 and
linking against Scion's libraries.

1. Download the Swift 6.1.3 toolchain for your Linux distribution from [swift.org](https://www.swift.org/install/linux/)
   and unpack it. The scripts expect the layout of Ubuntu's `swiftlang` package (`$SWIFT_TC/libexec/swift/bin/swiftc`),
   so point `SWIFT_TC` at a folder that links to the toolchain's `usr`:

   ```sh
   mkdir -p ~/swift-tc/libexec && ln -s ~/swift-6.1.3-RELEASE-ubuntu24.04/usr ~/swift-tc/libexec/swift
   export SWIFT_TC=~/swift-tc
   ```

2. `scripts/fetch-deps.sh --swift` (the Swift sources).
3. Build, in this order:

```sh
src/build_swift.sh             # libswiftCore -> out/swift/<arch>, bin/lib
src/build_swift_overlays.sh    # Darwin, ObjectiveC, Dispatch, CoreFoundation, CoreGraphics, Foundation overlays
src/build_swift_concurrency.sh # _Concurrency
src/build_swift_extra.sh       # SwiftOnoneSupport (unoptimized builds), Observation (@Observable) and Regex
FOUNDATION_ONLY=1 src/build_swift_overlays.sh   # Foundation again, now with its async APIs (URLSession.data(for:)...)
src/build_swiftui.sh           # Scion's Combine, Symbols, UniformTypeIdentifiers, SwiftUI (uses Symbols and UniformTypeIdentifiers), Charts, CryptoKit, WidgetKit, SwiftData and AppIntents
```

Intermediate files go to `out/swift-build`.

To change only SwiftUI, SwiftData or Foundation's Swift side, the runtime need not be built: the SDK of the latest release has it, and
a change then compiles in a minute. With `swift-6.1.3` unpacked, `SWIFT_TC` set and `scripts/fetch-deps.sh --swift` run:

```sh
unzip scion-VERSION-sdk.artifactbundle.zip -d /tmp/sdk && S=/tmp/sdk/scion-sdk.artifactbundle/scion
mkdir -p out/swift out/swift-build/sdklib out/swift-build/overlays sdk/darwin/usr/lib
for a in x86_64 arm64; do cp -rL $S/swift-$a out/swift/$a; done
cp -rL $S/res out/swift-build/overlays/res; cp -rL $S/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/lib/swift sdk/darwin/usr/lib/
for l in libSystem:libSystem.B libobjc:libobjc.A libc++:libc++.1 libFoundation:Foundation libAppKit:AppKit; do ln -sf $PWD/bin/lib/${l#*:}.dylib out/swift-build/sdklib/${l%%:*}.dylib; done
src/build_swift_overlays.sh && src/build_swiftui.sh      # or ONLY=SwiftUI ARCHS=x86_64 src/build_swiftui.sh
```

> **Note.** The Metal-host and Swift scripts were moved to this layout when the project was published and have not yet
> been run end to end on a clean machine with it. The same goes for the workflows that run them on GitHub
> (`.github/workflows/heavy.yml`, by hand, and `release.yml`, on a `v*` tag): they are experimental. If a step fails,
> please open an issue with the log. A release takes the Metal DLLs and the Swift libraries from the latest successful
> `heavy.yml` run on `main` (run it first: the release fails if the Swift or Metal sources changed since). `release.yml` can
> also be run by hand for an existing tag: it builds that tag and adds the files to its release, keeping a release made
> on GitHub's site with its title and notes. `.github/workflows/swift.yml` runs steps 1 and 2 of this section when it is
> started by hand, keeps the runtime and overlays in GitHub's cache and rebuilds only Combine and SwiftUI on top of them; its
> artifact (`scion-swift-test`) has the built `SwiftUI.dylib`, `Combine.dylib` and the Swift test programs.

> `.github/workflows/demo.yml` records the README's demo (`scripts/demo.sh`: real apps and a Metal window on the Linux
> host, in a virtual X display) with the latest CI build of main. Run by hand on a branch
> (`gh workflow run demo.yml --ref BRANCH`), it commits the GIF, the MP4 and a screenshot to it (`docs/images/`). After a release, `packaging/README.md` says how to update the
> Scoop, winget and AUR packages.

> `scripts/swift-sdk.sh` packs the built Swift libraries as a Swift SDK (`out/scion-sdk.artifactbundle.zip`,
> [swift-sdk.md](swift-sdk.md)); `swift.yml` builds `examples/hello-swiftui` with it, and `heavy.yml` keeps it for the
> release.

## Release layout

A release zip is just `bin/`:

```
scion.exe  scionw.exe  scion-metal.dll  scion-msl.dll
lib/       AppKit.dylib  Foundation.dylib  libSystem.B.dylib  ...  libswiftCore.dylib  SwiftUI.dylib  ...
```

plus `README.md`, `CHANGELOG.md`, `LICENSE`, `THIRD_PARTY_NOTICES.md` and `licenses/`. `scion.exe` finds `lib/` next to
itself. `scripts/package.sh 0.1.0` builds `out/scion-0.1.0-windows-x64.zip` from `bin/`, and
`scripts/package.sh 0.1.0 --linux` builds `out/scion-0.1.0-linux-<arch>.tar.xz` for the machine it runs on, x86_64 or
aarch64 (`scion`, `scion-metal.so`, `scion-msl.so` and the same `lib/`). A release tag builds all three: the aarch64
tarball on an ARM runner, with the guest libraries of the x86_64 build.
`scripts/appimage.sh 0.1.0` packages the same files as `out/scion-0.1.0-<arch>.AppImage`, with the libraries they load
from the system (not glibc or the Vulkan driver). It uses linuxdeploy 1-alpha-20251107-1 (`LINUXDEPLOY=path`, or it
downloads that release to `out/` and checks its SHA-256). CI builds both AppImages and runs a test program with each;
releases add them.
`scripts/deb-rpm.sh 0.1.0` makes `out/scion_0.1.0_<amd64|arm64>.deb` and `out/scion-0.1.0-1.<arch>.rpm` instead: the files go to
`/usr/lib/scion` with `/usr/bin/scion` linked to the host, and the libraries it loads from the system are dependencies of the
package (the .deb's are those of the distribution that builds it, Ubuntu 24.04 in CI; the .rpm's are sonames, so it fits any RPM
distribution). It needs `dpkg-deb` and `dpkg-shlibdeps` for the .deb and `rpmbuild` for the .rpm. CI installs the .deb with `apt`
and runs a test program with it.
