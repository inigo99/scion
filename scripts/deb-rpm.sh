#!/bin/sh
# Packages the native Linux host of this machine as a .deb and an .rpm, with the libraries it loads from the system
# declared as dependencies (the AppImage, scripts/appimage.sh, carries them instead):
#   scripts/deb-rpm.sh 0.1.0   -> out/scion_0.1.0_<deb arch>.deb and out/scion-0.1.0-1.<arch>.rpm
# Needs bin/ (src/build.sh and src/build_metal.sh --linux), dpkg-deb with dpkg-shlibdeps for the .deb and rpmbuild for the
# .rpm (each is skipped, with a note, when its tool is missing). The files go to /usr/lib/scion with /usr/bin/scion linked
# to the host, which finds scion-metal.so, scion-msl.so and lib/ next to itself. The .deb depends on the library packages
# of the distribution it is built on (Ubuntu 24.04 in CI); the .rpm on sonames, so it fits any RPM distribution.
set -e
cd "$(dirname "$0")/.."
V=${1:?usage: scripts/deb-rpm.sh VERSION}
ARCH=$(uname -m)
for f in scion scion-metal.so scion-msl.so lib/libSystem.B.dylib; do [ -f bin/$f ] || { echo "bin/$f is missing (docs/building.md)"; exit 1; }; done
case $ARCH in x86_64) DARCH=amd64 ;; aarch64) DARCH=arm64 ;; *) echo "no package for $ARCH"; exit 1 ;; esac
R=$PWD/out/pkgroot; rm -rf "$R"; mkdir -p "$R/usr/lib/scion" "$R/usr/bin" "$R/usr/share/applications" "$R/usr/share/icons/hicolor/256x256/apps" \
  "$R/usr/share/icons/hicolor/scalable/apps" "$R/usr/share/doc/scion"
cp bin/scion bin/scion-metal.so bin/scion-msl.so "$R/usr/lib/scion/" && cp -r bin/lib "$R/usr/lib/scion/lib"
strip "$R/usr/lib/scion/scion" "$R/usr/lib/scion/scion-metal.so" "$R/usr/lib/scion/scion-msl.so"
ln -s /usr/lib/scion/scion "$R/usr/bin/scion"
cp packaging/scion.desktop "$R/usr/share/applications/scion.desktop"
cp packaging/scion.png "$R/usr/share/icons/hicolor/256x256/apps/scion.png"
cp packaging/scion.svg "$R/usr/share/icons/hicolor/scalable/apps/scion.svg"
cp LICENSE "$R/usr/share/doc/scion/copyright"
SUMMARY="Run macOS apps on Linux: a Wine-like compatibility layer for Mach-O programs (Intel and Apple Silicon)"

if command -v dpkg-deb >/dev/null && command -v dpkg-shlibdeps >/dev/null; then
  T=$(mktemp -d); mkdir -p "$T/debian" "$R/DEBIAN"
  printf 'Source: scion\nSection: utils\nPriority: optional\nMaintainer: x <x@x>\n\nPackage: scion\nArchitecture: any\nDescription: x\n' >"$T/debian/control"
  # the dependencies of the host and the two plug-ins, as packages of this distribution; libraries only Metal needs are
  # recommended, not required
  DEPS=$(cd "$T" && dpkg-shlibdeps -O -e"$R/usr/lib/scion/scion" -e"$R/usr/lib/scion/scion-metal.so" -e"$R/usr/lib/scion/scion-msl.so" \
         --ignore-missing-info 2>/dev/null | sed 's/^shlibs:Depends=//')
  rm -rf "$T"
  SZ=$(du -sk "$R/usr" | cut -f1)
  cat >"$R/DEBIAN/control" <<E
Package: scion
Version: $V
Section: utils
Priority: optional
Architecture: $DARCH
Installed-Size: $SZ
Maintainer: Íñigo Fernández Barrill <https://github.com/inigo99>
Depends: $DEPS
Recommends: mesa-vulkan-drivers | vulkan-icd, zenity | kdialog, xdg-utils, libwebkit2gtk-4.1-0, libenchant-2-2, hunspell-en-us | hunspell-dictionary
Homepage: https://github.com/inigo99/scion
Description: $SUMMARY
 Scion runs macOS apps, unmodified, on Linux: it loads their Mach-O binaries and
 provides its own Foundation, AppKit, SwiftUI and Metal (on Vulkan).
E
  dpkg-deb --root-owner-group -Zxz --build "$R" "out/scion_${V}_$DARCH.deb" >/dev/null
  rm -rf "$R/DEBIAN"
  echo "OK -> out/scion_${V}_$DARCH.deb"
else echo "skipped the .deb: dpkg-deb and dpkg-shlibdeps are needed"; fi

if command -v rpmbuild >/dev/null; then
  B=$(mktemp -d)
  cat >"$B/scion.spec" <<E
Name: scion
Version: $V
Release: 1
Summary: $SUMMARY
License: MIT
URL: https://github.com/inigo99/scion
Recommends: zenity
Recommends: webkit2gtk4.1
%global debug_package %{nil}
%global __os_install_post %{nil}
%description
Scion runs macOS apps, unmodified, on Linux: it loads their Mach-O binaries and provides its own Foundation, AppKit, SwiftUI and Metal (on Vulkan).
%install
cp -a $R/usr %{buildroot}/usr
%files
/usr/bin/scion
/usr/lib/scion
/usr/share/applications/scion.desktop
/usr/share/icons/hicolor/*/apps/scion.*
/usr/share/doc/scion
E
  rpmbuild -bb --quiet --define "_topdir $B" --define "_rpmdir $PWD/out" --define "_build_id_links none" "$B/scion.spec" >/dev/null
  mv out/$ARCH/scion-$V-1.$ARCH.rpm out/ && rmdir out/$ARCH
  rm -rf "$B"
  echo "OK -> out/scion-$V-1.$ARCH.rpm"
else echo "skipped the .rpm: rpmbuild is needed"; fi
rm -rf "$R"
