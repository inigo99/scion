#!/bin/sh
# Installs a Scion Flatpak bundle and runs macOS programs in its sandbox: esbuild's macOS build (from npm) prints its
# version and, given a build's tests (TESTS=out/tests), hello runs and `scion install` writes a menu entry for the
# desktop that starts the Flatpak. Run in Flathub's build container by ci.yml and packages.yml:
#   packaging/flatpak/check.sh scion.flatpak
set -e
B=${1:?usage: packaging/flatpak/check.sh BUNDLE}
M=packaging/flatpak/io.github.inigo99.Scion.json
ID=io.github.inigo99.Scion
RT=$(python3 -c "import json,sys; m=json.load(open(sys.argv[1])); print(m['runtime'] + '//' + m['runtime-version'])" $M)
flatpak --user remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak --user install -y --noninteractive flathub "$RT"
flatpak --user install -y --noninteractive --bundle "$B"
run() { flatpak run --filesystem="$PWD" $ID "$@"; }

case $(uname -m) in aarch64) E=darwin-arm64 ;; *) E=darwin-x64 ;; esac
python3 - "$E" <<'EOF'
import io, sys, tarfile, urllib.request
e = sys.argv[1]
data = urllib.request.urlopen(f"https://registry.npmjs.org/@esbuild/{e}/-/{e}-0.28.2.tgz").read()
tarfile.open(fileobj=io.BytesIO(data)).extract("package/bin/esbuild", filter="data")
EOF
chmod +x package/bin/esbuild
out=$(run "$PWD/package/bin/esbuild" --version); echo "esbuild: $out"; [ "$out" = 0.28.2 ]

if [ -n "$TESTS" ]; then
  run "$PWD/$TESTS/hello_x86_64" | grep "fib(49) = 7778742049"
  run install "$PWD/$TESTS/Hello.app"
  d=$HOME/.local/share/applications/scion-dev.scion.hello.desktop
  grep "^Exec=flatpak run $ID " "$d"
  run uninstall dev.scion.hello && [ ! -f "$d" ]
fi
echo "FLATPAK OK"
