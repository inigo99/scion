# Frequently asked questions

Short answers, with links to where each one is explained. Scion's authors are not lawyers: nothing here is legal advice.

## Is this legal?

Scion is a compatibility layer, like [Wine](https://www.winehq.org/) (Windows apps on Linux) and
[Darling](https://www.darlinghq.org/) (macOS programs on Linux). It reimplements the interfaces macOS
programs call, so those programs can run somewhere else. It does not contain, ship or need macOS.

What keeps it that way:

- **Nothing from Apple's closed-source software is in the repository or in a release.** The only Apple material is code
  Apple publishes as open source, under its open licenses (mostly headers, under the APSL), listed in
  [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).
- **The clean-room rule.** Contributions are written from public information (Apple's documentation, books, the
  behavior of a program you run), never from the disassembly of Apple's closed-source code. The full rule is in
  [CONTRIBUTING.md](../CONTRIBUTING.md#the-clean-room-rule); a pull request that breaks it is not accepted.
- **No Apple SDK, no macOS install.** The libraries are built with open-source clang against headers in `sdk/`, and the
  [Swift SDK](swift-sdk.md) builds Mac apps without Xcode.
- **Scion does not hand out other people's software.** The apps you run are yours, under their own licenses. Scion does
  not redistribute them: **Get apps** downloads open-source apps from their authors' own releases when you ask, and so does the test suite.

Two things stay with you: the license of each program you run, and the laws where you live. Apple's trademarks are used
only to say what Scion is compatible with (see the disclaimer in the [README](../README.md#disclaimer)).

## Do I need a Mac, Xcode or macOS?

No. Not to run apps, not to build Scion, not to build Mac apps with the Swift SDK.

## Which apps run?

A growing, short list: [look yours up](https://inigo99.github.io/scion/apps.html), or read [compatibility.md](compatibility.md#known-to-work). Most apps still stop at something Scion does
not have yet, usually one missing method or function. Expect Scion in the state Wine was in its first years: it grows
app by app, and each fix helps the next app.

Not supported, and not planned:

- **Apple's own apps** (Safari, Xcode, Photos...) and anything that needs Apple's services (iCloud, Keychain,
  StoreKit, Find My): they need Apple's servers or a real Apple device's identity.
- **Mac App Store builds.** Apple encrypts them and Scion does not decrypt them. Use a build from the developer's
  website, or build the app yourself.
- **iOS and iPadOS apps.** Scion targets macOS apps.

## Is it a virtual machine or an emulator?

Neither, mostly. Scion loads the app's Mach-O file into a normal Windows or Linux process and links it against its own
macOS libraries. Intel (x86_64) programs run natively on the CPU. Apple Silicon (arm64) programs are translated to x86_64
as they run, with [dynarmic](https://github.com/azahar-emu/dynarmic), on x86_64 machines; on arm64 Linux they run natively. What
the program asks of the system (windows, GPU, files, audio) goes through one table of host calls
([architecture.md](architecture.md)).

## How is it different from WSM, Darling, Wine or XNULinux?

[A comparison table is in the README](../README.md#scion-wsm-darling-and-xnulinux). In one line each: WSM (Windows Subsystem for macOS) runs macOS itself in a virtual
machine and shows its windows on Windows, so it runs many more apps and needs macOS, about 20 GB and a long first setup; Darling runs macOS's open-source userland with
its own kernel server, on Linux, and at the end of 2026 it opens more apps than Scion (Steam, VLC, games); XNULinux runs Apple's own kernel and needs your macOS installation; Scion implements its own AppKit, SwiftUI and Metal, so
apps become windows of your desktop, on Windows and Linux. Wine is the model for the way Scion grows, not an alternative: it runs Windows programs. (Scion's test suite
runs on Wine too, for the Windows build.)

## How fast is it?

Most apps open in well under a second, and one at rest uses next to no processor. x86_64 programs run at native CPU speed, and the cost is in what Scion implements itself (its Objective-C runtime,
Foundation and GCD); arm64 programs are around 2 to 3 times slower than native for plain CPU work, and the first run is
the slowest because translations are kept on disk for the next one. Numbers and how to measure them are in
[performance.md](performance.md). Metal runs on Vulkan, so a GPU with Vulkan 1.3 is needed for Metal apps.

## Is it safe to run apps with it?

Scion is **not a sandbox**: an app runs with your user's rights, as a native program would, and code signing and
the hardened runtime are ignored. Run only what you would trust as a normal Linux or Windows program. The
[Flatpak build](../packaging/README.md) does add a sandbox of its own (your home folder, network, GPU and sound; nothing
else). See [SECURITY.md](../SECURITY.md) for reporting a vulnerability and for how to check that a download is genuine.

## Why does Windows warn about the installer?

Because it is not signed: a certificate costs money or asks for a project with more history, so Windows says that it does not know the publisher. Compare the file's
SHA-256 with the one in the release ([how](../SECURITY.md#checking-a-download)), and choose **More info** > **Run anyway**.

## An app's shortcut does nothing on Windows

Command is the Windows key in global shortcuts, and other programs use many of those. When one has the app's shortcut, Scion takes Ctrl+Alt in place of the Windows
key (Win+Shift+C becomes Ctrl+Alt+Shift+C) and says so in a box the first time. If that one is taken as well, choose another in the app's settings.

## How are my Mac apps updated?

**Updates** lists the new versions of the apps in Scion's window, and you tick the ones you want. An app carries the address where its author announces them
(Sparkle's appcast, what most apps outside the App Store use); for a few without it Scion knows their GitHub repository. The rest are named as apps that do not say.
What arrives is checked with the author's signature or GitHub's SHA-256. When there is neither, Scion says so and does not tick the app for you.

A new version may ask for something that Scion does not have yet. The one you had is kept: a right click on the app, **Go back to...**

## I closed the app's window. Is it still running?

Often, as on a Mac: many apps go on without a window, and the ones that live by the clock never had one. Windows hides new icons there: look behind the **^** next to
the clock. Opening the app again shows its window, or says that it is running. **Quit** in the app's own menu ends it.

## Does it send anything anywhere?

No telemetry, no analytics, no account. Keys and windows of other programs are seen only by an app you allow. **Get apps** downloads the app you press, from its author. The other two network features are both off by default or user-triggered:
**Updates** (`scion update`) asks GitHub for the newest release when you press it, and the authors' own addresses for new versions of your apps, and
downloads only what you choose; CoreLocation's
geocoding asks a server only if you set `SCION_GEOCODER` ([environment.md](environment.md)). The apps you run may of course use the network as they
please.

## Why Windows and Linux, and not macOS?

Macs already run macOS apps. Scion is for people who do not have one, or who want one app from the Mac world on their
own machine. Windows came first; Linux (x86_64 and ARM) has its own native host with no Wine.

## Was it written with AI?

It was developed with the help of Claude Code. The [clean-room rule](../CONTRIBUTING.md#the-clean-room-rule) is the same whoever types, and the
[test suite](testing.md) runs on Windows and Linux for every change.

## Can I build iPhone or Mac apps without a Mac?

Mac apps, yes: with Scion's [Swift SDK](swift-sdk.md), and no Apple SDK, or with [xtool](xtool.md). For the iPhone, [xtool](https://github.com/xtool-org/xtool) builds, signs
and installs apps from Linux or Windows (WSL), with your Apple ID and the SDK in your own copy of Xcode, whose license is Apple's. Scion does not run iPhone apps.

## Why MIT?

So that anyone can use it, ship it with their own project and contribute without friction. Parts that come from other
projects keep their own licenses ([THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)).

## How can I help?

Try an app and [report what happens](../../../issues/new?template=app_compatibility.yml), or pick the next missing method
with [Making an app work](porting-an-app.md). [CONTRIBUTING.md](../CONTRIBUTING.md) covers the rest.
