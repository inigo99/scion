#!/bin/sh
# Presses real keys (XTEST) of a Spanish keyboard layout and checks the text a field gets: a dead key and its letter, a
# letter of the layout, AltGr, a shifted number, and Ctrl+A over all of it. What tests that inject input into a window
# cannot see; and a global hot key. For the native Linux host (Wine loses dead keys on a virtual display). Needs xvfb, xdotool, setxkbmap and
# the programs of tests/build.sh.
cd "$(dirname "$0")/.." || exit 1
SCION=${SCION:-$PWD/bin/scion}
for t in Xvfb xdotool setxkbmap; do command -v $t >/dev/null || { echo "SKIP keyboard: $t is missing"; exit 0; }; done
Xvfb :91 -screen 0 800x600x24 -nolisten tcp -noreset >/dev/null 2>&1 & X=$!; trap 'kill $X' EXIT; sleep 1
export DISPLAY=:91
setxkbmap es
fail=0
# a global hot key, with no window of the app's in front; one that was given back must not come
for a in ${ARCHS:-x86_64 arm64}; do
  out=$(mktemp)
  "$SCION" out/tests/hotkey_$a >"$out" 2>/dev/null & P=$!
  for i in $(seq 60); do grep -q registered "$out" && break; sleep 0.2; done
  xdotool key super+shift+c; xdotool key super+shift+v; wait $P
  if [ "$(grep '^hot key' "$out" | tr '\n' ' ')" = "hot key 7 down 0 hot key 7 up 0 " ]; then echo "OK   global hot key ($a)"; else echo "FAIL global hot key ($a):"; cat "$out"; fail=1; fi
  rm -f "$out"
done
for a in ${ARCHS:-x86_64 arm64}; do
  out=$(mktemp)
  "$SCION" out/tests/typed_$a 8 >"$out" 2>/dev/null & P=$!
  for i in $(seq 60); do grep -q READY "$out" && break; sleep 0.2; done; sleep 1
  xdotool mousemove 300 300
  w=$(xdotool search --onlyvisible --name '.*' 2>/dev/null | tail -1); [ -z "$w" ] || xdotool windowfocus "$w" 2>/dev/null; sleep 0.3
  # keycodes: 48 dead acute, 38 a, 47 ntilde, 108 AltGr, 11 the 2 key, 50 Shift, 16 the 7 key, 54 c
  k() { xdotool key "$1"; sleep 0.05; }
  k 48; k 38; k 47; xdotool keydown 108; k 11; xdotool keyup 108; xdotool keydown 50; k 16; xdotool keyup 50
  xdotool keydown 50; k 48; xdotool keyup 50; k 30; k 54
  wait $P
  got=$(sed -n 's/^TYPED "\(.*\)".*/\1/p' "$out"); rm -f "$out"
  if [ "$got" = "áñ@/üc" ]; then echo "OK   keyboard layout, dead keys, AltGr ($a)"; else echo "FAIL keyboard ($a): \"$got\", not \"áñ@/üc\""; fail=1; fi
done
exit $fail
