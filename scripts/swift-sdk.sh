#!/bin/sh
# Packs Scion's SDK for the open-source Swift toolchain (Swift 6.1.3 for Linux): a Swift SDK (SE-0387) for
# x86_64-apple-macosx14.0 and arm64-apple-macosx14.0, so `swift build --swift-sdk <triple>` builds Mac apps against
# Scion's own libraries, with no Apple SDK (docs/swift-sdk.md).
#   scripts/swift-sdk.sh [VERSION]  -> out/scion-sdk.artifactbundle.zip (install it with `swift sdk install`)
# Needs the Swift libraries built (src/build_swift*.sh, src/build_swiftui.sh; SWIFT_BUILD as they use it), and for the
# macros of Apple's frameworks (#Preview, @Entry) the plugin server of scripts/build-macros.sh (out/macros).
set -e
MW=$(cd "$(dirname "$0")/.." && pwd)
SB=${SWIFT_BUILD:-$MW/out/swift-build}
B=$MW/out/scion-sdk.artifactbundle S=$MW/out/scion-sdk.artifactbundle/scion
rm -rf "$B" "$B.zip"; mkdir -p "$S"
# the SDK sits where Xcode's does, inside a macOS platform folder: the Swift driver runs the macro plugins it finds in
# <platform>/Developer/usr/lib/swift/host/plugins with <platform>/Developer/usr/bin/swift-plugin-server
P=$S/MacOSX.platform/Developer SDK=MacOSX.platform/Developer/SDKs/MacOSX.sdk
mkdir -p "$P/SDKs"
cp -rL "$MW/sdk/darwin" "$S/$SDK"           # Scion's C headers, and the Swift runtime's modules in usr/lib/swift
if [ -x "$MW/out/macros/swift-plugin-server" ]; then
  # OpenAppleMacros: one server for all of them; an empty lib<Module>.so tells the compiler which modules it serves
  mkdir -p "$P/usr/bin" "$P/usr/lib/swift/host/plugins"
  cp "$MW/out/macros/swift-plugin-server" "$MW/out/macros/LICENSE.md" "$P/usr/bin/"
  for m in PreviewsMacros SwiftUIMacros; do : > "$P/usr/lib/swift/host/plugins/lib$m.so"; done
else
  echo "note: no out/macros/swift-plugin-server (scripts/build-macros.sh): the SDK will not expand #Preview or @Entry"
fi
cp -rL "$MW/sdk/include" "$S/include"       # Scion's Objective-C frameworks' headers and module map
cp -rL "$SB/overlays/res" "$S/res"          # the resource directory the overlays were built with
for a in x86_64 arm64; do cp -rL "$MW/out/swift/$a" "$S/swift-$a"; done   # Swift modules and libraries per architecture
# the libraries to link against, where the Swift driver looks for them on Darwin (-L <resource dir>/macosx): Scion's
# universal dylibs, also as libNAME.dylib for the autolinked -lNAME (-lSystem, -lFoundation, -lAppKit, -lSwiftUI...)
mkdir -p "$S/res/macosx"
for f in "$MW"/bin/lib/*.dylib; do
  n=${f##*/}; cp -L "$f" "$S/res/macosx/$n"
  case $n in lib*) ;; *) ln -sf "$n" "$S/res/macosx/lib$n" ;; esac
done
for l in System:libSystem.B objc:libobjc.A c++:libc++.1; do ln -sf "${l#*:}.dylib" "$S/res/macosx/lib${l%%:*}.dylib"; done
# LLVM's Mach-O linker, libtool and dsymutil, under whichever name the distribution gives them (they keep their own name as argv[0])
mkdir -p "$S/bin"
w() {   # w NAME TOOL: bin/NAME runs the first TOOL found (not itself, if SwiftPM puts bin/ on the PATH)
  sed "s/@TOOL@/$2/g" > "$S/bin/$1" <<'T'
#!/bin/sh
# Scion's Swift SDK: LLVM's @TOOL@, under whichever name the distribution gives it
for a do shift; [ "$a" = -no_warn_duplicate_libraries ] || set -- "$@" "$a"; done   # (an option of Apple's ld that lld lacks)
for t in @TOOL@ @TOOL@-21 @TOOL@-20 @TOOL@-19 @TOOL@-18 /usr/lib/llvm-*/bin/@TOOL@; do
  p=$(command -v "$t") && [ "$(readlink -f "$p")" != "$(readlink -f "$0")" ] && exec "$p" "$@"
done
echo "Scion's Swift SDK needs @TOOL@ from LLVM 18 or newer (the lld and llvm packages)" >&2; exit 1
T
  chmod +x "$S/bin/$1"
}
w ld64.lld ld64.lld; w libtool llvm-libtool-darwin; w dsymutil dsymutil   # (LLVM's is dsymutil-NN on Debian)
# SDKSettings.json: the Swift driver reads it (a macOS one needs its VersionMap) before it adds the platform's macro plugins
printf '{ "DisplayName": "Scion", "Version": "14.0", "CanonicalName": "macosx14.0", "DefaultDeploymentTarget": "14.0", "MaximumDeploymentTarget": "14.99", "VersionMap": { "macOS_iOSMac": { "14.0": "17.0" }, "iOSMac_macOS": { "17.0": "14.0" } } }\n' > "$S/$SDK/SDKSettings.json"
# ponytail: -O even in debug builds (the last -O option wins): -Onone imports SwiftOnoneSupport, which Scion does not
# build yet. Building it (stdlib/public/SwiftOnoneSupport) gives debug builds back.
cat > "$S/toolset.json" <<'J'
{
  "schemaVersion": "1.0",
  "rootPath": "bin",
  "swiftCompiler": { "extraCLIOptions": ["-use-ld=lld", "-Xfrontend", "-disable-implicit-string-processing-module-import", "-O"] },
  "linker": { "path": "ld64.lld" },
  "librarian": { "path": "libtool" }
}
J
t() { printf '"%s-apple-macosx14.0": { "sdkRootPath": "%s", "swiftResourcesPath": "res", "swiftStaticResourcesPath": "res", "includeSearchPaths": ["swift-%s", "include"], "librarySearchPaths": ["swift-%s"], "toolsetPaths": ["toolset.json"] }' $1 $SDK $1 $1; }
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
