#!/usr/bin/env bash
# Fixture test for prod-rollback.sh with a fake gcloud and a throwaway git repo for the floors. No network, no credentials.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
S=$(dirname "$here")/prod-rollback.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git init -q "$tmp/repo"
commit() {
  git -C "$tmp/repo" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q --allow-empty -m "$1"
  git -C "$tmp/repo" rev-parse HEAD
}
before=$(commit before); floor=$(commit floor); after=$(commit after)
mkdir -p "$tmp/bin"
cat >"$tmp/bin/gcloud" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
echo "$*" >>"$FAKE/calls.log"
case "$1 $2 $3" in
  "run revisions describe") cat "$FAKE/rev-$4.json" ;;
  "artifacts docker images") cat "$FAKE/images.json" ;;
  "run services describe") cat "$FAKE/service.json" ;;
  "run services update-traffic")
    [ ! -f "$FAKE/shift-fails" ] || exit 1
    [ ! -f "$FAKE/shift-lies" ] || exit 0
    all="$*"; r=${all##*--to-revisions=}; jq -n --arg r "${r%%=*}" '{status:{traffic:[{revisionName:$r,percent:100}]}}' >"$FAKE/service.json" ;;
  *) exit 99 ;;
esac
FAKE
chmod +x "$tmp/bin/gcloud"
export PATH="$tmp/bin:$PATH" ROLLBACK_REPO="$tmp/repo" PROJECT=p REGION=r SERVICE=api REVISION=new CEILING="$tmp/ceil.json"
jq -n --arg c "$floor" '{rollback_floors:{GROUPS:{commit:$c}},unset_default:{prod:{}}}' >"$CEILING"
digest=sha256:$(printf '%064d' 1)
failed=0
bad() { echo "FAIL $*"; sed 's/^/    /' "$FAKE/out"; failed=$((failed + 1)); }
rev() {
  jq -n --arg n "$1" --arg m "$2" --arg i "repo/api@$digest" \
    '{metadata:{name:$n},spec:{containers:[{image:$i,env:(if $m=="" then [] else [{name:"FEATURE_GROUPS",value:$m}] end)}]}}' >"$FAKE/rev-$1.json"
}
# setup <commit of the baseline image> <GROUPS on the baseline> <GROUPS on the candidate>: a fresh directory per case
setup() {
  FAKE=$(mktemp -d "$tmp/case.XXXXXX"); export FAKE RUNNER_TEMP=$FAKE PROMOTE_MARKER=$FAKE/marker GITHUB_STEP_SUMMARY=$FAKE/summary
  : >"$FAKE/calls.log"; : >"$FAKE/out"; : >"$PROMOTE_MARKER"
  echo '{"baseline":"old"}' >"$FAKE/canary.json"
  rev old "$2"; rev new "$3"
  jq -n --arg d "$digest" --arg c "$1" '[{package:"repo/api",version:$d,tags:["v0.5.0","v0.5.0-"+$c]}]' >"$FAKE/images.json"
  echo '{"status":{"traffic":[{"revisionName":"new","percent":100}]}}' >"$FAKE/service.json"
}
run() { local name=$1 want=$2 rc=0; shift 2; bash "$S" "$@" >"$FAKE/out" 2>&1 || rc=$?; [ "$rc" = "$want" ] || bad "$name: exit $rc, want $want"; }
marker() { [ "$(cat "$PROMOTE_MARKER")" = "$2" ] || bad "$1: marker '$(cat "$PROMOTE_MARKER")', want '$2'"; }
says() { grep -q -- "$1" "$FAKE/out" || bad "$2"; }
no_shift() { if grep -q update-traffic "$FAKE/calls.log"; then bad "$1"; fi; }

setup "$after" on on; run "stage 100: baseline after the floor" 0 arm 100; marker armed old
setup "$floor" on on; run "stage 100: baseline at the floor" 0 arm 100
setup "$before" off off; run "stage 100: older baseline, flag off on both" 0 arm 100
setup "$before" on on; run "stage 100: baseline older than the floor" 1 arm 100; marker "not armed" ""
setup "$before" "" on; run "stage 100: the candidate turns the flag on" 1 arm 100; says GROUPS "the refusal must name the flag"
setup "$before" "" on; ALLOW_NO_ROLLBACK=true run "stage 100: accepted without a rollback" 0 arm 100; marker "forward only" none
says '::warning' "no rollback must warn"
run "recover: forward only" 1 recover; no_shift "forward only moved traffic"
setup "$before" on on; run "stage 10: the baseline still serves 90%, so it is allowed" 0 arm 10; marker armed old
says '::warning' "stage 10 must warn about stage 100"
setup "$after" on on; echo '[]' >"$FAKE/images.json"; run "a baseline whose image is gone" 1 arm 100
ALLOW_NO_ROLLBACK=true run "a baseline whose image is gone, accepted" 0 arm 100; marker "image gone" none
setup "$after" on on; echo '{}' >"$FAKE/canary.json"; run "no evidence, no baseline" 1 arm 100
setup "$after" on on; run "unknown stage" 2 arm 50

setup "$after" on on; run "nothing armed: nothing to roll back" 0 recover; no_shift "recover without a marker moved traffic"
setup "$after" on on; run arm 0 arm 100; run "recover after a failure or a cancel" 0 recover; marker recovered ""
[ "$(jq -r '.status.traffic[0].revisionName' "$FAKE/service.json")" = old ] || bad "recover must send traffic to the baseline"
setup "$after" on on; run arm 0 arm 100; run disarm 0 disarm; run "verified: recover does nothing" 0 recover
no_shift "recover after disarm moved traffic"
setup "$after" on on; run arm 0 arm 100; : >"$FAKE/shift-fails"; run "a failed rollback fails loudly" 1 recover; marker kept old
setup "$after" on on; run arm 0 arm 100; : >"$FAKE/shift-lies"; run "a rollback that did not land fails" 1 recover
[ "$failed" -eq 0 ] && echo "prod rollback fixtures passed"
