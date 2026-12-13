#!/bin/sh
# Packages the native Linux host of this machine as an AppImage, with the libraries it needs from the system (SDL2,
# FreeType, LLVM for MSL...), so it runs on other distributions without installing them (glibc and the GPU's Vulkan
# driver still come from the system):
#   scripts/appimage.sh 0.1.0   -> out/scion-0.1.0-<arch>.AppImage   (x86_64 or aarch64)
# Needs bin/ (src/build.sh and src/build_metal.sh --linux) and linuxdeploy: LINUXDEPLOY=path, else the pinned release
# below, downloaded to out/ and checked against its SHA-256.
set -e
cd "$(dirname "$0")/.."
V=${1:?usage: scripts/appimage.sh VERSION}
ARCH=$(uname -m)
for f in scion scion-metal.so scion-msl.so lib/libSystem.B.dylib; do [ -f bin/$f ] || { echo "bin/$f is missing (docs/building.md)"; exit 1; }; done
LD=${LINUXDEPLOY:-out/linuxdeploy-$ARCH.AppImage}
if [ ! -x "$LD" ]; then
  case $ARCH in
    x86_64)  SUM=c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d ;;
    aarch64) SUM=620095110d693282b8ebeb244a95b5e911cf8f65f76c88b4b47d16ae6346fcff ;;
    *) echo "no linuxdeploy for $ARCH"; exit 1 ;;
  esac
  mkdir -p out
  curl -sSfL -o "$LD.part" "https://github.com/linuxdeploy/linuxdeploy/releases/download/1-alpha-20251107-1/linuxdeploy-$ARCH.AppImage"
  echo "$SUM  $LD.part" | sha256sum -c --quiet || { rm -f "$LD.part"; echo "linuxdeploy: wrong SHA-256"; exit 1; }
  chmod +x "$LD.part" && mv "$LD.part" "$LD"
fi
D=out/AppDir
rm -rf "$D"; mkdir -p "$D/usr/bin"
cp bin/scion bin/scion-metal.so bin/scion-msl.so "$D/usr/bin/" && cp -r bin/lib "$D/usr/bin/lib"   # the host finds them next to itself
strip "$D/usr/bin/scion" "$D/usr/bin/scion-metal.so" "$D/usr/bin/scion-msl.so"
export APPIMAGE_EXTRACT_AND_RUN=1 LINUXDEPLOY_OUTPUT_VERSION="$V" NO_STRIP=1   # no FUSE needed (CI)
"$LD" --appdir "$D" -e "$D/usr/bin/scion" --deploy-deps-only="$D/usr/bin/scion-metal.so" --deploy-deps-only="$D/usr/bin/scion-msl.so" \
  -d packaging/scion.desktop -i packaging/scion.png --output appimage >out/linuxdeploy.log 2>&1 || { tail -30 out/linuxdeploy.log; exit 1; }
mv "Scion-$V-$ARCH.AppImage" "out/scion-$V-$ARCH.AppImage"
echo "OK -> out/scion-$V-$ARCH.AppImage"
