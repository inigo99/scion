# Building Mac apps on Linux with Scion's Swift SDK

Scion's Swift SDK lets the open-source Swift toolchain for Linux build Mac apps: SwiftPM compiles your package
against Scion's own Foundation, AppKit, SwiftUI, Combine and the rest, and the result is a normal Mach-O program that
Scion runs, on the same machine. No Mac and no Apple SDK are involved anywhere.

## What you need

- **Swift 6.1.3** for Linux, from [swift.org](https://www.swift.org/install/linux/). Scion's Swift runtime is that
  version, so the SDK works with that compiler.
- **LLVM's lld and llvm-libtool-darwin**, 18 or newer (`sudo apt install lld llvm` on Debian and Ubuntu): the SDK
  links with them, whatever version suffix your distribution gives them.
- **Scion's SDK**: `scion-<version>-sdk.artifactbundle.zip` from [Releases](https://github.com/inigo99/scion/releases) (from the version after
  0.3.0), or built from source with `scripts/swift-sdk.sh` after the Swift libraries ([building.md](building.md)).

```sh
swift sdk install scion-<version>-sdk.artifactbundle.zip
swift sdk list            # scion
```

## Build and run

The SDK has two target triples, `x86_64-apple-macosx14.0` and `arm64-apple-macosx14.0`. Any SwiftPM package with an
executable target works; [`examples/hello-swiftui`](../examples/hello-swiftui) is a small SwiftUI app to start from:

```sh
cd examples/hello-swiftui
swift build --swift-sdk x86_64-apple-macosx14.0 --disable-get-task-allow-entitlement
scion .build/x86_64-apple-macosx/debug/Hello
```

`--disable-get-task-allow-entitlement` skips the signature SwiftPM gives debug builds for the debugger, which needs
Apple's `codesign`; Scion does not check signatures. On an ARM machine, build for `arm64-apple-macosx14.0` instead and it runs natively. CI builds the example for both
architectures and checks that its window opens (`.github/workflows/swift.yml`).

## What works, and what does not yet

- The SDK has what Scion implements, no more: an API Scion lacks is a compile error rather than a crash at run time.
  [compatibility.md](compatibility.md) lists what is there.
- Packages that depend on other packages work as usual, as long as those build for macOS against Scion's libraries.
- **Macros of Apple's frameworks**: `#Preview` (it compiles to nothing: Scion has no canvas), `@Previewable` and
  `@Entry` on `EnvironmentValues` work, through [OpenAppleMacros](https://github.com/xtool-org/OpenAppleMacros) (MIT,
  clean-room), which the SDK runs as its plugin server. The SDK's server is built for x86_64 Linux; on an ARM Linux
  machine, build it there with `scripts/build-macros.sh` and the SDK with `scripts/swift-sdk.sh`. `@Entry` on
  `Transaction`, `ContainerValues` and `FocusedValues`, and `@Animatable`, need types Scion does not have yet.
- The `Observation` module (`@Observable`) and `_StringProcessing` (Swift's `Regex`) are not built for Scion yet;
  `ObservableObject` and `@Published` (Combine) work.
- Debug builds are optimized too (`-O`): Swift's `SwiftOnoneSupport` module, which `-Onone` needs, is not built for
  Scion yet.
- SwiftPM builds an executable, not an `.app` bundle. Scion runs it as it is; to give it an icon or add it to your
  menus with `scion install`, put it in an `.app` (`Hello.app/Contents/MacOS/Hello` and an `Info.plist`).

If you build something with it, [tell us how it went](https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml).

## With Apple's SDK instead

If you have Xcode, [xtool](xtool.md) builds Mac apps on Linux against Apple's real SDK, and Scion runs those too.
