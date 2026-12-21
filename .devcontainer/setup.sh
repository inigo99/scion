#!/bin/bash
# Gets a fresh container (or Codespace) to a state where the first change can be tried: the native Linux host and the
# guest libraries of the latest release, so only what you edit is rebuilt. docs/building.md has the full build.
set -e
cd "$(dirname "$0")/.."
sudo apt-get update
sudo apt-get install -y clang-18 lld-18 llvm-18 cmake ninja-build git python3 libboost-dev cargo \
  libsdl2-dev libfreetype-dev libfontconfig-dev libpng-dev libjpeg-turbo8-dev libcurl4-openssl-dev xvfb
DYNARMIC_ONLY=1 scripts/fetch-deps.sh
scripts/build-dynarmic.sh --linux
HOST_ONLY=1 src/build.sh                 # bin/scion
# the guest libraries from the latest release (a Mach-O file is the same on any host): `scion` finds them in bin/lib
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL "https://github.com/inigo99/scion/releases/latest/download/scion-$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/inigo99/scion/releases/latest | sed 's|.*/v||')-linux-$(uname -m).tar.xz" | tar xJ -C "$tmp"
cp -R "$tmp"/scion-*/lib bin/
cp "$tmp"/scion-*/scion-metal.so "$tmp"/scion-*/scion-msl.so bin/ 2>/dev/null || true
bin/scion doctor || true
echo "Ready. Try: python3 scripts/trace-report.py -- bin/scion 'Some.app'   (docs/porting-an-app.md)"
