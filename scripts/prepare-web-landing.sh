#!/usr/bin/env bash
set -euo pipefail

# Moves Flutter's generated web entry (index.html) to app.html and places the
# static brand landing page (landing.html) at index.html so Firebase Hosting
# serves `/` as instant static HTML while `**` rewrites (/welcome, /home, /plans,
# etc.) boot the Flutter web app cleanly.
WEB_OUT="${1:-app/build/web}"

if [[ ! -f "${WEB_OUT}/index.html" ]]; then
  echo "prepare-web-landing: missing ${WEB_OUT}/index.html (run flutter build web first)" >&2
  exit 1
fi
if [[ ! -f "${WEB_OUT}/landing.html" ]]; then
  echo "prepare-web-landing: missing ${WEB_OUT}/landing.html" >&2
  exit 1
fi

cp "${WEB_OUT}/index.html" "${WEB_OUT}/app.html"
cp "${WEB_OUT}/landing.html" "${WEB_OUT}/index.html"
echo "prepare-web-landing: / -> landing.html (index.html), SPA routes -> app.html"
