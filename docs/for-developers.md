# For developers: reach Windows and Linux with a Swift app

Scion is not only for running apps you already have. If you write Swift for the Mac, it gives you a way to **build and
test your app on Linux and Windows machines, with no Mac in the loop**, and to hand it to people who do not have one.

## What you get

- **Build on Linux.** The [Swift SDK](swift-sdk.md) lets the open-source Swift 6.1.3 toolchain compile a SwiftPM package
  against Scion's Foundation, AppKit, SwiftUI, Combine and the rest. No Xcode, no Apple SDK, no macOS. The result is a
  normal Mach-O program (x86_64 or arm64).
- **Run it where you built it.** `scion .build/.../MyApp` opens it as a window of your desktop, on Linux (x86_64 and
  ARM) and on Windows. Your CI can build it and check that the window opens, as with
  [`examples/hello-swiftui`](../examples/hello-swiftui).
- **Package it.** `scion bundle` wraps the executable in an `App.app` with an icon and `Info.plist`, and `scion install`
  adds it to the application menu with its icon and file types.
- **Compile errors, not crashes.** The SDK has what Scion implements and no more, so an API Scion lacks fails at build
  time, and you can see what to avoid, or what to contribute.

## The shortest path

```sh
swift sdk install scion-<version>-sdk.artifactbundle.zip      # from the Releases page
cd examples/hello-swiftui
swift build --swift-sdk x86_64-apple-macosx14.0 --disable-get-task-allow-entitlement
scion .build/x86_64-apple-macosx/debug/Hello
scion bundle .build/x86_64-apple-macosx/debug/Hello --icon icon.png --id com.example.hello -o dist
```

Details, flags and the macros that work (`#Preview`, `@Entry`, `@Observable`...) are in [swift-sdk.md](swift-sdk.md).

## In your CI, without a Mac runner

The repository is a GitHub Action. It puts `scion` on the PATH of a Linux or Windows job, and with `app` it opens your app and fails if it stops or shows no window:

```yaml
jobs:
  opens:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
      - uses: inigo99/scion@main        # or a release: inigo99/scion@v0.7.0
        with:
          app: dist/MyApp.zip           # an .app, a .dmg, a .zip, a .pkg or a program
          screenshot: window.png        # Linux
      - run: scion path/to/a-mac-tool --version
```

A command-line program needs only its name. This job builds one for both kinds of Mac on Linux and runs both; for Rust it uses
[cargo-zigbuild](https://github.com/rust-cross/cargo-zigbuild), which links Mac programs without Apple's SDK as long as they need no framework:

```yaml
jobs:
  mac:
    runs-on: ubuntu-24.04
    strategy: { matrix: { arch: [amd64, arm64] } }
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-go@v7
      - run: GOOS=darwin GOARCH=${{ matrix.arch }} go build -o mytool .
      # Rust: rustup target add aarch64-apple-darwin; pip install cargo-zigbuild ziglang; cargo zigbuild --release --target aarch64-apple-darwin
      - uses: inigo99/scion@v0.7.0
      - run: |
          scion ./mytool --version
          scion ./mytool some/input > out.txt && diff out.txt expected.txt
```

What it finds: a program that does not start, a wrong build tag, a missing file, a different answer on the Mac's side of an `#if`. What it does not: anything that depends on
a real Mac, such as signing, notarization, the Keychain, and, for now, HTTPS from a Go program (Scion has no trust store for it yet, so the connection is refused).

It is a quick check that a build opens, not a replacement for testing on macOS: an app can work here and fail there, and the other way round.

## What to keep in mind

- Your users still need Scion to run the app: it is a macOS program, not a native Linux or Windows one. Scion's
  [FAQ](faq.md) says what that means, and [compatibility.md](compatibility.md) what is and is not there yet.
- Scion is young. A SwiftUI app of ordinary size may hit a missing modifier; that is a small, well-defined thing to add
  ([Making an app work](porting-an-app.md)), and your app is then a test case that keeps it working.
- If you do have Xcode's SDK, [xtool](xtool.md) builds against Apple's real SDK and Scion runs that too.

Tried it? [Tell us how it went](https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml).
