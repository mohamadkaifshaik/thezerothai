#!/usr/bin/env bash
# Usage: firebase-deploy.sh <what> <project>      e.g. firebase-deploy.sh firestore:rules,firestore:indexes my-project
# `firebase deploy --only <what>`, up to 3 tries: a dropped connection to Google's token service once ended a deploy between the API and the
# web app. Deploying the same thing again changes nothing, so a retry is safe. Run it from the repository root, where firebase.json is.
# FIREBASE_DEPLOY_DELAY: seconds before the second try, doubled before the third (default 10).
set -euo pipefail
[ $# -eq 2 ] && [ -n "$1" ] && [ -n "$2" ] || { echo "usage: firebase-deploy.sh <what> <project>" >&2; exit 2; }
delay=${FIREBASE_DEPLOY_DELAY:-10}
for try in 1 2 3; do
  if firebase deploy --only "$1" --project "$2" --non-interactive; then exit 0; fi
  [ "$try" = 3 ] || { echo "::warning::firebase deploy --only $1 failed (try $try of 3); trying again in ${delay}s"; sleep "$delay"; delay=$((delay * 2)); }
done
echo "::error::firebase deploy --only $1 failed 3 times"
exit 1
