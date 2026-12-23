#!/usr/bin/env bash
# Tests wait-firestore-indexes.sh with a fake gcloud and a fake sleep: no network, no credentials, no waiting.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
script=$(dirname "$here")/wait-firestore-indexes.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cat >"$tmp/bin/gcloud" <<'S'
#!/usr/bin/env bash
case "$*" in
  *"composite list"*) cat "$FAKE/composite.json" ;;
  *"fields list"*) cat "$FAKE/fields.json" ;;
  *) echo "unexpected: gcloud $*" >&2; exit 9 ;;
esac
S
# Each wait promotes the next answer, so a build can finish while the script polls.
cat >"$tmp/bin/sleep" <<'S'
#!/usr/bin/env bash
if [ -f "$FAKE/fields.next.json" ]; then mv "$FAKE/fields.next.json" "$FAKE/fields.json"; fi
S
chmod +x "$tmp/bin/gcloud" "$tmp/bin/sleep"
export FAKE=$tmp PATH=$tmp/bin:$PATH

ready='[{"state":"READY"}]'
building='[{"state":"CREATING"}]'
field() { printf '[{"name":"settings/digestMode","indexConfig":{"indexes":[{"queryScope":"COLLECTION_GROUP","state":"%s"}]}},{"name":"exempt","indexConfig":{}},{"name":"ttl","ttlConfig":{"state":"ACTIVE"}}]' "$1"; }
failed=0
check() { # <name> <want-exit>
  bash "$script" some-project >"$tmp/out" 2>&1
  local rc=$?
  if [ "$rc" != "$2" ]; then
    echo "FAIL $1: exit $rc, want $2"
    sed 's/^/    /' "$tmp/out"
    failed=1
  fi
}

echo "$ready" >"$tmp/composite.json"
field READY >"$tmp/fields.json"
check "everything ready" 0

field CREATING >"$tmp/fields.json"
check "a single-field index still building stops the promotion" 1

field CREATING >"$tmp/fields.json"
field READY >"$tmp/fields.next.json"
check "a single-field index that finishes while waiting" 0

echo "$building" >"$tmp/composite.json"
field READY >"$tmp/fields.json"
check "a composite index still building stops the promotion" 1

[ "$failed" = 0 ] && echo "wait-indexes: all passed"
exit "$failed"
