#!/bin/sh
# Builds two more of Swift's libraries from the Swift sources for x86_64 and arm64 against scion's SDK and Swift runtime
# (src/build_swift.sh and src/build_swift_concurrency.sh first):
#   SwiftOnoneSupport (stdlib/public/SwiftOnoneSupport): what unoptimized (-Onone, debug) builds link against
#   Observation (stdlib/public/Observation): @Observable and withObservationTracking
# -> bin/lib/libswift<Name>.dylib (install name /usr/lib/swift/..., as on macOS) and out/swift/<arch>/<Name>.swiftmodule.
set -e
MW=$(cd "$(dirname "$0")/.." && pwd)
DEPS=${DEPS:-$MW/deps}
SWIFT_SRC=${SWIFT_SRC:-$DEPS/swift}
SWIFT_TC=${SWIFT_TC:?set SWIFT_TC to the usr/ directory of a Swift 6.1.3 toolchain for Linux (see docs/building.md)}
SB=${SWIFT_BUILD:-$MW/out/swift-build}; B=$SB/extra; mkdir -p $B
S=$SWIFT_SRC/stdlib/public
AV=$(grep -v '^#' $SWIFT_SRC/utils/availability-macros.def | grep -v '^$' | sed 's/.*/-Xfrontend -define-availability -Xfrontend "&"/' | tr '\n' ' ')
# lib ARCH NAME "SOURCES" [swiftc options...]: one library of the standard library's (as _Concurrency is built)
lib() {
  a=$1 n=$2 src=$3; shift 3; O=$MW/out/swift/$a
  eval $SWIFT_TC/libexec/swift/bin/swiftc -target $a-apple-macosx14.0 -sdk $MW/sdk/darwin -I $O -L $O -L $SB/sdklib \
    -resource-dir $SB/overlays/res -module-cache-path $B/mcache -Xcc -isystem -Xcc $MW/sdk/include \
    -use-ld=lld -ld-path=/usr/bin/ld64.lld-18 -O -wmo $AV -enable-library-evolution -parse-as-library \
    -library-level api -runtime-compatibility-version none -no-link-objc-runtime \
    -Xfrontend -disable-implicit-string-processing-module-import -Xfrontend -disable-implicit-backtracing-module-import \
    -Xfrontend -enable-ossa-modules -Xfrontend -target-min-inlining-version -Xfrontend min '"$@"' \
    -module-name $n -module-link-name swift$n -emit-library -emit-module -emit-module-path $O/$n.swiftmodule \
    -o $O/libswift$n.dylib -Xlinker -install_name -Xlinker /usr/lib/swift/libswift$n.dylib -Xlinker --error-limit=0 \
    $src > $B/$n-$a.log 2>&1 \
    || { echo "compilation failed ($n, $a): $B/$n-$a.log"; grep -m8 "error" $B/$n-$a.log; exit 1; }
}
for a in x86_64 arm64; do
  mkdir -p $B/$a
  lib $a SwiftOnoneSupport $S/SwiftOnoneSupport/SwiftOnoneSupport.swift -parse-stdlib -Xllvm -sil-inline-generics=false \
    -Xfrontend -disable-access-control -Xfrontend -disable-implicit-concurrency-module-import
  # Observation's lock and thread-local storage: C++ over Swift's Threading library (the objects src/build_swift.sh left)
  objs=
  for f in Locking ThreadLocal; do
    clang++-20 -target $a-apple-macos14 -isysroot $MW/sdk/darwin -O2 -std=c++17 -fvisibility=hidden -fno-rtti -fno-exceptions \
      -DSWIFT_STDLIB_HAS_TYPE_PRINTING -isystem $MW/sdk/libcxx-config -isystem $DEPS/llvm-runtimes/libcxx/include \
      -isystem $DEPS/llvm-runtimes/libcxxabi/include -isystem $MW/sdk/include -DSWIFT_THREADING_DARWIN -DSWIFT_OBJC_INTEROP \
      -DSWIFT_LIBRARY_EVOLUTION -DSWIFT_TARGET_LIBRARY_NAME=swiftObservation -I$SB/build-$a/include \
      -I$SWIFT_SRC/Runtimes/Core/include -I$SWIFT_SRC/stdlib/include -I$SWIFT_SRC/include -I$SWIFT_SRC/Runtimes/Core/SwiftShims \
      -c $S/Observation/Sources/Observation/$f.cpp -o $B/$a/$f.o > $B/$a/$f.log 2>&1 \
      || { echo "compilation failed ($f.cpp, $a): $B/$a/$f.log"; grep -m5 "error" $B/$a/$f.log; exit 1; }
    objs="$objs $B/$a/$f.o"
  done
  objs="$objs $(find $SB/build-$a/Threading/CMakeFiles/swiftThreading.dir -name "*.o" | tr '\n' ' ')"
  lib $a Observation "$(ls $S/Observation/Sources/Observation/*.swift | tr '\n' ' ') $objs $MW/bin/lib/libc++.1.dylib" \
    -enable-experimental-feature Macros -enable-experimental-feature ExtensionMacros
done
for n in SwiftOnoneSupport Observation; do
  llvm-lipo-18 -create $MW/out/swift/arm64/libswift$n.dylib $MW/out/swift/x86_64/libswift$n.dylib -output $MW/bin/lib/libswift$n.dylib
  echo "OK -> $MW/bin/lib/libswift$n.dylib"
done
