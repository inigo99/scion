# API surface

What Scion's libraries implement, counted from the sources by [`scripts/api-surface.py`](../scripts/api-surface.py)
(`python3 scripts/api-surface.py` rewrites this page; CI can run it with `--check`). Counts show how big each part
is and how it grows. They are **not a percentage of Apple's API**: Apple publishes no complete list to measure
against, and Scion does not copy one. For what a given app lacks, see [compatibility.md](compatibility.md#when-an-app-does-not-start).

## Objective-C and C libraries

| Library (source folder) | Classes | Categories | Methods | Files |
|---|---:|---:|---:|---:|
| Foundation (`src/foundation`) | 238 | 91 | 2856 | 28 |
| AppKit, CoreGraphics, CoreText, CoreLocation, IOKit (`src/appkit`) | 383 | 181 | 3843 | 45 |
| Metal, Metal 4, MetalFX (`src/metal`) | 74 | 7 | 629 | 3 |
| GameController (`src/gamecontroller`) | 23 | 0 | 131 | 1 |
| Objective-C runtime (`src/objc`) | 8 | 0 | 88 | 1 |

## Swift libraries

| Library (source folder) | Public types | Public members | Files |
|---|---:|---:|---:|
| AppIntents (`src/swift/AppIntents`) | 46 | 59 | 1 |
| Charts (`src/swift/Charts`) | 29 | 114 | 1 |
| Combine (`src/swift/Combine`) | 88 | 466 | 2 |
| CryptoKit (`src/swift/CryptoKit`) | 33 | 111 | 3 |
| DeveloperToolsSupport (`src/swift/DeveloperToolsSupport`) | 2 | 6 | 1 |
| Network (`src/swift/Network`) | 39 | 114 | 1 |
| SwiftData (`src/swift/SwiftData`) | 25 | 117 | 3 |
| SwiftUI (`src/swift/SwiftUI`) | 363 | 1776 | 29 |
| Symbols (`src/swift/Symbols`) | 7 | 14 | 1 |
| UniformTypeIdentifiers (`src/swift/UniformTypeIdentifiers`) | 2 | 181 | 1 |
| WidgetKit (`src/swift/WidgetKit`) | 12 | 22 | 1 |
| _AppIntents_SwiftUI (`src/swift/_AppIntents_SwiftUI`) | 0 | 1 | 1 |
| **All Swift sources** | 781 | 3722 | 55 |

Methods are counted by declaration (`- (` and `+ (` at the start of a line). A category adds methods to a class
defined elsewhere. A Swift "member" is a public `func`, `var`, `let`, `init` or `subscript`; "All Swift sources"
also counts the loose files in `src/swift` that belong to no folder above.
