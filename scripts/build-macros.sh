#!/bin/sh
# Builds OpenAppleMacros (https://github.com/xtool-org/OpenAppleMacros, MIT, clean-room implementations of the macros of
# Apple's frameworks) as the macro plugin server of Scion's Swift SDK (scripts/swift-sdk.sh): out/macros/swift-plugin-server,
# with the Swift runtime linked in. Scion has no SwiftUICore module, so what the macros generate names SwiftUI instead.
# Needs SWIFT_TC (docs/building.md) and network access (it fetches OpenAppleMacros and swift-syntax).
set -e
MW=$(cd "$(dirname "$0")/.." && pwd)
DEPS=${DEPS:-$MW/deps}
: "${SWIFT_TC:?set SWIFT_TC to a Swift 6.1.3 toolchain's usr folder (docs/building.md)}"
OAM_COMMIT=b29af51df1f1d6d4168c73955ad247ca1d1866ad
D=$DEPS/OpenAppleMacros O=$MW/out/macros
if [ "$(git -C "$D" rev-parse HEAD 2>/dev/null)" != $OAM_COMMIT ]; then
  rm -rf "$D" && git clone -q https://github.com/xtool-org/OpenAppleMacros "$D" && git -C "$D" checkout -q $OAM_COMMIT
fi
git -C "$D" checkout -q -- Sources && sed -i 's/SwiftUICore\./SwiftUI./g' "$D"/Sources/SwiftUIMacros/*.swift
$SWIFT_TC/libexec/swift/bin/swift build --package-path "$D" -c release --product OpenAppleMacrosServer --static-swift-stdlib
mkdir -p "$O" && cp "$D/.build/release/OpenAppleMacrosServer" "$O/swift-plugin-server" && cp "$D/LICENSE.md" "$O/LICENSE.md"
echo "OK -> $O/swift-plugin-server"
