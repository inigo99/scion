#!/bin/sh
# Builds the host half of Metal:
#   bin/scion-metal.dll: Indium (Metal on Vulkan) + air2spv (Iridium-NG: AIR -> SPIR-V) + LLVM 20 (static)
#   bin/scion-msl.dll:   the MSL compiler for newLibraryWithSource: (metal/msl: clang 20 "C++ for OpenCL" with
#                          patches/clang-msl.patch + metal_stdlib.h), loaded by scion-metal.dll on first use
# Inputs (scripts/fetch-deps.sh --all, then scripts/build-llvm-mingw.sh): INDIUM (Indium, patched), LLVM20 (llvm-project
# 20.1.2 with clang/, patched, and build-win/ with its static libraries for MinGW), VKINC (Vulkan headers).
# build_metal.sh --linux: scion-metal.so for the native Linux host (#10), with the system's LLVM 20 (llvm-20-dev) and
# Vulkan headers (libvulkan-dev) -> bin/scion-metal.so; and bin/scion-msl.so when the patched Clang has been built for
# Linux against that LLVM (scripts/build-clang-linux.sh -> deps/llvm20/build-linux).
set -e
cd "$(dirname "$0")"
DEPS=${DEPS:-../deps}
# air2spv keeps its translations on disk under a stamp of its own sources (metal/air2spv/cache.h): a changed translator,
# or a changed patch to Indium (the data it hands over), gets a new stamp, so it never reads what an older one wrote; air2spv.o is rebuilt when the stamp changes
a2s_stamp() { # $1 = the object folder
  A2S_ID=$(cat metal/air2spv/air2spv.cpp metal/air2spv/cache.h metal/air2spv/spv.h readers.h ../patches/indium-scion.patch | sha256sum | cut -c1-16)
  [ "$(cat $1/a2s.stamp 2>/dev/null)" = "$A2S_ID" ] || { rm -f $1/air2spv.o; echo $A2S_ID > $1/a2s.stamp; }
}
# scion-readers (src/readers, Rust): air2spv reads metallib containers with it (see build.sh)
command -v cargo >/dev/null 2>&1 || PATH=$HOME/.cargo/bin:$PATH
rust_lib() { cargo build -q --release --locked --manifest-path readers/Cargo.toml --target-dir ../out/rust ${1:+--target $1} >&2; echo ../out/rust/${1:+$1/}release/libscion_readers.a; }
if [ "$1" = --linux ]; then
  INDIUM=${INDIUM:-$DEPS/indium}; OUT=${OUT:-../bin}; O=../out/metal-linux; mkdir -p $O $OUT; a2s_stamp $O
  LC=${LLVM_CONFIG:-llvm-config-20}
  CXX="g++ -std=c++17 -O2 -w -fPIC -I$INDIUM/include -I$INDIUM/private-include -include cstdint -include stdexcept -include string"
  for f in $INDIUM/src/indium/*.cpp $INDIUM/src/indium-kit/*.cpp metal/host_metal.cpp metal/air2spv/air2spv.cpp; do
    o=$O/$(basename $f .cpp).o
    [ -f $o ] && [ $o -nt $f ] && [ $o -nt metal/mtlbridge.h ] && continue
    case $f in *air2spv.cpp) C="$CXX $($LC --cxxflags) -fno-rtti -fexceptions -DA2S_STAMP=$A2S_ID";; *) C=$CXX;; esac
    ($C -c $f -o $o || { rm -f $o; touch $O/FAILED; }) &
  done; wait; [ ! -f $O/FAILED ] || { rm $O/FAILED; echo "compilation failed"; exit 1; }
  g++ -shared -o $OUT/scion-metal.so $(ls $O/*.o | grep -v '/msl.o$') $(rust_lib) -L$($LC --libdir) -lLLVM-20 -Wl,-rpath,$($LC --libdir) -ldl -lpthread
  echo "OK -> $OUT/scion-metal.so"
  CL=${LLVM20:-$DEPS/llvm20}
  [ -f $CL/build-linux/lib/libclangCodeGen.a ] || { echo "note: no patched Clang for Linux (scripts/build-clang-linux.sh): skipping scion-msl.so"; exit 0; }
  { echo 'R"__mw('; cat metal/msl/metal_stdlib.h; echo ')__mw"'; } > $O/metal_stdlib.inc
  $CXX $($LC --cxxflags) -fno-rtti -fexceptions -I$O -I$CL/clang/include -I$CL/build-linux/include -c metal/msl/msl.cpp -o $O/msl.o
  # Clang's own symbols stay internal (--exclude-libs) so the unused ones can go (--gc-sections): 66 -> 54 MB, 46 stripped
  g++ -shared -Wl,--exclude-libs,ALL -Wl,--gc-sections -o $OUT/scion-msl.so $O/msl.o -Wl,--start-group $CL/build-linux/lib/libclang*.a -Wl,--end-group \
    -L$($LC --libdir) -lLLVM-20 -Wl,-rpath,$($LC --libdir) -ldl -lpthread
  echo "OK -> $OUT/scion-msl.so"; exit 0
fi
INDIUM=${INDIUM:-$DEPS/indium}
LLVM20=${LLVM20:-$DEPS/llvm20}
LLVM_SRC=$LLVM20/llvm
L=$LLVM20/build-win/lib
OUT=${OUT:-../bin}; O=../out/metal; mkdir -p $O $OUT
GXX="x86_64-w64-mingw32-g++-posix -std=c++17 -O2 -w -I../compat/win -I$INDIUM/include -I$INDIUM/private-include"
VKINC=${VKINC:-$DEPS/vulkan-headers/include} # Vulkan headers (vulkan/, vk_video/)
CXX="$GXX -I$VKINC -include cstdint -include stdexcept -include string"
CXX_NG="$GXX -I$LLVM_SRC/include -I$LLVM20/build-win/include -fno-rtti" # LLVM is built without RTTI
CXX_MSL="$CXX_NG -I$O -I$LLVM_SRC/../clang/include -I$LLVM20/build-win/tools/clang/include"
{ echo 'R"__mw('; cat metal/msl/metal_stdlib.h; echo ')__mw"'; } > $O/metal_stdlib.inc.new
cmp -s $O/metal_stdlib.inc.new $O/metal_stdlib.inc || mv $O/metal_stdlib.inc.new $O/metal_stdlib.inc
a2s_stamp $O
rm -f $O/air.o $O/dynamic-llvm.o $O/iridium.o $O/spirv.o # old Iridium (LLVM 14) objects
HDR=$(ls -t $INDIUM/include/*/*.hpp $INDIUM/private-include/*/*.hpp metal/mtlbridge.h metal/air2spv/spv.h metal/msl/msl.h $O/metal_stdlib.inc ../compat/win/dlfcn.h | head -1) # newest header
for f in $INDIUM/src/indium/*.cpp $INDIUM/src/indium-kit/*.cpp metal/host_metal.cpp metal/air2spv/air2spv.cpp metal/msl/msl.cpp; do
  o=$O/$(basename $f .cpp).o
  [ -f $o ] && [ $o -nt $f ] && [ $o -nt $HDR ] && continue
  case $f in *air2spv.cpp) C="$CXX_NG -DA2S_STAMP=$A2S_ID";; *msl.cpp) C=$CXX_MSL;; *) C=$CXX;; esac
  ($C -c $f -o $o || { rm -f $o; touch $O/FAILED; }) &
done; wait; [ ! -f $O/FAILED ] || { rm $O/FAILED; echo "compilation failed"; exit 1; }
LIBS="-Wl,--start-group $L/*.a -Wl,--end-group -static -luser32 -lole32 -luuid -lpsapi -lshell32 -ladvapi32 -lntdll -lversion"
x86_64-w64-mingw32-g++-posix -shared -s -o $OUT/scion-metal.dll $(ls $O/*.o | grep -v '/msl.o$') $(rust_lib x86_64-pc-windows-gnu) $LIBS
[ $OUT/scion-msl.dll -nt $O/msl.o ] || x86_64-w64-mingw32-g++-posix -shared -s -o $OUT/scion-msl.dll $O/msl.o $LIBS
echo "OK -> $OUT/scion-metal.dll $OUT/scion-msl.dll"
