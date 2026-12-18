#!/bin/sh
# Measures Scion's AIR -> SPIR-V translator (src/metal/air2spv) on metal2vulkan's public corpus of Metal shaders
# compiled by Apple's compiler (github.com/steelbrain/metal2vulkan, fetched at a pinned commit, never redistributed):
# every entry is translated alone and its SPIR-V checked with spirv-val. Needs llvm-20-dev, spirv-tools and Indium's
# headers (scripts/fetch-deps.sh).
#
#   scripts/air-corpus.sh            report (out/air-corpus.tsv); fails if an entry of the baseline no longer translates
#   scripts/air-corpus.sh --update   also rewrites the baseline (tests/metal/air/corpus-baseline.txt) with today's passes
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd); cd "$ROOT"
DEPS=${DEPS:-$ROOT/deps}; M2V=$DEPS/metal2vulkan; REV=2868a1c5a469ece9941a7c93ea940999e08739cd
BASE=tests/metal/air/corpus-baseline.txt; OUT=out/air-corpus.tsv
if [ "$(git -C "$M2V" rev-parse HEAD 2>/dev/null)" != $REV ]; then
  rm -rf "$M2V"; git init -q "$M2V"
  git -C "$M2V" fetch -q --depth 1 https://github.com/steelbrain/metal2vulkan.git $REV
  git -C "$M2V" -c advice.detachedHead=false checkout -q FETCH_HEAD
fi
mkdir -p out; LC=${LLVM_CONFIG:-llvm-config-20}
command -v cargo >/dev/null 2>&1 || PATH=$HOME/.cargo/bin:$PATH
cargo build -q --release --locked --manifest-path src/readers/Cargo.toml --target-dir out/rust   # metallib containers
g++ -std=c++17 -O1 -w -I"$DEPS/indium/include" -I"$DEPS/indium/private-include" -include cstdint -include stdexcept \
  -include string $($LC --cxxflags) -fno-rtti -fexceptions src/metal/air2spv/air2spv.cpp src/metal/air2spv/cli.cpp \
  out/rust/release/libscion_readers.a -L$($LC --libdir) -lLLVM-20 -Wl,-rpath,$($LC --libdir) -o out/air2spv
python3 -I tests/metal/air/corpus.py "$M2V/crates/metal2vulkan-validation/fixtures/public" \
  "$M2V/crates/metal2vulkan/tests/public_fixture_expectations_engine.tsv" out/air2spv $OUT
awk -F'\t' 'NR > 1 && $4 == "ok" { print $1 "\t" $2 }' $OUT | sort > out/air-corpus-ok.txt
[ "$1" = --update ] && cp out/air-corpus-ok.txt $BASE
lost=$(comm -23 $BASE out/air-corpus-ok.txt)
echo "$(comm -13 $BASE out/air-corpus-ok.txt | wc -l) entries translate that the baseline does not ($BASE)"
[ -z "$lost" ] || { echo "no longer translated:"; echo "$lost"; exit 1; }
