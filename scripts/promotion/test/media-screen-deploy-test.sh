#!/usr/bin/env bash
# Fixture test for deploy-media-screen.sh with a fake gcloud. No network, no credentials.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
S=$(dirname "$here")/deploy-media-screen.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
cat >"$tmp/bin/gcloud" <<'FAKE'
#!/usr/bin/env bash
echo "$*" >>"$FAKE/calls.log"
case "$1 $2 $3" in
  "run services list") [ -f "$FAKE/exists" ] && echo media-screen; exit 0 ;;
  "run services update") [ -f "$FAKE/update-fails" ] && { echo "ERROR: revision not ready" >&2; exit 1; }; exit 0 ;;
esac
exit 3
FAKE
chmod +x "$tmp/bin/gcloud"
export PATH="$tmp/bin:$PATH" FAKE="$tmp" PROJECT=p REGION=asia-south1
digest=sha256:$(printf '%064d' 0)
failed=0
check() { # check <name> <want-exit> <want-update-calls>
  local rc=0; : >"$tmp/calls.log"
  bash "$S" >"$tmp/out" 2>&1 || rc=$?
  local n; n=$(grep -c 'run services update' "$tmp/calls.log")
  if [ "$rc" != "$2" ] || [ "$n" != "$3" ]; then echo "FAIL $1: exit $rc (want $2), updates $n (want $3)"; sed 's/^/    /' "$tmp/out"; failed=$((failed + 1)); fi
}
IMAGE=repo/api:latest check "a tag, not a digest, is refused" 1 0
IMAGE=repo/api@$digest check "no service yet: skipped" 0 0
touch "$tmp/exists"
IMAGE=repo/api@$digest check "service exists: image updated" 0 1
grep -q -- "--image=repo/api@$digest" "$tmp/calls.log" || { echo "FAIL the update must pass the digest"; failed=$((failed + 1)); }
touch "$tmp/update-fails"
IMAGE=repo/api@$digest check "a failed revision fails the step" 1 1
[ "$failed" -eq 0 ]
