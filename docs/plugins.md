# Plugins: adding what an app needs to Scion without rebuilding it

A plugin is an ordinary Mach-O library that Scion loads before the app, as if the app had linked it. What it defines
becomes part of the process: **classes the app expects and Scion lacks**, and **Objective-C categories that add missing
methods to classes Scion has** (`NSString`, `NSView`...). It is how you give an app real behavior where a
[shim](shims.md) (a fixed answer) is not enough, and how Scion gets tried out for a missing API before it goes into the
source tree.

```sh
SCION_PLUGINS=./mine.dylib scion "Some App.app"        # one or several, separated by |
```

or a `plugin path/to/mine.dylib` line in a `shims.conf` or an app profile (relative to that file): shims.md.

## Writing one in Objective-C

```objc
#import <Foundation/Foundation.h>

@implementation NSObject (Mine)            // a method the app calls and Scion lacks
- (NSInteger)thatCount { return 42; }
@end

@interface NSMissingClass : NSObject @end   // a class the app looks up and Scion lacks
@implementation NSMissingClass @end
```

Build it for both architectures against Scion's own libraries (what `tests/build.sh` does for `tests/plugins/plugin.m`):

```sh
for a in x86_64 arm64; do
  clang -target $a-apple-macos11 -isysroot sdk/darwin -isystem sdk/include -fobjc-runtime=macosx-11 -fobjc-arc -c mine.m -o mine_$a.o
  ld64.lld -arch $a -platform_version macos 11.0 11.0 -dylib -install_name @rpath/mine.dylib -o mine_$a.dylib mine_$a.o \
    bin/lib/Foundation.dylib bin/lib/libobjc.A.dylib bin/lib/libSystem.B.dylib
done
llvm-lipo -create mine_x86_64.dylib mine_arm64.dylib -output mine.dylib
```

Scion runs the slice that matches the app (`SCION_ARCH`); a plugin without it stops the start with the loader's reason.

## Writing one in Swift

With [Scion's Swift SDK](swift-sdk.md) the same thing is a SwiftPM package whose product is a dynamic library, with
`@objc` extensions of the classes you want to complete:

```swift
import Foundation
extension NSObject { @objc func thatCount() -> Int { 42 } }
```

```swift
// Package.swift: .library(name: "Mine", type: .dynamic, targets: ["Mine"])
```

`swift build --swift-sdk x86_64-apple-macosx14.0` builds it, and the `.dylib` in `.build/` is the plugin. This route is
documented from the SDK's design and is not exercised by the test suite yet: if it does not work for you, the
Objective-C route above does, and a report of what failed is welcome.

## Limits

- A plugin **adds**; it does not replace a method Scion already has (a category method that collides with an existing
  one is whichever the runtime attaches last: do not rely on it).
- A category's target class must come from a library (Foundation, AppKit...), not from the app itself: the plugin
  loads first and could not bind to it.
- It runs with the app's permissions, like any library it loads: put there only code you trust, as with any program.
- Code you write for a plugin must follow the same rule as a pull request: from public documentation and observed
  behavior, not from Apple's closed-source code ([CONTRIBUTING.md](../CONTRIBUTING.md)).

## From plugin to Scion

If it is useful to others, the body of your method belongs in Scion: `scripts/new-api.py "-[NSObject thatCount]"` puts
the stub in the right file, and [porting-an-app.md](porting-an-app.md) has the rest of the loop.
