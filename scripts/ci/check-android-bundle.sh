#!/usr/bin/env bash
# Usage: check-android-bundle.sh <app.aab> <dart-symbols-dir> <rust-libs-dir> <mapping.txt> <speech-libs-dir>
# Checks a release app bundle, built with --obfuscate and R8, before anyone signs it (ci.yml android-build, release-prod.yml):
#   - no FFmpeg or GPL codec library;
#   - the Rust library for every ABI, 16 KB aligned on 64-bit (Android 15 devices with 16 KB pages), and stripped;
#   - what a crash report needs to be readable: the Dart symbols, the R8 mapping, and an unstripped copy of the Rust library.
# The last two hold for libdz_asr.so (speech to text) as well, unless the app was built without it: then <speech-libs-dir>
# has nothing, and the bundle must not have the library either.
set -euo pipefail
[ $# -eq 5 ] || { echo "usage: $0 <app.aab> <dart-symbols-dir> <rust-libs-dir> <mapping.txt> <speech-libs-dir>" >&2; exit 2; }
aab=$1 dart=$2 rust=$3 mapping=$4 speech=$5
failed=0
bad() { echo "::error::$*"; failed=1; }
[ -s "$aab" ] || { bad "$aab was not built"; exit 1; }
listing=$(unzip -Z1 "$aab")
if grep -E 'libavcodec\.so|libffmpegkit\.so' <<<"$listing" >/dev/null; then bad "the bundle has FFmpeg native libraries"; fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sections() { readelf -SW "$1" 2>/dev/null; }
# library <name> <folder of the unstripped copies>
library() {
  local name=$1 copies=$2 abi lib full aligns
  for abi in arm64-v8a armeabi-v7a x86_64; do
    lib=base/lib/$abi/$name
    if ! grep -qxF "$lib" <<<"$listing"; then bad "$lib is not in the bundle"; continue; fi
    unzip -p "$aab" "$lib" >"$work/$abi.so"
    echo "$lib: $(wc -c <"$work/$abi.so") bytes"
    if sections "$work/$abi.so" | grep -q ' \.debug_'; then bad "$lib still has its debug sections"; fi
    if [ "$abi" != armeabi-v7a ]; then
      aligns=$(readelf -lW "$work/$abi.so" | awk '$1 == "LOAD" {print $NF}' | sort -u)
      [ "$aligns" = 0x4000 ] || bad "$lib has LOAD segments aligned to '${aligns//$'\n'/ }', not 0x4000 (16 KB pages)"
    fi
    full=$copies/$abi/$name
    if [ ! -s "$full" ]; then bad "no unstripped $full"
    elif ! sections "$full" | grep -q ' \.debug_line'; then bad "$full has no line tables: a native crash could not be read"; fi
  done
}
library libdzmls_flutter.so "$rust"
if [ -d "$speech/arm64-v8a" ] || grep -q '/libdz_asr\.so$' <<<"$listing"; then
  library libdz_asr.so "$speech"
else
  echo "built without speech to text (no libdz_asr.so)"
fi
for abi in arm arm64 x64; do
  [ -s "$dart/app.android-$abi.symbols" ] || bad "no Dart symbols for android-$abi in $dart"
done
[ -s "$mapping" ] || bad "no R8 mapping at $mapping: the release build is not minified"
[ "$failed" = 0 ] && echo "ok: $aab"
