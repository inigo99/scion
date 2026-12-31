#!/bin/sh
# Builds the open-source libraries that macOS ships and Mac programs link, for the guest (x86_64 + arm64), into ../out/libs,
# and copies them to ../bin/lib:
#   libicucore.A.dylib + icudt78l.dat   ICU 78 (Unicode-3.0)
#   libsqlite3.dylib                    SQLite (public domain)
#   libz.1.dylib                        zlib (Zlib)
#   libbz2.1.0.dylib                    bzip2 (bzip2-1.0.6)
#   libxml2.2.dylib                     libxml2 (MIT)
#   libquickjs.dylib                    QuickJS (MIT): not macOS's, scion's JavaScriptCore runs on it
#   libmonocypher.dylib                 Monocypher (CC0): not macOS's, scion's CryptoKit uses it
# The sources come from their projects' releases (SQLite's and bzip2's from the crates that carry them), checked by SHA-256.
# Nothing is built when ../out/libs already holds the result of this very script. Needs ../bin/lib/libSystem.B.dylib and
# libc++.1.dylib (build.sh, which runs this).
set -e
cd "$(dirname "$0")"
cc1() {  # arch source object flags...: a source is compiled only when it, or this script, is newer than its object
  a=$1; s=$2; o=$3; shift 3; c=clang; case $s in *.cpp) c=clang++;; esac
  [ -f "$o" ] && [ "$o" -nt "$s" ] && [ "$o" -nt build_libs.sh ] || $c -target $a-apple-macos11 -isysroot ../sdk/darwin -O2 -fno-stack-protector -w "$@" -c "$s" -o "$o"
}
[ "$1" != cc1 ] || { shift; cc1 "$@"; exit; }
# out/libs is kept between runs of CI without deps/libs: what the rest of the build needs is all there (quickjs.h too)
O=../out/libs; L=../bin/lib; mkdir -p $O; ALL="libicucore.A libsqlite3 libz.1 libbz2.1.0 libxml2.2 libmonocypher libquickjs"
ID=$(cat build_libs.sh icu_init.c sqlite_more.c | sha256sum | cut -c1-16)
done_() { for l in $ALL; do cp $O/$l.dylib $L/; done; cp $O/icudt78l.dat $L/; }
if [ "$(cat $O/stamp 2>/dev/null)" = "$ID" ]; then done_; exit 0; fi

D=${DEPS:-../deps}/libs; mkdir -p $D
get() {  # name url sha256
  [ -d $D/$1 ] && return
  curl -sfL --retry 3 -o $D/$1.tgz "$2"; echo "$3  $D/$1.tgz" | sha256sum -c --quiet -
  mkdir -p $D/$1.tmp; tar xzf $D/$1.tgz -C $D/$1.tmp --strip-components=1; mv $D/$1.tmp $D/$1; rm $D/$1.tgz
}
get icu https://github.com/unicode-org/icu/releases/download/release-78.2/icu4c-78.2-sources.tgz 3e99687b5c435d4b209630e2d2ebb79906c984685e78635078b672e03c89df35
get zlib https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz 9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23
get sqlite https://static.crates.io/crates/libsqlite3-sys/libsqlite3-sys-0.35.0.crate 133c182a6a2c87864fe97778797e46c7e999672690dc9fa3ee8e241aa4a9c13f
get bzip2 https://static.crates.io/crates/bzip2-sys/bzip2-sys-0.1.13+1.0.8.crate 225bff33b2141874fe80d71e07d6eec4f85c5c216453dd96388240f96e1acc14
get xml https://github.com/GNOME/libxml2/archive/refs/tags/v2.13.8.tar.gz f33a6353a80ccdb483abc3f895d4283f799b8ee9fae778da7a97b73604929138
get monocypher https://github.com/LoupVaillant/Monocypher/archive/refs/tags/4.0.2.tar.gz bc1ca30b1b2654e4e7daf2492c0d204200e55137f23fda6b7142fd7d523bd6b4
get quickjs https://github.com/quickjs-ng/quickjs/archive/refs/tags/v0.19.0.tar.gz 99e20b45dc75293abad3a795957de1a5302e16bdbc707c93550aaf20c9891baf

I=$D/icu/source; M=$D/monocypher/src; Q=$D/sqlite/sqlite3; Z=$D/zlib; B=$D/bzip2/bzip2-1.0.8; X=$D/xml
# libxml2 with everything that macOS's has (its configure script would ask a Mac)
sed -e 's/@VERSION@/2.13.8/; s/@LIBXML_VERSION_NUMBER@/21308/; s/@LIBXML_VERSION_EXTRA@//; s/@MODULE_EXTENSION@/.dylib/; s/@WITH_\(ICU\|FTP\|LZMA\|TRIO\|MEM_DEBUG\)@/0/; s/@WITH_[A-Z0-9_]*@/1/' $X/include/libxml/xmlversion.h.in > $X/include/libxml/xmlversion.h
cat > $X/config.h <<C
#define HAVE_ARPA_INET_H 1
#define HAVE_DLFCN_H 1
#define HAVE_DLOPEN 1
#define HAVE_FCNTL_H 1
#define HAVE_FTIME 0
#define HAVE_GETTIMEOFDAY 1
#define HAVE_ISASCII 1
#define HAVE_MMAP 1
#define HAVE_NETDB_H 1
#define HAVE_NETINET_IN_H 1
#define HAVE_POLL_H 1
#define HAVE_PTHREAD_H 1
#define HAVE_STAT 1
#define HAVE_STDINT_H 1
#define HAVE_SYS_SOCKET_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_UNISTD_H 1
#define XML_SOCKLEN_T socklen_t
#define XML_SYSCONFDIR "/etc"
#define SYSCONFDIR "/etc"
#define VA_LIST_IS_ARRAY 1
C
CXX="-std=c++17 -nostdinc++ -isystem ../sdk/libcxx-config -isystem ${DEPS:-../deps}/llvm-runtimes/libcxx/include -fvisibility=hidden -fvisibility-inlines-hidden"
# macOS exports ICU's C functions without the version in their names
# U_TZSET, U_TIMEZONE: libSystem's local time asks ICU for the rules of $TZ, so ICU must not ask it back while it looks for its default zone
ICU="-DU_TZSET=getpid -DU_TIMEZONE=0 -DU_DISABLE_RENAMING=1 -DU_COMBINED_IMPLEMENTATION -DU_COMMON_IMPLEMENTATION -DU_I18N_IMPLEMENTATION -DU_ATTRIBUTE_DEPRECATED= -I$I/common -I$I/i18n"
SQL="-DSQLITE_THREADSAFE=1 -DSQLITE_USE_URI=1 -DSQLITE_ENABLE_FTS3 -DSQLITE_ENABLE_FTS3_PARENTHESIS -DSQLITE_ENABLE_FTS4 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_COLUMN_METADATA \
  -DSQLITE_ENABLE_SNAPSHOT -DSQLITE_ENABLE_UNLOCK_NOTIFY -DSQLITE_ENABLE_PREUPDATE_HOOK -DSQLITE_ENABLE_SESSION -DSQLITE_ENABLE_LOCKING_STYLE=0 -DHAVE_USLEEP=1 -DSQLITE_EXTRA_INIT=scion_sqlite_init"
for a in x86_64 arm64; do
  mkdir -p $O/$a/icu $O/$a/z $O/$a/bz2 $O/$a/mono $O/$a/xml $O/$a/qjs
  for f in $I/common/*.cpp $I/i18n/*.cpp $I/stubdata/*.cpp; do echo "$a $f $O/$a/icu/$(basename $f .cpp).o $CXX $ICU"; done
  echo "$a icu_init.c $O/$a/icu/icu_init.o"
  echo "$a $Q/sqlite3.c $O/$a/sqlite3.o $SQL"; echo "$a sqlite_more.c $O/$a/sqlite_more.o -I$Q"
  for f in $Z/*.c; do echo "$a $f $O/$a/z/$(basename $f .c).o -DHAVE_UNISTD_H -DHAVE_STDARG_H"; done
  for f in blocksort bzlib compress crctable decompress huffman randtable; do echo "$a $B/$f.c $O/$a/bz2/$f.o"; done
  for f in SAX2 HTMLparser HTMLtree SAX buf c14n catalog chvalid debugXML dict encoding entities error globals hash legacy list parser parserInternals pattern relaxng schematron threads tree uri valid \
    xinclude xlink xmlIO xmlmemory xmlmodule xmlreader xmlregexp xmlsave xmlschemas xmlschemastypes xmlstring xmlunicode xmlwriter xpath xpointer nanohttp; do echo "$a $X/$f.c $O/$a/xml/$f.o -I$X -I$X/include -I$Z -D_REENTRANT"; done
  for f in quickjs dtoa libregexp libunicode; do echo "$a $D/quickjs/$f.c $O/$a/qjs/$f.o -std=gnu11 -DNDEBUG -D_GNU_SOURCE -DQUICKJS_NG_BUILD -DBUILDING_QJS_SHARED -fvisibility=hidden"; done
  echo "$a $M/monocypher.c $O/$a/mono/monocypher.o"; echo "$a $M/optional/monocypher-ed25519.c $O/$a/mono/ed25519.o -I$M"
done | xargs -P "${JOBS:-$(nproc)}" -L 1 sh build_libs.sh cc1
for a in x86_64 arm64; do
  link() { n=$1; shift; ld64.lld-18 -dylib -arch $a -platform_version macos 11.0 11.0 -install_name /usr/lib/$n.dylib -o $O/$a/$n.dylib "$@" $L/libSystem.B.dylib; }
  link libicucore.A $O/$a/icu/*.o $L/libc++.1.dylib
  link libsqlite3 $O/$a/sqlite3.o $O/$a/sqlite_more.o
  link libz.1 $O/$a/z/*.o
  link libbz2.1.0 $O/$a/bz2/*.o
  link libxml2.2 $O/$a/xml/*.o $O/$a/libz.1.dylib
  link libmonocypher $O/$a/mono/*.o
  link libquickjs $O/$a/qjs/*.o; cp $D/quickjs/quickjs.h $O/
done
for l in $ALL; do llvm-lipo-18 -create $O/x86_64/$l.dylib $O/arm64/$l.dylib -output $O/$l.dylib; done
cp $I/data/in/icudt78l.dat $O/; echo "$ID" > $O/stamp; done_
