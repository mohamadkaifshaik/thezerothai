#!/usr/bin/env bash
# Builds the speech engine for the browser: app/rust_asr -> app/web/asr/dz_asr.wasm, a build artifact (gitignored) that
# app/web/asr_worker.js loads. Needs the wasm32-unknown-unknown target of the toolchain in crypto/rust-toolchain.toml.
# No wasm-bindgen: the functions are plain C ones. Without the engine's source it builds nothing and says so; the app then
# shows no speech to text (app/rust_asr/README.md, "The engine").
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
out=$root/app/web/asr/dz_asr.wasm

if [ ! -f "$root/app/rust_asr/vendor/tinyasr/Cargo.toml" ]; then
  echo "speech-web: app/rust_asr/vendor/tinyasr is not there: the web app is built without speech to text (app/rust_asr/README.md)" >&2
  exit 0
fi
# Only the cdylib, as in scripts/crypto/build-web.sh: cargo skips LTO when it also makes the rlib of the tests.
(cd "$root/app/rust_asr" && cargo rustc --lib --release --locked --target wasm32-unknown-unknown --crate-type cdylib)
mkdir -p "$(dirname "$out")"
cp "${CARGO_TARGET_DIR:-$root/app/rust_asr/target}/wasm32-unknown-unknown/release/dz_asr.wasm" "$out"
echo "speech-web: $out, $(wc -c <"$out" | tr -d ' ') bytes, $(gzip -9 -c "$out" | wc -c | tr -d ' ') gzipped"
