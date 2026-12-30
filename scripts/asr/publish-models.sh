#!/usr/bin/env bash
# Usage: publish-models.sh <bucket> <folder>       (owner only; needs `gcloud auth login` with write access to the bucket)
# Copies every model file of the app from Hugging Face to our bucket, where the app gets them:
#   gs://<bucket>/<first 8 of the revision>/<file>.gz, and speech_models.txt (their licences)
# <folder> keeps the downloads (about 710 MB), so that a second run does not start over. Each file is checked against the
# hash in the app first. Nothing in the bucket is ever overwritten: a new revision is a new folder, and older apps go on
# using theirs. The bucket is made by infra/terraform/modules/speech-models.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=models.sh
. "$here/models.sh"
[ $# -eq 2 ] || { sed -n '2,7p' "$0" >&2; exit 2; }
command -v gcloud >/dev/null || { echo "publish-models: gcloud is not installed" >&2; exit 1; }
folder=$2
revision=$(speech_revision)
to="gs://$1/${revision:0:8}"
mkdir -p "$folder"

# No --content-encoding: with it Cloud Storage unzips on the way, and the hash the app checks would never match.
put() {
  gcloud storage cp --no-clobber --content-type="$2" --cache-control="public, max-age=31536000, immutable" "$1" "$to/"
}

count=0
while read -r file _ _; do
  speech_fetch "$file" "$folder/$file"
  put "$folder/$file" application/gzip </dev/null
  count=$((count + 1))
done < <(speech_files)
[ "$count" -gt 0 ] || { echo "publish-models: found no file in $speech_packs" >&2; exit 1; }
put "$here/../../app/assets/licences/speech_models.txt" "text/plain; charset=utf-8"
echo "ok: $count files in $to"
