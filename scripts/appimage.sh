#!/bin/sh
# Packages the native Linux host of this machine as an AppImage, with the libraries it needs from the system (SDL2,
# FreeType, LLVM for MSL...), so it runs on other distributions without installing them (glibc and the GPU's Vulkan
# driver still come from the system):
#   scripts/appimage.sh 0.1.0   -> out/scion-0.1.0-<arch>.AppImage   (x86_64 or aarch64)
# Needs bin/ (src/build.sh and src/build_metal.sh --linux) and linuxdeploy (LINUXDEPLOY=path, else out/linuxdeploy-<arch>.AppImage).
set -e
cd "$(dirname "$0")/.."
V=${1:?usage: scripts/appimage.sh VERSION}
ARCH=$(uname -m)
for f in scion scion-metal.so scion-msl.so lib/libSystem.B.dylib; do [ -f bin/$f ] || { echo "bin/$f is missing (docs/building.md)"; exit 1; }; done
LD=${LINUXDEPLOY:-out/linuxdeploy-$ARCH.AppImage}
[ -x "$LD" ] || { echo "$LD is missing: linuxdeploy 1-alpha-20251107-1 from github.com/linuxdeploy/linuxdeploy/releases"; exit 1; }
D=out/AppDir
rm -rf "$D"; mkdir -p "$D/usr/bin"
cp bin/scion bin/scion-metal.so bin/scion-msl.so "$D/usr/bin/" && cp -r bin/lib "$D/usr/bin/lib"   # the host finds them next to itself
strip "$D/usr/bin/scion" "$D/usr/bin/scion-metal.so" "$D/usr/bin/scion-msl.so"
export APPIMAGE_EXTRACT_AND_RUN=1 LINUXDEPLOY_OUTPUT_VERSION="$V" NO_STRIP=1   # no FUSE needed (CI)
"$LD" --appdir "$D" -e "$D/usr/bin/scion" --deploy-deps-only="$D/usr/bin/scion-metal.so" --deploy-deps-only="$D/usr/bin/scion-msl.so" \
  -d packaging/scion.desktop -i packaging/scion.png --output appimage >out/linuxdeploy.log 2>&1 || { tail -30 out/linuxdeploy.log; exit 1; }
mv "Scion-$V-$ARCH.AppImage" "out/scion-$V-$ARCH.AppImage"
echo "OK -> out/scion-$V-$ARCH.AppImage"
