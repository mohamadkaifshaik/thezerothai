#!/usr/bin/env bash
# Usage: fetch-models.sh <folder> [<file>.gz ...]
# Downloads model files of the speech engine, checked against the hashes in the app, and unzips them into <folder>, for
# the tests and the benchmark of app/rust_asr. Without names: what those tests need (Hindi and the helpers, 38 MB).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=models.sh
. "$here/models.sh"
[ $# -ge 1 ] || { sed -n '2,4p' "$0" >&2; exit 2; }
to=$1
shift
[ $# -gt 0 ] || set -- hi-mr-ur.tzf.gz silero_vad.onnx.gz tinylid.bin.gz tinypar.tpar.gz
mkdir -p "$to"
for file in "$@"; do
  speech_fetch "$file" "$to/$file"
  gunzip -c "$to/$file" >"$to/${file%.gz}"
  echo "ok: ${file%.gz}"
done
