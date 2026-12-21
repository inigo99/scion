#!/bin/sh
# `scion diagnose` (native Linux host): reads a log, and runs a program that misses methods. Needs out/tests (tests/build.sh).
# Usage: SCION=bin/scion sh tests/test_diagnose.sh
set -e
cd "$(dirname "$0")/.."
S=${SCION:-bin/scion}; S=$(cd "$(dirname "$S")" && pwd)/$(basename "$S")
out=$(printf '[scion] unimplemented import: _Foo\n[msg] -[A b] (not implemented)\n[tolerant] -b to A\n[tolerant] +c to A\n' | "$S" diagnose --parse -)
echo "$out" | grep -q '| `-\[A b\]` | 2 |' || { echo "FAIL diagnose: counts"; echo "$out"; exit 1; }
echo "$out" | grep -q 'shim +\[A c\] = 0' || { echo "FAIL diagnose: shim lines"; echo "$out"; exit 1; }
echo "$out" | grep -q '`_Foo`' || { echo "FAIL diagnose: imports"; exit 1; }
cd out/tests
out=$("$S" diagnose --seconds 20 plugins_app_x86_64 2>/dev/null || true)
[ "$(uname -m)" != x86_64 ] && out=$("$S" diagnose --seconds 20 plugins_app_arm64 2>/dev/null)
echo "$out" | grep -q '`-\[Thing scionFlag\]`' || { echo "FAIL diagnose: running a program"; echo "$out"; exit 1; }
echo "$out" | grep -q '`+\[Thing scionMake\]`' || { echo "FAIL diagnose: class method marker"; echo "$out"; exit 1; }
echo "OK   scion diagnose"
