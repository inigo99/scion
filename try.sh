S=$PWD/bin/scion
sudo apt-get install -y strace llvm-18 >/dev/null 2>&1
for k in b; do echo "::group::install $k"; $S install $k.dmg 2>&1 | tail -5; echo "::endgroup::"; done
shot() { import -window root $1.png; convert $1.png -resize 1000x -colors 48 -depth 8 PNG8:$1-s.png; echo "IMG $1 $(stat -c %s $1-s.png)"; [ $(stat -c %s $1-s.png) -gt 1500 ] && base64 -w 3000 $1-s.png | sed "s/^/B64 $1 /"; }
run() { n=$1; app=$2; shift 2; echo "::group::RUN $n $*"; env SCION_ERR=1 "$@" timeout -k 2 40 $S "$app" > $n.txt 2>&1 & sleep 30; shot $n; wait $!; echo "rc $?"; cut -c1-260 $n.txt | awk '!s[$0]++' | head -150; echo "::endgroup::"; }
x=$(find $HOME /opt a -maxdepth 7 -name '*.app' 2>/dev/null | grep -iE "/bbedit\.app$" | head -1); n=BBEdit; B="$x/Contents/MacOS/BBEdit"
echo "::group::missing $n"; python3 tests/missing_symbols.py "$x" x86_64 -v 2>&1 | cut -c1-200 | head -2500; echo "::endgroup::"
sudo sysctl -w vm.max_map_count=9000000; run $n "$x"; run ${n}G "$x" SCION_GUARD=1; run ${n}T "$x" SCION_TOLERANT=1; run ${n}W "$x" SCION_TEST_GUI=22 SCION_TEST_VIEWS=1; run ${n}A "$x" SCION_ARCH=arm64
echo "::group::DBG"; for i in 1 2 3 4 5 6 7 8 9 10; do echo "== try $i"; timeout -k 2 12 $S "$x" > d.txt 2>&1; echo "rc $?"; grep -a "\[dbg\]\|signal\|Segm\|^  " d.txt | cut -c1-220 | head -240; done; echo "::endgroup::"
echo "::group::FILES"; timeout -k 2 40 strace -f -e trace=file -o st.txt $S "$x" > /dev/null 2>&1; grep -E "Library|BBEdit/" st.txt | grep -v "/lib/\|dmg-.*Frameworks\|openat.*= [0-9]" | cut -c1-260 | awk '{$1="";print}' | uniq | tail -150; echo "::endgroup::"
echo "::group::REQ"; A=$(grep -m1 -o "requirement descriptor 0x[0-9a-f]*" BBEdit.txt | sed 's/.*0x//'); SCION_TRACE=1 timeout 20 $S "$x" 2>&1 | grep " x86_64 at 0x" > im.txt; echo "want $A"
W=$(grep -m1 -o "witness table at 0x[0-9a-f]*" BBEdit.txt | sed 's/.*0x//'); python3 wit.py "$B" "$W"
SCION_TRACE=1 timeout 20 $S "$x" 2>&1 | grep -a "unimplemented\|x86_64 at 0x" | grep -v "OBJC_\|_nw_" | cut -c1-900 | grep -v FoundationModels | head -150
P="$x/Contents"; F=$(find "$P" -name "BuiltInLanguages.plist" | head -1); echo "$F"; file "$F"; plutil -lint "$F" 2>&1; python3 -c "import plistlib,sys;d=plistlib.load(open(sys.argv[1],\"rb\"));print(type(d),len(d))" "$F"; python3 -c "
import re,sys,collections
t=open(sys.argv[1]).read(); print(len(t), collections.Counter(re.findall('<[^>]{0,24}>?',t)).most_common(400)[:60]); print(set(re.findall('&[^;]{0,12};?',t))); print(set(c for c in t if ord(c)<32 or ord(c)>126))
for m in re.finditer('<!--.*?-->',t,re.S):
    if '\\n' in m[0] or '>' in m[0][:-3]: print(repr(m[0][:200]))
" "$F" | cut -c1-3000
echo ==LM; head -12 "$HOME/Library/Logs/BBEdit/Language Module Errors.log"; echo ==RL; tail -40 $HOME/Library/Logs/BBEdit/BBEditRunLog-localhost.txt; echo ==UT;  tail -40 $HOME/Library/Logs/BBEdit/UnixToolUtils.log
llvm-nm-18 --arch=x86_64 -u "$B" 2>/dev/null | grep -E 'T[qLlnb]$|Mp$' | head -150; echo "::endgroup::"
