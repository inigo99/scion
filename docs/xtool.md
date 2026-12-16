# Building a Mac app on Linux with xtool, and running it with Scion

[xtool](https://github.com/xtool-org/xtool) (MIT) is a cross-platform replacement for Xcode's build tools: on Linux
(and on Windows, through WSL) it builds SwiftPM packages and Xcode projects into apps. From 2.0 (in beta) it also
builds macOS apps. Together with Scion that closes the loop on a machine without a Mac: build a Mac app with xtool,
run it with Scion.

xtool builds against **Apple's SDK**, which it makes from an `Xcode.xip` that you download from Apple with your own
Apple ID, under Xcode's license. Scion itself never uses Apple's SDK (see [CONTRIBUTING.md](../CONTRIBUTING.md)), so
none of this runs in Scion's CI: it is something you try on your own machine, and the result is a report, not code.

## Steps

1. Install the Swift toolchain xtool asks for and xtool 2.0 (the `2.0.0-beta.1` AppImage or later) as its
   [Linux/Windows installation guide](https://xtool.sh/documentation/xtool/installation-linux) explains, and set it up
   with `xtool setup` and your `Xcode.xip`. (Logging in to Apple's developer services is only needed to sign and
   install iOS apps; you can skip it.)
2. Create a project and build it for macOS:

   ```sh
   xtool new Hello && cd Hello
   xtool dev build --triple arm64-apple-macosx      # or x86_64-apple-macosx
   ```

3. Run the app it built with Scion (for an arm64 build, `SCION_ARCH=arm64`; on an aarch64 Linux machine arm64 is
   the native architecture anyway):

   ```sh
   app=$(find . -name '*.app' -type d -newer Package.swift | head -1); echo "$app"
   SCION_ARCH=arm64 scion "$app"
   SCION_ARCH=arm64 SCION_TRACE=1 scion "$app" 2>&1 | grep -i 'unimplemented' | sort -u   # what Scion lacks for it
   ```

## What to expect

- Xcode's newest SDK compiles with a newer Swift than Scion's runtime (Swift 6.1). An app that targets the newest
  macOS may import runtime functions Scion does not have yet; a lower deployment target (`platforms: [.macOS(.v13)]`
  in `Package.swift`) asks for fewer.
- Asset catalogs, storyboards and app intents are not built by xtool on Linux yet; SwiftUI-only apps are the easiest.
- xtool does not sign Mac apps yet. Scion does not need a signature.

Whatever happens, please [report it](https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml) (with
"built with xtool" in the title): which xtool and Xcode versions, the triple, and the end of the output. Issue
[#87](https://github.com/inigo99/scion/issues/87) collects these reports.

## Later: building against Scion's own SDK

The [roadmap](roadmap.md) has the other direction: a Scion SDK that the open-source Swift toolchain can build against
(`swift build --swift-sdk scion`), so Mac apps can be built for Scion with no Apple SDK at all. xtool shows how to
package such an SDK, and [OpenAppleMacros](https://github.com/xtool-org/OpenAppleMacros) (MIT, clean-room) has the
macros of Apple's frameworks (SwiftUI's `@State` and `@Entry`, for example) that it would need.
