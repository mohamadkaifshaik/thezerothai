#!/usr/bin/env bash
# Builds the web binding of the MLS core: crypto/dzmls_web -> app/web/mls/{dzmls_web.js,dzmls_web_bg.wasm}.
# The output is a build artifact (gitignored), loaded by app/web/mls_worker.js. Run from anywhere; it works from the
# repo root. Needs the wasm32-unknown-unknown target for the toolchain in crypto/rust-toolchain.toml and the
# wasm-bindgen CLI at exactly the version the crate pins. wasm-opt (Binaryen) makes the file smaller: at exactly the
# version below, or not installed at all (a warning here; an error with WASM_OPT_REQUIRED=1, which CI sets).
set -euo pipefail

WASM_BINDGEN_VERSION="0.2.130"
# Not a preference: 108 (what Ubuntu 24.04 installs) writes a file that no browser can start, and nothing in this build
# would notice. Bump it together with .github/actions/setup-rust, and run the browser tests in crypto/README.md.
WASM_OPT_VERSION="120"

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out="${root}/app/web/mls"

if ! command -v wasm-bindgen >/dev/null 2>&1; then
  echo "build-web: wasm-bindgen CLI not found. Install it: cargo install wasm-bindgen-cli --version ${WASM_BINDGEN_VERSION} --locked" >&2
  exit 1
fi
installed="$(wasm-bindgen --version | awk '{print $2}')"
if [ "${installed}" != "${WASM_BINDGEN_VERSION}" ]; then
  echo "build-web: wasm-bindgen CLI is ${installed}, but crypto/dzmls_web pins ${WASM_BINDGEN_VERSION}. The CLI and the crate must match: cargo install wasm-bindgen-cli --version ${WASM_BINDGEN_VERSION} --locked --force" >&2
  exit 1
fi

if command -v wasm-opt >/dev/null 2>&1; then
  # "wasm-opt version 120 (version_120)", or without the part in brackets.
  installed="$(wasm-opt --version | awk '{print $3}')"
  if [ "${installed}" != "${WASM_OPT_VERSION}" ]; then
    echo "build-web: wasm-opt is ${installed:-an unknown version}, but this script pins ${WASM_OPT_VERSION}. Another version can write a file that does not start. Install it: https://github.com/WebAssembly/binaryen/releases/tag/version_${WASM_OPT_VERSION}" >&2
    exit 1
  fi
fi

# --lib: only the web binding, never the dzmls test-vector generator or the tests. `cargo rustc --crate-type cdylib`
# instead of `cargo build`: the crate also declares an rlib (so tests/web.rs can link it), and cargo skips LTO for a
# unit that emits an rlib. Building only the cdylib here makes the profile's `lto = true` take effect.
(cd "${root}/crypto" && cargo rustc -p dzmls_web --lib --release --locked --target wasm32-unknown-unknown --crate-type cdylib)

mkdir -p "${out}"
wasm-bindgen \
  --target no-modules \
  --no-typescript \
  --out-dir "${out}" \
  --out-name dzmls_web \
  "${root}/crypto/target/wasm32-unknown-unknown/release/dzmls_web.wasm"

wasm="${out}/dzmls_web_bg.wasm"
if command -v wasm-opt >/dev/null 2>&1; then
  wasm-opt -Oz --enable-bulk-memory --enable-nontrapping-float-to-int --enable-sign-ext --enable-mutable-globals --strip-debug --strip-producers -o "${wasm}.opt" "${wasm}"
  mv "${wasm}.opt" "${wasm}"
elif [ "${WASM_OPT_REQUIRED:-}" = "1" ]; then
  echo "build-web: wasm-opt not found in CI; install Binaryen wasm-opt for -Oz size optimization" >&2
  exit 1
else
  echo "build-web: warning: wasm-opt not found; skipping -Oz post-pass" >&2
fi
raw="$(wc -c <"${wasm}" | tr -d ' ')"
gz="$(gzip -9 -c "${wasm}" | wc -c | tr -d ' ')"
echo "build-web: ${out}/dzmls_web.js, dzmls_web_bg.wasm"
echo "build-web: wasm ${raw} bytes raw, ${gz} bytes gzip"
