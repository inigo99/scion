#!/bin/sh
# Packs Scion's SDK for the open-source Swift toolchain (Swift 6.1.3 for Linux): a Swift SDK (SE-0387) for
# x86_64-apple-macosx14.0 and arm64-apple-macosx14.0, so `swift build --swift-sdk <triple>` builds Mac apps against
# Scion's own libraries, with no Apple SDK (docs/swift-sdk.md).
#   scripts/swift-sdk.sh [VERSION]  -> out/scion-sdk.artifactbundle.zip (install it with `swift sdk install`)
# Needs the Swift libraries built (src/build_swift*.sh, src/build_swiftui.sh; SWIFT_BUILD as they use it).
set -e
MW=$(cd "$(dirname "$0")/.." && pwd)
SB=${SWIFT_BUILD:-$MW/out/swift-build}
B=$MW/out/scion-sdk.artifactbundle S=$MW/out/scion-sdk.artifactbundle/scion
rm -rf "$B" "$B.zip"; mkdir -p "$S/lib"
cp -rL "$MW/sdk/darwin" "$S/sdk"            # Scion's C headers, and the Swift runtime's modules in usr/lib/swift
cp -rL "$MW/sdk/include" "$S/include"       # Scion's Objective-C frameworks' headers and module map
cp -rL "$SB/overlays/res" "$S/res"          # the resource directory the overlays were built with
for a in x86_64 arm64; do cp -rL "$MW/out/swift/$a" "$S/swift-$a"; done   # Swift modules and libraries per architecture
cp -L "$SB"/sdklib/*.dylib "$S/lib/"        # libSystem, libobjc, libc++, Foundation to link against
cp -L "$MW/bin/lib/AppKit.dylib" "$S/lib/libAppKit.dylib"   # the module map autolinks -lAppKit
cat > "$S/toolset.json" <<'J'
{
  "schemaVersion": "1.0",
  "swiftCompiler": { "extraCLIOptions": ["-use-ld=lld", "-Xfrontend", "-disable-implicit-string-processing-module-import"] },
  "linker": { "path": "/usr/bin/ld64.lld" }
}
J
t() { printf '"%s-apple-macosx14.0": { "sdkRootPath": "sdk", "swiftResourcesPath": "res", "swiftStaticResourcesPath": "res", "includeSearchPaths": ["swift-%s", "include"], "librarySearchPaths": ["swift-%s", "lib"], "toolsetPaths": ["toolset.json"] }' $1 $1 $1; }
printf '{ "schemaVersion": "4.0", "targetTriples": { %s, %s } }\n' "$(t x86_64)" "$(t arm64)" > "$S/swift-sdk.json"
cat > "$B/info.json" <<J
{
  "schemaVersion": "1.0",
  "artifacts": {
    "scion": {
      "type": "swiftSDK",
      "version": "${1:-dev}",
      "variants": [{ "path": "scion", "supportedTriples": ["x86_64-unknown-linux-gnu", "aarch64-unknown-linux-gnu"] }]
    }
  }
}
J
(cd "$MW/out" && zip -qry scion-sdk.artifactbundle.zip scion-sdk.artifactbundle)
du -sh "$B" "$B.zip"
