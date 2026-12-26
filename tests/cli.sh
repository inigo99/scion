#!/bin/bash
# Downloads the Mac versions of popular command-line programs from their authors (tests/cli.txt) and gives each a small job under Scion.
# Usage: bash tests/cli.sh [NAME...]     SCION: the scion to use (default bin/scion)   ARCH: x86_64 (default) or arm64
#        CLI_KEEP: a folder to keep the downloads in (otherwise each goes once it has run)
S=${SCION:-$PWD/bin/scion}; ARCH=${ARCH:-x86_64}; T=$(cd "$(dirname "$0")" && pwd)/cli.txt
D=${CLI_KEEP:-$(mktemp -d)}; W=$(mktemp -d); mkdir -p "$D"; ok=0 bad=0
case $ARCH in arm64) sub='s/{a}/aarch64/;s/{g}/arm64/;s/{x}/arm64/;s/{r}/arm64/;s/{b}/aarch64/;s/{t}/ARM64/;s/{m}/macos-arm64/';; *) sub='s/{a}/x86_64/;s/{g}/amd64/;s/{x}/x64/;s/{r}/x86_64/;s/{b}/x64/;s/{t}/64bit/;s/{m}/osx/';; esac
macho() { [ "$(head -c4 "$1" | od -An -tx1 | tr -d ' ')" = cffaedfe ] || [ "$(head -c4 "$1" | od -An -tx1 | tr -d ' ')" = cafebabe ]; }
export HOME=$W NO_COLOR=1 GIT_CONFIG_GLOBAL=/dev/null RESTIC_PASSWORD=x SCION_ARCH=$ARCH W
for v in $(env | grep -iE '^[a-z_]*(ca_bundle|ssl_cert)[a-z_]*=' | cut -d= -f1); do unset "$v"; done
cd "$W"; mkdir -p d/e; echo z > d/e/zed.txt; printf 'apple\nbanana\ncherry\n' > f.txt; echo '{"a":[1,2,3],"b":"x"}' > j.json; printf 'a: 1\nb: [x, y]\n' > y.yml
printf '# Hi\n\n*text*\n' > m.md; printf 'import os\nx=1\n' > p.py; printf 'def f(a):\n  print(a)\n' > q.py; printf '#!/bin/sh\necho $1\n' > s.sh; printf 'hi:\n\techo made\n' > justfile
printf '= Title\nHello' > t.typ; echo 'console.log("js", [1,2].map(x => x*2).join())' > a.js; printf 'diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1 +1 @@\n-old\n+new\n' > d.diff
while IFS= read -r line; do
  case $line in '#'*|'') continue;; esac
  n=${line%% ; *}; r=${line#* ; }; url=$(sed "$sub" <<<"${r%% ; *}"); r=${r#* ; }; cmd=${r%% ; *}; want=${r#* ; }
  known=; case $n in !*) n=${n#!}; known=1;; \?*) n=${n#\?}; [ "$OS" != Windows_NT ] || known=1;; esac   # not yet: !name anywhere, ?name on Windows
  [ $# = 0 ] || [[ " $* " == *" $n "* ]] || continue
  f="$D/$n-$ARCH"; mkdir -p "$f"; g="$f/${url##*/}"
  [ -f "$g" ] || curl -sfL --retry 3 -o "$g" "$url" || { echo "SKIP $n: no $ARCH download"; rm -rf "$f"; continue; }
  case $g in *.zip) if [ "$OS" = Windows_NT ]; then 7z x -y -o"$f" "$g" >/dev/null; else unzip -qo "$g" -d "$f"; fi;; *.tar.*|*.tgz) tar xf "$g" -C "$f";; *.bz2) bunzip2 -kc "$g" > "$f/$n";; esac
  p=$(find "$f" -type f -size +100k | while IFS= read -r x; do macho "$x" && { b=${x##*/}; [ "$b" = "$n" ] && k=0 || k=1; echo "$k ${#b} $x"; }; done | sort -n | head -1 | cut -d' ' -f3-)
  [ -n "$p" ] || { echo "SKIP $n: no Mach-O program in the download"; continue; }
  chmod +x "$p"; rm -rf d2 proj repo k o t.pdf
  P="\"$S\" \"$p\""; c=${cmd//\$\{P%\/\*\}\//"\"$S\" ${p%/*}/"}; c=${c//\$P/$P}
  t=$(date +%s%N); o=$(timeout -k 2 "${CLI_TIMEOUT:-90}" bash -c "$c" 2>&1 </dev/null); t=$((($(date +%s%N) - t) / 1000000))
  if grep -qE -- "$want" <<<"$o"; then echo "OK   $n $ARCH ($t ms)"; ok=$((ok+1)); elif [ -n "$known" ]; then echo "NOT YET $n $ARCH: $(tr '\n' ' ' <<<"$o" | tail -c 200)"
  else echo "FAIL $n $ARCH ($t ms): $(tr '\n' ' ' <<<"$o" | tail -c 300)"; bad=$((bad+1)); fi
  [ -n "$CLI_KEEP" ] || rm -rf "$f"
done < "$T"
echo "command-line programs for $ARCH: $ok work, $bad do not"
rm -rf "$W"; [ -n "$CLI_KEEP" ] || rm -rf "$D"
[ $bad = 0 ]
