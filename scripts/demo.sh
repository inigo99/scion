#!/bin/sh
# Records the README's demo: macOS apps running side by side on the native Linux host, in a virtual X display.
#   scripts/demo.sh   -> out/demo/demo.gif, demo.mp4, screenshot.png and library-linux.png (the window of apps)
# Needs bin/ and out/tests (docs/building.md, tests/build.sh), Xvfb, openbox, xsetroot, xdotool, dbus-daemon and
# ffmpeg. It shows the apps of tests/apps/fetch.sh that are there (.github/workflows/demo.yml fetches them) and a Metal
# window; they open first, each moved to its place, and then DEMO_SECONDS (12) are recorded.
set -e
cd "$(dirname "$0")/.."
S=$PWD/bin/scion O=$PWD/out/demo D=:77 W=1600 H=900
mkdir -p "$O"; rm -f "$O"/*
Xvfb $D -screen 0 ${W}x${H}x24 -nolisten tcp >/dev/null 2>&1 & X=$!
export DISPLAY=$D; sleep 1
openbox >/dev/null 2>&1 & sleep 1
xsetroot -solid '#24303c'; xdotool mousemove $W $H
DBUS_SESSION_BUS_ADDRESS=$(dbus-daemon --session --fork --print-address=1) && export DBUS_SESSION_BUS_ADDRESS
cd out/tests
run() {   # run X Y ENV... -- ARGS: starts one app, if it is there, and moves its window to X,Y
  x=$1 y=$2; shift 2; e=; while [ "$1" != -- ]; do e="$e $1"; shift; done; shift
  [ -e "$1" ] || { echo "skipping $1 (not there)"; return; }
  log="$O/$(basename "$1" .app).log"
  env $e "$S" "$@" >"$log" 2>&1 &
  w=$(timeout 120 xdotool search --sync --onlyvisible --pid $! 2>/dev/null | head -1) || true
  sleep 2   # an app may open more than one window (Hex Fiend does): all of them go to the same place
  if [ -n "$w" ]; then for w in $(xdotool search --onlyvisible --pid $!); do xdotool windowmove "$w" $x $y; done; echo "$1: windows at $x,$y"
  else echo "$1: no window; its output:"; head -c 3000 "$log"; echo; xdotool search --onlyvisible --name . getwindowname %@ 2>/dev/null | head; fi
}
# (Whisky opens too, but first asks to be moved to /Applications, over an empty window)
run 620 30 -- apps/PureMac.app                                # SwiftUI (its arm64 half, translated, takes longer to draw)
run 30 30 -- "apps/Hex Fiend.app" sample.bin                  # AppKit, a document
run 30 380 -- window_x86_64                                   # a spinning cube in a Metal window (CAMetalLayer, Vulkan)
sleep 3
xdotool search --onlyvisible --name "^window_x86_64$" windowraise 2>/dev/null || true   # apps that activate late come forward
sleep 1
ffmpeg -loglevel error -f x11grab -framerate 15 -video_size ${W}x${H} -i $D -t "${DEMO_SECONDS:-12}" -c:v libx264 -preset ultrafast -qp 0 "$O/raw.mkv"
ffmpeg -loglevel error -sseof -1 -i "$O/raw.mkv" -frames:v 1 "$O/screenshot.png"
# the window of apps (scion library), with the icons of the real apps: installed into a scratch menu, drawn once at 2x
# (SCION_LIBRARY_SHOT); install.log says which ones had an icon
XDG_DATA_HOME=$(mktemp -d) && export XDG_DATA_HOME
for a in "Hex Fiend" PureMac Itsycal Whisky "Reminders MenuBar" eul; do [ -d "apps/$a.app" ] && "$S" install "apps/$a.app" >>"$O/install.log" 2>&1; done
SCION_SCALE=2 SCION_LIBRARY_SHOT="$O/library.bmp" "$S" library && ffmpeg -loglevel error -i "$O/library.bmp" "$O/library-linux.png" && rm "$O/library.bmp"
grep -h "installed\|icon:" "$O/install.log" || true
pkill -f "$S" || true; kill $X || true
# the GIF: 10 frames a second, 1200 pixels wide, its own palette; the MP4 for the site and social posts
ffmpeg -loglevel error -i "$O/raw.mkv" -vf "fps=10,scale=1200:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" "$O/demo.gif"
ffmpeg -loglevel error -i "$O/raw.mkv" -c:v libx264 -crf 28 -pix_fmt yuv420p -movflags +faststart "$O/demo.mp4"
rm "$O/raw.mkv"
ls -l "$O"
