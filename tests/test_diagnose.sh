#!/bin/sh
# `scion diagnose` (any host): reads a log, and runs a program that misses methods. Needs out/tests (tests/build.sh).
# Usage: SCION=bin/scion sh tests/test_diagnose.sh, or with bin/scion.exe, which wine runs
set -e
cd "$(dirname "$0")/.."
S=${SCION:-bin/scion}; S=$(cd "$(dirname "$S")" && pwd)/$(basename "$S")
case $S in *.exe) scion() { wine "$S" "$@"; } ;; *) scion() { "$S" "$@"; } ;; esac
out=$(printf '[scion] unimplemented import: _Foo\n[msg] -[A b] (not implemented)\n[tolerant] -b to A\n[tolerant] +c to A\n' | scion diagnose --parse -)
echo "$out" | grep -q '| `-\[A b\]` | 2 |' || { echo "FAIL diagnose: counts"; echo "$out"; exit 1; }
echo "$out" | grep -q 'shim +\[A c\] = 0' || { echo "FAIL diagnose: shim lines"; echo "$out"; exit 1; }
echo "$out" | grep -q '`_Foo`' || { echo "FAIL diagnose: imports"; exit 1; }
cd out/tests
out=$(scion diagnose --seconds 20 plugins_app_x86_64 2>/dev/null || true)
[ "$(uname -m)" != x86_64 ] && out=$(scion diagnose --seconds 20 plugins_app_arm64 2>/dev/null)
echo "$out" | grep -q '`-\[Thing scionFlag\]`' || { echo "FAIL diagnose: running a program"; echo "$out"; exit 1; }
echo "$out" | grep -q '`+\[Thing scionMake\]`' || { echo "FAIL diagnose: class method marker"; echo "$out"; exit 1; }
# --fix ("Try with fixes" in the window): the app starts with what it lacks answered with nothing; a profile of the user's is left alone
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; export SCION_CONFIG_DIR="$T/config"; A="$T/Thing.app"; P="$T/config/profiles/org.scion.thing.conf"
mkdir -p "$A/Contents/MacOS"; cp plugins_app_"$([ "$(uname -m)" = x86_64 ] && echo x86_64 || echo arm64)" "$A/Contents/MacOS/Thing"
echo '<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Thing</string><key>CFBundleIdentifier</key><string>org.scion.thing</string></dict></plist>' > "$A/Contents/Info.plist"
scion diagnose --fix "$A" >/dev/null 2>&1; scion diagnose --fix "$A" >/dev/null 2>&1
[ "$(grep -c 'shim -\[Thing scionFlag\] = 0' "$P")" = 1 ] || { echo "FAIL diagnose: --fix"; cat "$P"; exit 1; }
out=$(SCION_TRACE=1 scion "$A" 2>&1 || true); echo "$out" | grep -q 'profile: .*org.scion.thing.conf' || { echo "FAIL diagnose: the fixes are not used"; exit 1; }
echo "# mine" > "$P"; if scion diagnose --fix "$A" >/dev/null 2>&1; then echo "FAIL diagnose: --fix over the user's profile"; exit 1; fi
[ "$(cat "$P")" = "# mine" ] || { echo "FAIL diagnose: --fix changed the user's profile"; exit 1; }
echo "OK   scion diagnose"
# the glass look: for every app, but for one
cp glass_"$([ "$(uname -m)" = x86_64 ] && echo x86_64 || echo arm64)" "$A/Contents/MacOS/Thing"
for t in "* 1:OK" "* 0:OFF" "* 1\norg.scion.thing 0:OFF" "org.scion.thing 1:OK"; do
    printf "${t%:*}\n" > "$T/config/glass"; out=$(scion "$A" 2>&1 || true); echo "$out" | grep -q "GLASS ${t##*:}" || { echo "FAIL glass: ${t%:*}"; echo "$out"; exit 1; }
done
echo "OK   the glass look, by app"
# the Linux window: an app added to it is Scion's copy, which goes away with it; the original stays
case $S in *.exe) exit 0 ;; esac
export XDG_DATA_HOME="$T/data" SDL_VIDEODRIVER=dummy SCION_LIBRARY_SHOT="$T/w.bmp"; C="$T/data/scion-apps/app-org.scion.thing/Thing.app"
cp plugins_app_"$([ "$(uname -m)" = x86_64 ] && echo x86_64 || echo arm64)" "$A/Contents/MacOS/Thing"; ln -s Thing "$A/Contents/MacOS/link"
scion library --add "$A" >/dev/null 2>&1 || true
[ -x "$C/Contents/MacOS/Thing" ] && [ -L "$C/Contents/MacOS/link" ] && grep -q "X-Scion-Path=$C" "$T"/data/applications/*.desktop || { echo "FAIL library: no copy of the app"; exit 1; }
scion uninstall org.scion.thing >/dev/null 2>&1
[ ! -e "$T/data/scion-apps/app-org.scion.thing" ] && [ -d "$T/data/scion-apps" ] && [ -x "$A/Contents/MacOS/Thing" ] || { echo "FAIL library: remove"; exit 1; }
scion install "$A" >/dev/null 2>&1; scion uninstall org.scion.thing >/dev/null 2>&1
[ -x "$A/Contents/MacOS/Thing" ] || { echo "FAIL library: uninstall deleted the user's app"; exit 1; }
echo "OK   an app added to the library"
