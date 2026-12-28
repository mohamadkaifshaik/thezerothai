#!/usr/bin/env bash
# Checks from outside that nobody can list the project's storage buckets without signing in, neither through Google Cloud Storage nor
# through Firebase Storage. Usage: storage-closed-smoke.sh <project id>
#
# This stands in for deploying firebase/storage.rules, which would fail: no bucket of either project is linked to Firebase Storage, so
# there is nothing for rules to apply to. Linking one in the console would open a second way in, with rules of its own; then this
# answers 200 (open rules) or 403 (closed rules), and storage.rules must be deployed from then on. No credentials; prints status codes only.
# Exit codes: 0 closed, 1 open or linked, 2 usage or no clear answer.
set -euo pipefail
[ $# -eq 1 ] && [[ $1 =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]] || { echo "usage: storage-closed-smoke.sh <project id>" >&2; exit 2; }
rc=0
ask() { curl -s -o /dev/null --max-time 15 --retry 3 --retry-delay 2 -w '%{http_code}' "$1" || true; }
# The four buckets of modules/media-buckets and Firebase's two default names.
for bucket in "$1-media-upload" "$1-media" "$1-exports" "$1-chat-media" "$1.firebasestorage.app" "$1.appspot.com"; do
  gcs=$(ask "https://storage.googleapis.com/storage/v1/b/$bucket/o?maxResults=1")
  fb=$(ask "https://firebasestorage.googleapis.com/v0/b/$bucket/o?maxResults=1")
  echo "$bucket: Cloud Storage $gcs, Firebase Storage $fb"
  case $gcs in
    401 | 403 | 404) ;;
    200) echo "::error::$bucket can be listed by anyone"; rc=1 ;;
    *) echo "::error::no clear answer from Cloud Storage for $bucket"; [ $rc = 1 ] || rc=2 ;;
  esac
  case $fb in
    400 | 404 | 412) ;; # not set up for Firebase Storage
    200) echo "::error::$bucket can be listed by anyone through Firebase Storage"; rc=1 ;;
    401 | 403) echo "::error::$bucket is linked to Firebase Storage: deploy firebase/storage.rules with the Firestore rules, then allow 403 here"; rc=1 ;;
    *) echo "::error::no clear answer from Firebase Storage for $bucket"; [ $rc = 1 ] || rc=2 ;;
  esac
done
[ $rc = 0 ] && echo "storage closed smoke: PASS"
exit $rc
