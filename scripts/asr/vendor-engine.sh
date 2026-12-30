#!/usr/bin/env bash
# Usage: vendor-engine.sh <checkout of github.com/dkaraush/tinyasr>
# Copies the source of the speech engine into app/rust_asr/vendor/tinyasr, where the app's crate takes it from.
#
# Why a copy: the only release on crates.io (0.1.0) is under the GPL, and this repository allows no git dependencies.
# The copy is refused unless both its LICENSE and its Cargo.toml say Apache-2.0. Commit what this script writes. To take
# a newer one, delete the folder first (`git rm -r`).
set -euo pipefail
[ $# -eq 1 ] || { sed -n '2,7p' "$0" >&2; exit 2; }
from=$1
crate=$(cd "$(dirname "$0")/../../app/rust_asr" && pwd)
to=$crate/vendor/tinyasr
bad() { echo "vendor-engine: $*" >&2; exit 1; }

[ ! -e "$to" ] || bad "$to is already there; delete it first"
if [ ! -f "$from/Cargo.toml" ] || [ ! -d "$from/src" ]; then bad "$from is not the engine"; fi
if ! grep -q 'Apache License' "$from/LICENSE" 2>/dev/null || ! grep -q 'Version 2.0' "$from/LICENSE"; then
  bad "its LICENSE is not Apache-2.0"
fi
grep -qx 'license = "Apache-2.0"' "$from/Cargo.toml" || bad "its Cargo.toml does not say license = \"Apache-2.0\""
commit=$(git -C "$from" rev-parse HEAD 2>/dev/null) || bad "$from is no git checkout, so nobody could tell its version"
[ -z "$(git -C "$from" status --porcelain -- src include Cargo.toml LICENSE)" ] || bad "$from has local changes"

mkdir -p "$to"
cp -r "$from/src" "$from/include" "$from/Cargo.toml" "$from/LICENSE" "$from/README.md" "$to/"
echo "$commit" >"$to/UPSTREAM"
(cd "$crate" && cargo generate-lockfile --offline)
echo "ok: tinyasr at $commit. Next: cd app/rust_asr && cargo test --release (see its README.md)"
