# Making an app work

Scion runs an app as far as its libraries go. This page is the loop for taking one that stops and making it run: find
what it lacks, implement the most wanted piece, test, repeat. Each pass is small enough for one pull request.

You need Scion built ([building.md](building.md)) or a release, and the app (an `App.app` folder, or its executable).
On Linux the commands below are the same on Windows with `scion.exe`.

## 1. Can it load at all?

```sh
python3 tests/missing_symbols.py "Some App.app" x86_64        # or arm64
```

It lists the C functions and Swift symbols the app and its frameworks import that Scion's libraries do not export, grouped
by library. `MISSING 0 symbols` means dyld can bind everything. A long list is a hint to start with another app: the
best first targets are small, open-source apps with few dependencies.

## 2. See what it asks for while running

```sh
python3 scripts/trace-report.py --seconds 20 -- bin/scion "Some App.app"
python3 scripts/trace-report.py --arch arm64 -- bin/scion "Some App.app"      # the Apple Silicon half
```

The script runs the app with the diagnosing switches on (`SCION_TOLERANT=1`, `SCION_TRACE_MSG=1`, `SCION_TRACE=1`;
[environment.md](environment.md)), stops it after the time you give, and prints a Markdown report:

- the Objective-C methods no class implements, with how many times each was sent, most wanted first;
- the classes with the most missing methods;
- the imports no library exports;
- the last lines of output, if the app ended with an error.

`scion diagnose "Some App.app"` prints the same report from an installed Scion (Linux; the script also works on Windows),
with a `shims.conf` to try. In the Linux library window, select the app and press **Report a problem** > **This app does not work**: it runs
the same check and copies the report. ``scripts/wanted.py`` ranks, across many reports, what is wanted most.

Tolerant mode makes an unknown method return 0 instead of raising, so one run shows many gaps; the app may misbehave
after the first one, so treat the list as a map and not as a verdict. To analyze a log you saved, use
`--parse app.log` (or `--parse -` for standard input).

## 3. Try the app without the gap

Before writing code, see whether the app only needs an answer: put `shim -[Class selector] = value` lines in
`~/.config/scion/shims.conf` ([shims.md](shims.md)) and run again. If it needs real behavior, a [plugin](plugins.md)
adds it from a library you build yourself, without rebuilding Scion. Either way you learn what the app really uses
before you write it into Scion.

## 4. Implement the most wanted piece

Pick the item at the top of the report that a real app needs, not the one that looks easiest.

| What is missing | Where it goes |
|---|---|
| Foundation, CoreFoundation | `src/foundation/` |
| AppKit, CoreGraphics, CoreText, CoreLocation, IOKit | `src/appkit/` |
| Metal | `src/metal/` (and `src/metal/msl`, `air2spv` for the shader compilers) |
| SwiftUI, Combine, Charts | `src/swift/` |
| libc, Mach, GCD | `src/libsystem.c`, `src/libc.c`, `src/dispatch.c` |
| A host service (windows, files, audio) | `src/hostcalls.h` and the host files (`src/host.cpp`, `src/host_linux.cpp`) |

`scripts/new-api.py "-[NSFoo bar:]" --returns BOOL` adds the stub of a missing method to the file that implements the class.

Two rules from [CONTRIBUTING.md](../CONTRIBUTING.md) matter most here. **Write from public information only**: Apple's
documentation, the behavior you observe, never the disassembly of Apple's closed-source code. And **implement what real
programs use**: a short, correct version of the common case beats a large one nobody calls.

## 5. Test it

Add a small test under `tests/` and a line in `tests/cases.txt` for the behavior you added ([testing.md](testing.md)),
then run the suite for the architectures you touched. If the app can be downloaded from an official release, add it
to `tests/apps/fetch.sh` and `tests/cases.txt` too, so it stays working.

## 6. Tell people

- Add the app to the table in [compatibility.md](compatibility.md#known-to-work). If it needed shims or env switches, put them in
  `profiles/<bundle id>.conf` ([profiles/README.md](../profiles/README.md)): Scion applies it when the app opens.
- Run `python3 scripts/api-surface.py` to refresh [api-surface.md](api-surface.md).
- Open the pull request with the app's name and version, the architecture and what now works.

If the app still stops at something too big for one pull request, open an issue with the report from step 2 (use the
[app compatibility template](../.github/ISSUE_TEMPLATE/app_compatibility.yml)) so others can pick it up.
