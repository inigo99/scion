#!/bin/sh
# An app is opened once: from a menu or a link, what it is to open goes to the one that runs (mw_open_running). Its links, being
# opened again, opening at login, and what scion install registers and uninstall takes away. Needs xvfb and tests/build.sh.
# Usage: SCION=bin/scion sh tests/open.sh, or with bin/scion.exe, which wine runs
cd "$(dirname "$0")/.." || exit 1
S=${SCION:-bin/scion}; S=$(cd "$(dirname "$S")" && pwd)/$(basename "$S")
command -v Xvfb >/dev/null || { echo "SKIP open: Xvfb is missing"; exit 0; }
Xvfb :93 -screen 0 800x600x24 -nolisten tcp -noreset >/dev/null 2>&1 & X=$!; T=$(mktemp -d); P=; trap 'kill $X $P 2>/dev/null; rm -rf "$T"' EXIT; sleep 1
export DISPLAY=:93 XDG_DATA_HOME="$T/data" XDG_CONFIG_HOME="$T/config"; unset SCION_OPEN
case $S in
  *.exe) W=1; run() { wine "$S" "$@"; }; again() { SCION_OPEN=1 wine "$S" "$@"; } ;;
  *) W=; run() { "$S" "$@"; }; again() { "$S" open "$@"; } ;;
esac
A="$T/Links.app"; mkdir -p "$A/Contents/MacOS"; cp out/tests/links_"$([ "$(uname -m)" = x86_64 ] && echo x86_64 || echo arm64)" "$A/Contents/MacOS/Links"
echo '<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Links</string><key>CFBundleIdentifier</key><string>org.scion.links</string>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key><array><string>scion-test</string><string>https</string></array></dict></array></dict></plist>' > "$A/Contents/Info.plist"
fail() { echo "FAIL open: $1"; [ -f "$T/out" ] && cat "$T/out"; exit 1; }
wait_for() { for i in $(seq 100); do [ "$(grep -c "$1" "$T/out")" -ge "${2:-1}" ] && return; sleep 0.2; done; fail "no \"$1\""; }
echo x > "$T/a file.txt"
if [ -z "$W" ]; then
  run install "$A" >/dev/null || fail install; D="$T/data/applications/scion-org.scion.links.desktop"
  grep -q '^MimeType=.*x-scheme-handler/scion-test;' "$D" && ! grep -q 'handler/https' "$D" && grep -q '^Exec=.* open .* %U$' "$D" || { cat "$D"; fail "the menu entry"; }
else
  run install "$A" >/dev/null 2>&1; run_reg() { k=$1; shift; wine reg query "HKCU\\Software\\$k" "$@" 2>/dev/null | tr -d "\r"; }
  run_reg 'Classes\scion-test\shell\open\command' /ve | grep -q 'Links.app" "%1"' || fail "the link's registry key"
fi
run "$A" scion-test:first >"$T/out" 2>/dev/null & P=$!
wait_for READY; wait_for 'LINK scion-test:first'; grep -q '^LOGIN 0 1 1 0' "$T/out" || fail "opening at login"
again "$A" 'scion-test://two?x=1&y=%20' >/dev/null 2>&1; wait_for 'LINK scion-test://two?x=1&y=%20'
again "$A" "$T/a file.txt" >/dev/null 2>&1; wait_for 'FILE .*/a file.txt'
again "$A" >/dev/null 2>&1; wait_for AGAIN
again "$A" other:thing >/dev/null 2>&1; wait_for AGAIN 2
[ "$(grep -c READY "$T/out")" = 1 ] || fail "it was started twice"
again "$A" scion-test:end >/dev/null 2>&1; wait $P
LINKS_KEEP=1 LINKS_HANDLER=1 run "$A" scion-test:end >"$T/out" 2>/dev/null; grep -q '^EVENT' "$T/out" && grep -q '^LINK scion-test:end' "$T/out" || fail "the Apple event handler"
if [ -z "$W" ]; then
  L="$T/config/autostart/scion-org.scion.links.desktop"; grep -q '^Exec=.* open .*Links.app"$' "$L" || fail "the autostart entry"
  run uninstall org.scion.links >/dev/null; [ ! -e "$L" ] && [ ! -e "$D" ] || fail "uninstall leaves the entries"
else
  run_reg 'Microsoft\Windows\CurrentVersion\Run' /v scion.org.scion.links | grep -q 'scionw.exe" ".*Links.app"' || fail "the Run entry"
  run uninstall org.scion.links >/dev/null 2>&1
  run_reg 'Microsoft\Windows\CurrentVersion\Run' /v scion.org.scion.links 2>&1 | grep -q scionw && fail "uninstall leaves the Run entry"
  run_reg 'Classes\scion-test' 2>&1 | grep -q shell && fail "uninstall leaves the link"
fi
# its window closed, and opened again: a new document, or a word about its icon
B="$T/Notes.app"; mkdir -p "$B/Contents/MacOS"; cp out/tests/reopen_"$([ "$(uname -m)" = x86_64 ] && echo x86_64 || echo arm64)" "$B/Contents/MacOS/Notes"
notes() { echo "<plist version=\"1.0\"><dict><key>CFBundleExecutable</key><string>Notes</string><key>CFBundleIdentifier</key><string>org.scion.notes$1</string>$2</dict></plist>" > "$B/Contents/Info.plist"; }
notes 1 '<key>CFBundleDocumentTypes</key><array><dict><key>CFBundleTypeName</key><string>note</string><key>CFBundleTypeRole</key><string>Editor</string><key>CFBundleTypeExtensions</key><array><string>note</string></array><key>NSDocumentClass</key><string>Note</string></dict></array>'
run "$B" >"$T/out" 2>/dev/null & P=$!; wait_for '^WINDOWS 0'; again "$B" >/dev/null 2>&1; wait_for '^WINDOWS 1 Untitled'; kill $P; wait $P 2>/dev/null
notes 2; REOPEN_ICON=1 run "$B" >"$T/out" 2>/dev/null & P=$!; wait_for '^WINDOWS 0'; again "$B" >/dev/null 2>&1; wait_for '^NOTIFIED .*next to the clock'; kill $P; wait $P 2>/dev/null
if [ -n "$W" ] && command -v xdotool >/dev/null; then   # one that hangs: Scion offers to close it (Return: yes) and opens it again
  REOPEN_HANG=1 run "$B" >"$T/hung" 2>/dev/null & H=$!; for i in $(seq 100); do grep -q '^WINDOWS 0' "$T/hung" && break; sleep 0.2; done; sleep 1
  again "$B" >"$T/out" 2>/dev/null & P=$!
  for i in $(seq 60); do sleep 0.5; w=$(xdotool search --onlyvisible --name '^Scion$' | tail -1); [ -z "$w" ] || { xdotool windowfocus "$w"; xdotool key Return; break; }; done
  wait_for '^WINDOWS 0'; wait $H; kill $P; wait $P 2>/dev/null
fi
echo "OK   an app opened again, its links, opening at login"
