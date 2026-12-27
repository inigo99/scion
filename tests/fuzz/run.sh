#!/bin/sh
# Fuzzes the readers of files that come with an app (libFuzzer with ASan and UBSan, clang 18): the Mach-O loader
# (src/dyld.cpp), Info.plist and .icns (src/bundle.h, read by `scion install`), the LZFSE decoder of asset catalogs
# (src/appkit/lzfse.m), air2spv's .metallib container reader, disk images, .zip and .pkg, and what
# arrives about new versions, with an app's fonts. All but the LZFSE decoder are Rust (src/readers).
# Usage: tests/fuzz/run.sh [SECONDS per target, default 60]
# Needs clang-18, libclang-rt-18-dev and cargo; seeds come from out/tests (tests/build.sh, and tests/apps/fetch.sh for asset
# catalogs). Findings stay in out/fuzz/<target>/ (crash-*, timeout-*, oom-*): replay one with out/fuzz/<target>/fuzz FILE.
set -e
cd "$(dirname "$0")/../.."
T=${1:-60}; O=out/fuzz; CXX=${CXX:-clang++-18}; CC=${CC:-clang-18}
F="-g -O1 -fsanitize=fuzzer,address,undefined -fno-sanitize-recover=undefined"
for t in macho bundle lzfse metallib dmg unpack updates; do mkdir -p $O/$t/seeds $O/$t/corpus; done
# scion-readers (src/readers, Rust), linked by the Mach-O, bundle and metallib targets, with libFuzzer's coverage instrumentation
# (as cargo-fuzz builds it)
SANCOV="-Cpasses=sancov-module -Cllvm-args=-sanitizer-coverage-level=4 -Cllvm-args=-sanitizer-coverage-inline-8bit-counters \
  -Cllvm-args=-sanitizer-coverage-pc-table -Cllvm-args=-sanitizer-coverage-trace-compares"
H=$(rustc -vV | sed -n "s/^host: //p")   # with --target, only the library is instrumented, not the build scripts of what it uses
RUSTFLAGS="$SANCOV" cargo build -q --release --locked --target $H --manifest-path src/readers/Cargo.toml --target-dir $O/rust
$CXX $F -std=c++20 -Isrc tests/fuzz/fuzz_macho.cpp src/dyld.cpp $O/rust/$H/release/libscion_readers.a -o $O/macho/fuzz
$CXX $F -std=c++17 tests/fuzz/fuzz_bundle.cpp $O/rust/$H/release/libscion_readers.a -o $O/bundle/fuzz
$CXX $F -std=c++17 tests/fuzz/fuzz_metallib.cpp $O/rust/$H/release/libscion_readers.a -o $O/metallib/fuzz
$CXX $F -std=c++17 tests/fuzz/fuzz_dmg.cpp $O/rust/$H/release/libscion_readers.a -o $O/dmg/fuzz
$CC $F -x c -c src/appkit/lzfse.m -o $O/lzfse/lzfse.o
$CXX $F tests/fuzz/fuzz_lzfse.cpp $O/lzfse/lzfse.o -o $O/lzfse/fuzz
$CXX $F -std=c++20 tests/fuzz/fuzz_unpack.cpp $O/rust/$H/release/libscion_readers.a -o $O/unpack/fuzz
$CXX $F -std=c++20 tests/fuzz/fuzz_updates.cpp $O/rust/$H/release/libscion_readers.a -o $O/updates/fuzz
# seeds for the archive reader: the tests' Hello.zip and Hello.pkg (tests/mkarchives.py)
for f in Hello.zip Hello.pkg Hello-xz.pkg; do [ -f out/tests/$f ] && cp out/tests/$f $O/unpack/seeds/; done

# seeds: small Mach-O files (thin, chained fixups, a dylib, Go, universal), the bundles' plists (also as binary plists)
# and icons, LZFSE blocks cut out of asset catalogs, the tests' metallibs, Hello.dmg packed and as a plain disk
for f in hello_x86_64 hello_arm64 hello_chained_x86_64 hello_chained_arm64 dylib/app_x86_64 dylib/libmylib_arm64.dylib \
         runtime_x86_64 exceptions_arm64 signals_arm64; do
  [ -f out/tests/$f ] && cp out/tests/$f $O/macho/seeds/$(echo $f | tr / _)
done
[ -f out/tests/hello_x86_64 ] && [ -f out/tests/hello_arm64 ] && command -v llvm-lipo-18 >/dev/null &&
  llvm-lipo-18 -create out/tests/hello_x86_64 out/tests/hello_arm64 -output $O/macho/seeds/universal
python3 - "$O" <<'EOF'
import glob, hashlib, plistlib, sys
o = sys.argv[1]
for f in glob.glob('out/tests/**/Info.plist', recursive=True) + glob.glob('out/tests/**/*.icns', recursive=True) \
         + glob.glob('out/tests/**/*.strings', recursive=True):
    b = open(f, 'rb').read()
    if len(b) > 200000: continue
    h = hashlib.md5(f.encode()).hexdigest()[:10]
    open(f'{o}/bundle/seeds/{h}', 'wb').write(b)
    if f.endswith('.plist'):
        try: open(f'{o}/bundle/seeds/{h}.bin', 'wb').write(plistlib.dumps(plistlib.loads(b), fmt=plistlib.FMT_BINARY))
        except Exception: pass
n = 0
for car in glob.glob('out/tests/**/Assets.car', recursive=True):
    b = open(car, 'rb').read(); i = b.find(b'bvx2')
    while i >= 0 and n < 200:
        j = b.find(b'bvx$', i)
        if 0 < j - i < 200000: open(f'{o}/lzfse/seeds/s{n}', 'wb').write(b[i:j + 4]); n += 1
        i = b.find(b'bvx2', i + 4)
open(f'{o}/lzfse/seeds/lzvn', 'wb').write(b'\xe5hello\x06' + bytes(7))   # a bare LZVN stream
open(f'{o}/lzfse/seeds/raw', 'wb').write(b'bvx-\x05\x00\x00\x00hellobvx$')   # an uncompressed block
if glob.glob('out/tests/Hello.dmg'):
    import lzma
    for n in ('Hello.dmg', 'Hello.img'): open(f'{o}/dmg/seeds/{n}', 'wb').write(open(f'out/tests/{n}', 'rb').read()[:262144])
    open(f'{o}/dmg/seeds/xz', 'wb').write(b'x' + lzma.compress(b'hello hello hello' * 40))
import base64, struct
seeds = {'r': b'{"tag_name": "v1.2.0", "assets": [{"name": "scion-1.2.0-x86_64.AppImage", "size": 12, "digest": "sha256:' + b'0' * 64 + b'", "browser_download_url": "https://f/v1.2.0/scion-1.2.0-x86_64.AppImage"}, {"name": "a.zip", "browser_download_url": "https://f/a.zip"}]}',
    'a': b'<?xml?><rss><!-- x --><item><sparkle:version>200</sparkle:version><sparkle:minimumSystemVersion>12</sparkle:minimumSystemVersion><description><![CDATA[&lt;]]></description><enclosure sparkle:shortVersionString="2.0" url="https://f/a.zip?x&amp;y" length="5" sparkle:edSignature=\'AAAA\'/></item></rss>',
    'f': b'\0\1\0\0\0\1\0\0\0\0\0\0name\0\0\0\0' + struct.pack('>II', 28, 22) + struct.pack('>9H', 0, 1, 18, 3, 1, 0x409, 1, 4, 0) + b'\0A\0b', 'h': b'http://f.test/a/b.dmg?q',
    'k': base64.b64encode(bytes(64)).ljust(90, b'=') + base64.b64encode(b'X' + bytes(31))}
for k, v in seeds.items(): open(f'{o}/updates/seeds/{k}', 'wb').write(k.encode() + v)
for f in glob.glob('out/tests/**/*.metallib', recursive=True):
    b = open(f, 'rb').read()
    if len(b) <= 1048576: open(f'{o}/metallib/seeds/' + hashlib.md5(f.encode()).hexdigest()[:10], 'wb').write(b)
EOF

fail=0
for t in macho:3000000 bundle:65536 lzfse:262144 metallib:1048576 dmg:262144 unpack:1048576 updates:65536; do
  name=${t%%:*}; echo "== $name ($T s)"
  (cd $O/$name && ./fuzz -max_total_time=$T -timeout=10 -rss_limit_mb=2560 -max_len=${t#*:} corpus seeds > log 2>&1) || fail=1
  grep -E "^Done|ERROR|SUMMARY|runtime error|Test unit written" $O/$name/log || true
done
[ $fail = 0 ] && echo "fuzz: no findings" || { echo "fuzz: findings in $O/*/ (crash-*, timeout-*, oom-*)"; exit 1; }
