#!/usr/bin/env bash
# Usage: check-rules-closed.sh <file.rules...>
# Refuses security rules that allow anything. The app never talks to Firestore or Storage itself: the API does, with an identity that
# rules do not apply to. So a rules deploy cannot break a release, needs no rollback, and only one change could do harm: opening them.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: $0 <file.rules...>" >&2; exit 2; }
for f in "$@"; do
  # Comments out, all on one line, one statement per `allow`.
  allows=$(tr -d '\r' <"$f" | sed 's|//.*||' | tr '\n' ' ' | sed 's|/\*[^*]*\*/| |g' | grep -oE 'allow[^;]*;' || true)
  [ -n "$allows" ] || { echo "FAIL: $f has no allow statement" >&2; exit 1; }
  if grep -vE '^allow[[:space:]]+[a-z, ]+:[[:space:]]*if[[:space:]]+false[[:space:]]*;$' <<<"$allows" >&2; then
    echo "FAIL: $f allows something (above). Clients must not read or write directly" >&2; exit 1
  fi
  echo "$f: closed"
done
