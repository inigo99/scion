#!/bin/sh
# Makes sure cargo is there (rustup, minimal profile) with the standard library of each target given: what src/build.sh
# needs to build scion-readers (src/readers, Rust) for Windows (x86_64-pc-windows-gnu) and Android (aarch64-linux-android).
# Usage: scripts/rust-targets.sh [TARGET...]
set -e
if ! command -v rustup >/dev/null 2>&1; then
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  [ -z "$GITHUB_PATH" ] || echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"
  PATH=$HOME/.cargo/bin:$PATH
fi
[ $# = 0 ] || rustup target add "$@"
cargo --version
