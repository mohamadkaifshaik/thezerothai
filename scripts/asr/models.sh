#!/usr/bin/env bash
# Sourced by the scripts beside it: the model files of the app, read from the one list there is,
# app/lib/core/speech/speech_packs.dart. Nothing here repeats a name, a size or a hash.
speech_packs=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/app/lib/core/speech/speech_packs.dart

# The Hugging Face revision the files are taken from.
speech_revision() { sed -n "s/^const kSpeechModelsFrom = '\([0-9a-f]\{40\}\)';$/\1/p" "$speech_packs"; }

# "<file> <bytes> <sha256>" per model, helpers included.
speech_files() {
  awk -F"'" '
    /^ *file: / { file = $2 }
    /^ *bytes: / { bytes = $0; gsub(/[^0-9]/, "", bytes) }
    /^ *sha256: / { print file, bytes, $2 }' "$speech_packs"
}

# speech_fetch <file> <where to>: downloads one and keeps it only when it is exactly the one of the list.
speech_fetch() {
  local file=$1 to=$2 size='' want=''
  read -r size want < <(speech_files | awk -v f="$file" '$1 == f { print $2, $3 }') || true
  [ -n "$want" ] || { echo "speech: $file is not in $speech_packs" >&2; return 1; }
  if [ -f "$to" ] && [ "$(sha256sum "$to" | cut -d' ' -f1)" = "$want" ]; then return 0; fi
  curl -fsSL --retry 3 --max-filesize "$size" -o "$to.part" \
    "https://huggingface.co/TelegramMessenger/TinyASR/resolve/$(speech_revision)/models/$file"
  if [ "$(sha256sum "$to.part" | cut -d' ' -f1)" != "$want" ]; then
    echo "speech: $file does not have the hash of the list (kept as $to.part to look at)" >&2
    return 1
  fi
  mv "$to.part" "$to"
}
