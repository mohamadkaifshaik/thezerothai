#!/usr/bin/env bash
# Fixture test for deploy-media-screen.sh with a stateful fake gcloud. No network, no credentials.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
S=$(dirname "$here")/deploy-media-screen.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
# State: service.json (traffic), rev-<name>.json. `services update` makes revision ms-new, tagged candidate, without traffic.
cat >"$tmp/bin/gcloud" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
echo "$*" >>"$FAKE/calls.log"
s=$FAKE/service.json
edit() { jq "$@" "$s" >"$s.tmp" && mv "$s.tmp" "$s"; }
case "$1 $2 $3" in
  "run services list") if [ ! -f "$FAKE/absent" ]; then echo media-screen; fi ;;
  "run services describe") cat "$s" ;;
  "run revisions describe") cat "$FAKE/rev-$4.json" ;;
  "run services update")
    [ ! -f "$FAKE/update-fails" ] || { echo "ERROR: revision not ready" >&2; exit 1; }
    for a in "$@"; do case $a in --image=*) img=${a#--image=} ;; esac; done
    [ ! -f "$FAKE/wrong-image" ] || img=repo/media-screen@sha256:$(printf '%064d' 9)
    # Cloud Run keeps the digest and drops the tag of <repo>:<tag>@<digest>
    r=${img%@*}; case ${r##*/} in *:*) img=${r%:*}@${img##*@} ;; esac
    ready=True; [ ! -f "$FAKE/not-ready" ] || ready=False
    jq -n --arg i "$img" --arg r "$ready" \
      '{metadata:{name:"ms-new"},spec:{containers:[{image:$i}]},status:{conditions:[{type:"Ready",status:$r}]}}' >"$FAKE/rev-ms-new.json"
    edit '.status.latestCreatedRevisionName = "ms-new" | .status.traffic += [{revisionName:"ms-new",tag:"candidate"}]' ;;
  "run services update-traffic")
    case "$*" in
      *--to-latest*)
        edit '.status.traffic = [{revisionName:.status.latestCreatedRevisionName,percent:100,tag:"candidate"}]'
        [ ! -f "$FAKE/shift-fails" ] || { echo "ERROR: shift" >&2; exit 1; } ;;
      *--to-revisions=*) all="$*"; r=${all##*--to-revisions=}; r=${r%%=*}; edit --arg r "$r" '.status.traffic = [{revisionName:$r,percent:100}]' ;;
    esac ;;
  "artifacts docker tags") [ ! -f "$FAKE/tag-fails" ] ;;
  *) echo "fake gcloud: unhandled: $*" >&2; exit 99 ;;
esac
FAKE
chmod +x "$tmp/bin/gcloud"
export PATH="$tmp/bin:$PATH" PROJECT=p REGION=asia-south1
old=repo/media-screen@sha256:$(printf '%064d' 1)
new=repo/media-screen@sha256:$(printf '%064d' 2)
failed=0
bad() { echo "FAIL $*"; sed 's/^/    /' "$FAKE/out"; failed=$((failed + 1)); }
# A fresh directory per case; each argument is a switch of the fake gcloud above.
setup() {
  FAKE=$(mktemp -d "$tmp/case.XXXXXX"); MEDIA_SCREEN_STATE=$FAKE/state; export FAKE MEDIA_SCREEN_STATE
  : >"$FAKE/calls.log"; : >"$FAKE/out"
  local f; for f in "$@"; do : >"$FAKE/$f"; done
  echo '{"status":{"latestCreatedRevisionName":"ms-old","traffic":[{"revisionName":"ms-old","percent":100,"latestRevision":true}]}}' >"$FAKE/service.json"
  jq -n --arg i "$old" '{metadata:{name:"ms-old"},spec:{containers:[{image:$i}]},status:{conditions:[{type:"Ready",status:"True"}]}}' >"$FAKE/rev-ms-old.json"
}
run() { # run <name> <want-exit> <want-serving-revision> [args...]
  local name=$1 want=$2 serving=$3 rc=0 got; shift 3
  bash "$S" "$@" >"$FAKE/out" 2>&1 || rc=$?
  [ "$rc" = "$want" ] || bad "$name: exit $rc, want $want"
  got=$(jq -r '[.status.traffic[] | select(.percent == 100)][0].revisionName' "$FAKE/service.json")
  [ "$got" = "$serving" ] || bad "$name: serving $got, want $serving"
}
called() { grep -q -- "$1" "$FAKE/calls.log"; }
not_called() { if called "$1"; then bad "$2"; fi; }

setup; IMAGE=repo/media-screen:latest run "a tag, not a digest, is refused" 1 ms-old
not_called "services update" "a refused image must change nothing"
setup absent; IMAGE=$new run "no service yet: skipped" 0 ms-old
not_called "services update" "a missing service must not be updated"

setup; IMAGE=$new run "a ready revision takes the traffic" 0 ms-new
called "services update media-screen .*--image=$new .*--no-traffic --tag=candidate" || bad "the new revision must start without traffic"
[ "$(cat "$FAKE/state")" = ms-old ] || bad "the previous revision must be recorded"
not_called "docker tags" "no registry tag unless asked"
run "rollback restores the previous revision" 0 ms-old rollback
: >"$FAKE/calls.log"; run "a second rollback does nothing" 0 ms-old rollback
not_called "update-traffic" "rollback without a recorded revision must not touch traffic"

setup update-fails; IMAGE=$new run "a revision that does not start: the old one serves" 1 ms-old
setup not-ready; IMAGE=$new run "a revision that is not Ready gets no traffic" 1 ms-old
not_called "update-traffic" "a revision that is not Ready must not get traffic"
setup wrong-image; IMAGE=$new run "another image than the one asked for gets no traffic" 1 ms-old
setup shift-fails; IMAGE=$new run "a failed shift goes back" 1 ms-old

setup; IMAGE=$old run "the image already serves: nothing to do" 0 ms-old
not_called "services update" "a serving image must not be deployed again"
setup; jq '.status.latestCreatedRevisionName = "ms-tf"' "$FAKE/service.json" >"$FAKE/s" && mv "$FAKE/s" "$FAKE/service.json"
IMAGE=$old run "same image, but Terraform made a newer revision: deployed" 0 ms-new

setup; IMAGE=$new SERVING_TAG=true run "the serving tag protects the image" 0 ms-new
called "docker tags add $new repo/media-screen:serving" || bad "the serving image must be tagged"
# ko prints <repo>:<tag>@<digest>, which is what deploy-dev.yml passes (seen 2026-12-27: the first run refused its own image).
tagged=repo/media-screen:$(printf 'a%.0s' {1..40})@${new#*@}
setup; IMAGE=$tagged SERVING_TAG=true run "an image address with a tag and a digest" 0 ms-new
called "docker tags add $new repo/media-screen:serving" || bad "the registry tag must go on the repository, not on repo:tag"
setup; IMAGE=repo/media-screen:v1@${old#*@} run "with a tag, the image already serves: nothing to do" 0 ms-old
not_called "services update" "the tag must not hide that the image already serves"
setup; IMAGE=host:5000/p/media-screen@${new#*@} SERVING_TAG=true run "a registry port is not a tag" 0 ms-new
called "docker tags add host:5000/p/media-screen@${new#*@} host:5000/p/media-screen:serving" || bad "the port must stay in the repository"
setup tag-fails; IMAGE=$new SERVING_TAG=true run "a failed tag only warns" 0 ms-new
grep -q '::warning' "$FAKE/out" || bad "a failed tag must warn"
[ "$failed" -eq 0 ] && echo "media-screen deploy fixtures passed"
