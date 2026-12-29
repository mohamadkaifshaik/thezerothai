#!/usr/bin/env bash
# Fixture tests for the promotion scripts. No network, no credentials. Variants are made from the committed
# fixtures with jq, so the committed files stay small and contain only fake uids.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
p=$(dirname "$here")
fx=$here/fixtures
ceil=$p/flag-ceiling.json
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
failed=0

# expect <name> <want-exit> <command...>   (stdout+stderr are checked for allowlist uid leaks)
expect() {
  local name=$1 want=$2
  shift 2
  bash "$@" >"$tmp/out" 2>&1
  local rc=$?
  if grep -q 'fake-uid' "$tmp/out"; then
    echo "FAIL $name: output leaked an allowlist uid"
    failed=$((failed + 1))
    return
  fi
  if [ "$rc" = "$want" ]; then
    pass=$((pass + 1))
  else
    echo "FAIL $name: exit $rc, want $want"
    sed 's/^/    /' "$tmp/out"
    failed=$((failed + 1))
  fi
}
# expect_msg <name> <want-exit> <pattern> <command...>: like expect, and the output must contain the pattern
expect_msg() {
  local name=$1 want=$2 pat=$3
  shift 3
  expect "$name" "$want" "$@"
  if ! grep -q -- "$pat" "$tmp/out"; then
    echo "FAIL $name: output lacks '$pat'"
    sed 's/^/    /' "$tmp/out"
    failed=$((failed + 1))
  fi
}
# mut <jq-filter> <fixture> <out-name>
mut() { jq "$1" "$fx/$2" | tr -d '\r' >"$tmp/$3"; }
V="$p/validate-revision.sh"
T="$p/checks/check-traffic.sh"
R="$p/resolve-rollback.sh"
G="$p/checks/check-flag-registry.sh"

# --- validate-revision
expect "revision ok" 0 "$V" "$fx/revision-ok.json" "$ceil" dev
# The real dev ceiling is on for every flag, so the mode-above-ceiling cases run against a copy that caps two flags at allowlist.
jq '.envs.dev.flags.ENGAGEMENT.mode = "allowlist" | .envs.dev.flags.MEDIA.mode = "allowlist"' "$ceil" >"$tmp/ceil-capped"
expect "revision ok (capped ceiling)" 0 "$V" "$fx/revision-ok.json" "$tmp/ceil-capped" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_ENGAGEMENT","value":"on"}]' revision-ok.json r
expect "engagement on above an allowlist ceiling" 1 "$V" "$tmp/r" "$tmp/ceil-capped" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_MEDIA","value":"percent"}]' revision-ok.json r
expect "media percent above allowlist" 1 "$V" "$tmp/r" "$tmp/ceil-capped" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_FUTURE","value":"off"}]' revision-ok.json r
expect "unknown flag" 1 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_GRAPH_ALLOWLISTT","value":"x"}]' revision-ok.json r
expect "misspelled suffix" 1 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_QUOTES","valueSource":{"secretKeyRef":{"secret":"s","version":"1"}}}]' revision-ok.json r
expect "valueFrom flag" 1 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_REPORTS","value":"off"}]' revision-ok.json r
expect "duplicate env" 1 "$V" "$tmp/r" "$ceil" dev
mut '(.spec.containers[0].env[] | select(.name=="FEATURE_GRAPH") | .value) = "enabled"' revision-ok.json r
expect "bad mode" 1 "$V" "$tmp/r" "$ceil" dev
mut '(.spec.containers[0].env[] | select(.name=="FEATURE_ACCOUNT_LIFECYCLE_ALLOWLIST") | .value) = "fake-uid-A,fake-uid-B,fake-uid-C,fake-uid-D,fake-uid-E,fake-uid-F,fake-uid-G"' revision-ok.json r
expect "allowlist too big" 1 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_REPORTS_PERCENT","value":"5"}]' revision-ok.json r
expect "percent over ceiling" 1 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_REPORTS_PERCENT","value":"500"}]' revision-ok.json r
expect "percent over 100" 1 "$V" "$tmp/r" "$ceil" dev
mut '.metadata.annotations["autoscaling.knative.dev/maxScale"] = "10"' revision-ok.json r
expect "max instances" 1 "$V" "$tmp/r" "$ceil" dev
mut '.metadata.annotations["autoscaling.knative.dev/maxScale"] = "1"' revision-ok.json r
expect "tighter max instances is fine" 0 "$V" "$tmp/r" "$ceil" dev
mut '.metadata.annotations["autoscaling.knative.dev/maxScale"] = "0"' revision-ok.json r
expect "max instances 0 means unlimited" 1 "$V" "$tmp/r" "$ceil" dev
mut '.metadata.annotations["autoscaling.knative.dev/maxScale"] = "abc"' revision-ok.json r
expect "max instances not a number" 1 "$V" "$tmp/r" "$ceil" dev
mut 'del(.metadata.annotations["autoscaling.knative.dev/minScale"])' revision-ok.json r
expect "min instances unset" 1 "$V" "$tmp/r" "$ceil" dev
# graph/posts default to ON in dev when unset (config.go graphDefaultMode); the ceiling says on, so this passes.
mut '.spec.containers[0].env |= map(select(.name != "FEATURE_GRAPH"))' revision-ok.json r
expect "graph unset equals dev default on" 0 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env |= map(select(.name != "FEATURE_REPORTS"))' revision-ok.json r
expect "reports unset equals off" 0 "$V" "$tmp/r" "$ceil" dev
# D8: BEACONS may be on in dev while the pilot allowlist (up to 6 uids) is still set on the revision; the deploy after
# #780 failed because the on ceiling carried no allowlist cap (missing max_allowlist reads as 0).
mut '.spec.containers[0].env += [{"name":"FEATURE_BEACONS","value":"on"},{"name":"FEATURE_BEACONS_ALLOWLIST","value":"fake-uid-A,fake-uid-B,fake-uid-C"},{"name":"FEATURE_BEACONS_PERCENT","value":"0"}]' revision-ok.json r
expect "beacons on with the pilot allowlist" 0 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_BEACONS","value":"allowlist"},{"name":"FEATURE_BEACONS_ALLOWLIST","value":"fake-uid-A,fake-uid-B,fake-uid-C"}]' revision-ok.json r
expect "beacons pilot allowlist" 0 "$V" "$tmp/r" "$ceil" dev
mut '.spec.containers[0].env += [{"name":"FEATURE_BEACONS","value":"on"},{"name":"FEATURE_BEACONS_ALLOWLIST","value":"fake-uid-A,fake-uid-B,fake-uid-C,fake-uid-D,fake-uid-E,fake-uid-F,fake-uid-G"}]' revision-ok.json r
expect "beacons allowlist too big" 1 "$V" "$tmp/r" "$ceil" dev
# E2EE couplings (validate-revision.sh section 2b): every rule in pass and fail shapes, in its own file
expect_msg "e2ee coupling tests" 0 "e2ee coupling tests: [0-9][0-9]* passed, 0 failed" "$here/e2ee-coupling-test.sh"
expect "not a revision" 2 "$V" "$fx/service-ok.json" "$ceil" dev
expect "unknown env" 2 "$V" "$fx/revision-ok.json" "$ceil" staging

# --- check-traffic
expect "serving ok" 0 "$T" "$fx/service-ok.json" "$ceil" dev serving
mut '.status.traffic[0].percent = 50' service-ok.json s
expect "split traffic" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.status.traffic[0] |= (del(.revisionName) | .latestRevision = true)' service-ok.json s
expect "latestRevision" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.status.traffic[0].tag = "surprise"' service-ok.json s
expect "unexpected tag" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.status.traffic[1].percent = 5' service-ok.json s
expect "two holders" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.status.traffic = []' service-ok.json s
expect "no traffic" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.status.traffic += [{"revisionName":"api-00002-bbb","tag":"candidate"}]' service-ok.json s
expect "staged ok" 0 "$T" "$tmp/s" "$ceil" dev staged api-00002-bbb api-00001-aaa
expect "staged wrong serving" 1 "$T" "$tmp/s" "$ceil" dev staged api-00002-bbb api-00009-zzz
expect "staged missing candidate" 1 "$T" "$fx/service-ok.json" "$ceil" dev staged api-00002-bbb api-00001-aaa

# --- resolve-rollback (last-good is api-00000-zzz; its revision JSON is the ok revision renamed)
# These cases are not about floors, and the fixture image carries no commit tag: they use the committed ceiling without its
# rollback_floors, because a sticky floor (enforced whatever the flag's mode) would refuse every one of them first.
ceil_nf=$tmp/ceil-nofloors
jq 'del(.rollback_floors)' "$ceil" | tr -d '\r' >"$ceil_nf"
mut '.metadata.name = "api-00000-zzz"' revision-ok.json lg
expect "rollback ok" 0 "$R" "$fx/service-ok.json" "$tmp/lg" "$fx/images-ok.json" "$ceil_nf" dev
mut '.status.traffic |= map(select(.tag != "last-good"))' service-ok.json s
expect "no last-good tag" 1 "$R" "$tmp/s" "$tmp/lg" "$fx/images-ok.json" "$ceil_nf" dev
mut '.metadata.name = "api-00005-xxx"' revision-ok.json lg2
expect "wrong revision json" 1 "$R" "$fx/service-ok.json" "$tmp/lg2" "$fx/images-ok.json" "$ceil_nf" dev
echo '[]' >"$tmp/noimg"
expect "image deleted" 1 "$R" "$fx/service-ok.json" "$tmp/lg" "$tmp/noimg" "$ceil_nf" dev
jq '.metadata.name="api-00000-zzz" | .spec.containers[0].image = "example/api:latest"' "$fx/revision-ok.json" >"$tmp/lg4"
expect "tag-pinned image" 1 "$R" "$fx/service-ok.json" "$tmp/lg4" "$fx/images-ok.json" "$ceil_nf" dev
jq '.metadata.name="api-00000-zzz" | .spec.containers[0].env += [{"name":"FEATURE_ENGAGEMENT","value":"on"}]' "$fx/revision-ok.json" >"$tmp/lg5"
# The real dev ceiling is on for every flag: judge the over-ceiling target against the floor-free ceiling with ENGAGEMENT capped.
jq '.envs.dev.flags.ENGAGEMENT.mode = "allowlist"' "$ceil_nf" >"$tmp/ceil-nf-capped"
expect_msg "rollback target over ceiling" 1 "fails validation" "$R" "$fx/service-ok.json" "$tmp/lg5" "$fx/images-ok.json" "$tmp/ceil-nf-capped" dev

# --- resolve-rollback.sh rollback floors: a throwaway git repo with commits before, at and after the floor
fr=$tmp/floorrepo
git init -q "$fr" && git -C "$fr" config user.email t@example.invalid && git -C "$fr" config user.name t && git -C "$fr" config commit.gpgsign false
git -C "$fr" commit -q --allow-empty -m before && c_before=$(git -C "$fr" rev-parse HEAD)
git -C "$fr" commit -q --allow-empty -m floor && c_floor=$(git -C "$fr" rev-parse HEAD)
git -C "$fr" commit -q --allow-empty -m after && c_after=$(git -C "$fr" rev-parse HEAD)
git -C "$fr" checkout -q -b side "$c_before" && git -C "$fr" commit -q --allow-empty -m sideways && c_side=$(git -C "$fr" rev-parse HEAD)
git -C "$fr" checkout -q - 2>/dev/null
mut '.metadata.name = "api-00000-zzz"' revision-ok.json lg
jq --arg c "$c_floor" '.rollback_floors.PRIVATE_ACCOUNTS = {"commit": $c, "pr": 1, "reason": "test"}' "$ceil_nf" >"$tmp/ceil-floor"
# lg-pa / lg-pa-off: last-good with FEATURE_PRIVATE_ACCOUNTS allowlist / off; img <commit...>: images.json whose digest carries those tags
jq '.metadata.name = "api-00000-zzz" | .spec.containers[0].env += [{"name":"FEATURE_PRIVATE_ACCOUNTS","value":"allowlist"}]' "$fx/revision-ok.json" >"$tmp/lg-pa"
jq '.metadata.name = "api-00000-zzz" | .spec.containers[0].env += [{"name":"FEATURE_PRIVATE_ACCOUNTS","value":"off"}]' "$fx/revision-ok.json" >"$tmp/lg-pa-off"
img() { jq --argjson t "$(printf '%s\n' "$@" | jq -R . | jq -s .)" '.[0].tags += $t' "$fx/images-ok.json" >"$tmp/img-c"; }
export ROLLBACK_REPO=$fr
img "$c_before"
expect_msg "floor: flag allowlist, image before the floor, refused" 1 "older than" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
expect_msg "floor: refusal names the rollback floor" 1 "PRIVATE_ACCOUNTS rollback floor" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
img "$c_side"
expect_msg "floor: a commit on another branch is not at or after the floor" 1 "older than, or not provably after" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
img "$c_floor"
expect "floor: image exactly at the floor passes" 0 "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
img "$c_after"
expect "floor: image after the floor passes" 0 "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
img "$c_before"
expect "floor: flag off on the target, pre-floor image passes" 0 "$R" "$fx/service-ok.json" "$tmp/lg-pa-off" "$tmp/img-c" "$tmp/ceil-floor" dev
expect "floor: flag unset (code default off), pre-floor image passes" 0 "$R" "$fx/service-ok.json" "$tmp/lg" "$tmp/img-c" "$tmp/ceil-floor" dev
img "$c_before" "$c_after"
expect "floor: any commit tag before the floor refuses" 1 "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
expect_msg "floor: no commit tag, flag allowlist, refused" 1 "no commit tag" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$fx/images-ok.json" "$tmp/ceil-floor" dev
jq '.[0].tags += ["last-good", "serving", "ABCDEF", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"]' "$fx/images-ok.json" >"$tmp/img-c"
expect_msg "floor: tags that are not a full commit sha do not count" 1 "no commit tag" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
expect "floor: no commit tag but flag off, passes" 0 "$R" "$fx/service-ok.json" "$tmp/lg-pa-off" "$fx/images-ok.json" "$tmp/ceil-floor" dev
img "$(printf '%040d' 7)"
expect_msg "floor: commit unknown to the checkout, refused" 1 "older than, or not provably after" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
img "$c_after"
jq 'del(.rollback_floors)' "$tmp/ceil-floor" >"$tmp/ceil-nofloor"
expect "floor: no floors recorded, no check" 0 "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$fx/images-ok.json" "$tmp/ceil-nofloor" dev
jq '.rollback_floors.PRIVATE_ACCOUNTS.commit = "abc123"' "$tmp/ceil-floor" >"$tmp/ceil-badfloor"
expect_msg "floor: malformed floor commit, refused" 1 "not a 40-hex commit" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-badfloor" dev
jq --arg c "$(printf '%040d' 9)" '.rollback_floors.PRIVATE_ACCOUNTS.commit = $c' "$tmp/ceil-floor" >"$tmp/ceil-missing"
expect_msg "floor: floor commit not in the checkout (shallow), refused" 1 "not in the checkout" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-missing" dev
ROLLBACK_REPO=$tmp expect_msg "floor: not a git checkout at all, refused" 1 "not in the checkout" "$R" "$fx/service-ok.json" "$tmp/lg-pa" "$tmp/img-c" "$tmp/ceil-floor" dev
unset ROLLBACK_REPO
# the committed floor is well formed and the registry check accepts the extra key
expect "floor: committed ceiling floor is a 40-hex commit" 0 -c '[[ "$(jq -r .rollback_floors.PRIVATE_ACCOUNTS.commit "$0" | tr -d "\r")" =~ ^[0-9a-f]{40}$ ]]' "$ceil"
expect "floor: registry check still ok with rollback_floors" 0 "$G" "$fx/config-ok.go.txt" "$ceil"
# a floor must name a flag the ceiling knows
expect "floor: every floor flag is a registered flag" 0 -c 'jq -e ".flags as \$f | [.rollback_floors // {} | keys[] | select(startswith(\"_\")|not) | select(. as \$k | \$f | index(\$k) | not)] | length == 0" "$0" >/dev/null' "$ceil"
# plain, sticky and malformed floors in every flag mode, and the registry's floor schema check: their own file
expect_msg "rollback floor tests (plain, sticky, malformed)" 0 "rollback floor tests: [0-9]* passed, 0 failed" "$here/rollback-floors-test.sh"

# --- check-flag-registry
expect "registry ok" 0 "$G" "$fx/config-ok.go.txt" "$ceil"
grep -v '"QUOTES"' "$fx/config-ok.go.txt" >"$tmp/cfg"
expect "flag missing from code" 1 "$G" "$tmp/cfg" "$ceil"
{ cat "$fx/config-ok.go.txt"; echo '	featureNew, err := flags.LoadSpec("NEWTHING", "newthing", flags.Off)'; } >"$tmp/cfg"
expect "flag missing from ceiling" 1 "$G" "$tmp/cfg" "$ceil"
sed 's/"QUOTES", "quotes", flags.Off/"QUOTES", "quotes", flags.On/' "$fx/config-ok.go.txt" >"$tmp/cfg"
expect "code default on" 1 "$G" "$tmp/cfg" "$ceil"
echo 'x = [{ name = "FEATURE_NOPE", value = "off" }]' >"$tmp/tf"
expect "terraform unknown flag" 1 "$G" "$fx/config-ok.go.txt" "$ceil" "$tmp/tf"
echo 'x = [{ name = "FEATURE_QUOTES_PERCENT", value = "0" }]' >"$tmp/tf"
expect "terraform known flag" 0 "$G" "$fx/config-ok.go.txt" "$ceil" "$tmp/tf"

# --- review findings (PR #165 review): each was a fail-open path before the fix
jq '.envs.dev.flags.ENGAGEMENT.mode = "Off"' "$ceil" >"$tmp/ceil-typo"
mut '.spec.containers[0].env += [{"name":"FEATURE_ENGAGEMENT","value":"on"}]' revision-ok.json r
expect "ceiling mode typo (validator)" 1 "$V" "$tmp/r" "$tmp/ceil-typo" dev
expect "ceiling mode typo (registry)" 1 "$G" "$fx/config-ok.go.txt" "$tmp/ceil-typo"
sed 's/"QUOTES", "quotes", flags.Off/"QUOTES", quotesWire, flags.On/' "$fx/config-ok.go.txt" >"$tmp/cfg"
expect "LoadSpec line the parser cannot read" 1 "$G" "$tmp/cfg" "$ceil"
{ cat "$fx/config-ok.go.txt"; echo '	featureM2, err := flags.LoadSpec("MEDIA2", "media2", flags.On)'; } >"$tmp/cfg"
expect "flag name with a digit" 1 "$G" "$tmp/cfg" "$ceil"
grep -v 'graphDefaultMode = flags.Off' "$fx/config-ok.go.txt" >"$tmp/cfg"
expect "graphDefaultMode without prod override" 1 "$G" "$tmp/cfg" "$ceil"
mut '.status.observedGeneration = 4' service-ok.json s
expect "stale status" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.status.conditions = [{"type":"Ready","status":"False"}]' service-ok.json s
expect "service not ready" 1 "$T" "$tmp/s" "$ceil" dev serving
mut '.metadata.name = "api-00000-zzz"' revision-ok.json lg
jq 'map(.package = "example-docker.pkg.dev/other-proj/api/api")' "$fx/images-ok.json" >"$tmp/img-other"
expect_msg "images from another repository" 1 "no longer in Artifact Registry" "$R" "$fx/service-ok.json" "$tmp/lg" "$tmp/img-other" "$ceil_nf" dev
mut '.status.traffic[1].revisionName = "api-00001-aaa"' service-ok.json s
mut '.metadata.name = "api-00001-aaa"' revision-ok.json lg6
expect_msg "last-good is the serving revision" 1 "already serving" "$R" "$tmp/s" "$tmp/lg6" "$fx/images-ok.json" "$ceil_nf" dev

# --- check-field-overrides.sh: any change to fieldOverrides must be acknowledged on purpose
F="$p/checks/check-field-overrides.sh"
iok=$fx/indexes-ok.json
aok=$fx/field-overrides-ok.ack
expect "overrides unchanged" 0 "$F" "$iok" "$aok"
jq '.fieldOverrides += [{"collectionGroup":"posts","fieldPath":"newfield","indexes":[]}]' "$iok" >"$tmp/i"
expect "new exemption needs an ack" 1 "$F" "$tmp/i" "$aok"
jq '.fieldOverrides[0].indexes = [{"order":"ASCENDING","queryScope":"COLLECTION"}]' "$iok" >"$tmp/i"
expect "changed override needs an ack" 1 "$F" "$tmp/i" "$aok"
jq '.fieldOverrides |= .[0:1]' "$iok" >"$tmp/i"
expect "removed override needs an ack" 1 "$F" "$tmp/i" "$aok"
jq '.fieldOverrides |= reverse' "$iok" >"$tmp/i"
expect "reordered overrides are the same set" 0 "$F" "$tmp/i" "$aok"
jq '.fieldOverrides |= map({indexes, fieldPath, collectionGroup})' "$iok" | sed 's/$//' >"$tmp/i"
expect "CRLF and key order inside overrides do not matter" 0 "$F" "$tmp/i" "$aok"
jq '.indexes += [{"collectionGroup":"posts","queryScope":"COLLECTION","fields":[{"fieldPath":"x","order":"ASCENDING"}]}]' "$iok" >"$tmp/i"
expect "adding a composite index needs no ack" 0 "$F" "$tmp/i" "$aok"
printf '# no hash here
' >"$tmp/a"
expect "ack without a hash fails" 1 "$F" "$iok" "$tmp/a"
printf 'sha256=%064d
' 0 >"$tmp/a"
expect "wrong ack hash fails" 1 "$F" "$iok" "$tmp/a"
expect "missing ack file is a usage error" 2 "$F" "$iok" "$tmp/does-not-exist"
echo '{"indexes":[]}' >"$tmp/i"
expect "no fieldOverrides at all is checked too" 1 "$F" "$tmp/i" "$aok"
jq '.fieldOverrides += [.fieldOverrides[0]]' "$iok" >"$tmp/i"
expect "duplicate overrides are rejected" 1 "$F" "$tmp/i" "$aok"
echo '{"fieldOverrides":[{"collectionGroup":"x","fieldPath":"y","indexes":true}]}' >"$tmp/i"
expect "odd override shapes fail with 1, not a jq crash" 1 "$F" "$tmp/i" "$aok"
echo '{"fieldOverrides":"nope"}' >"$tmp/i"
expect "non-array fieldOverrides is rejected" 1 "$F" "$tmp/i" "$aok"
{ cat "$aok"; cat "$aok"; } >"$tmp/a"
expect "two sha256 lines in the ack are rejected" 1 "$F" "$iok" "$tmp/a"
tr 'a-f' 'A-F' <"$aok" | sed 's/SHA256=/sha256=/' >"$tmp/a"
expect "uppercase hex in the ack is rejected" 1 "$F" "$iok" "$tmp/a"
sed 's/$//' "$aok" >"$tmp/a"
expect "a CRLF ack still works" 0 "$F" "$iok" "$tmp/a"
# the file the gate checks must be the file firebase.json deploys
fbj=$p/../../firebase.json
if [ -f "$fbj" ]; then
  if [ "$(jq -r '.firestore | if type == "object" then .indexes else "multi-database" end' "$fbj" | tr -d $'')" = "firebase/firestore.indexes.json" ]; then pass=$((pass+1)); else echo "FAIL firebase.json no longer deploys firebase/firestore.indexes.json as a single database file; the fieldOverrides gate would check the wrong file"; failed=$((failed+1)); fi
fi
# the real repository files must be consistent right now
expect "repository fieldOverrides ack is current" 0 "$F" "$p/../../firebase/firestore.indexes.json" "$p/../../firebase/field-overrides.ack"

# --- deploy-dev.yml invariants (static): additive indexes only, in the right order
wf=$p/../../.github/workflows/deploy-dev.yml
if [ -f "$wf" ]; then
  code=$(grep -v '^[[:space:]]*#' "$wf" | tr -d '') # commands only; comments may mention these words
  if grep -qE -- '--force|firebase deploy[^#]*[[:space:]]-f([[:space:]]|$)' <<<"$code"$'\n'"$(grep -v '^#' "$p/firebase-deploy.sh")"; then echo "FAIL deploy-dev.yml must never pass --force/-f to firebase deploy (it would delete indexes the serving backend may need)"; failed=$((failed+1)); else pass=$((pass+1)); fi
  if ! grep -q 'promote-dev.sh' <<<"$code"; then
    pass=$((pass+1)) # the workflow does not call the orchestrator yet (PR 2a): the wiring checks below apply once it does
  else
    # Any way of invoking the script counts (bash, exec, a run block): the first mention is the promote step.
    idx=$(grep -n 'firebase-deploy.sh firestore:indexes' <<<"$code" | head -1 | cut -d: -f1); prm=$(grep -n 'promote-dev.sh' <<<"$code" | head -1 | cut -d: -f1)
    rul=$(grep -n 'firebase-deploy.sh firestore:rules' <<<"$code" | head -1 | cut -d: -f1); hos=$(grep -n 'firebase-deploy.sh hosting' <<<"$code" | head -1 | cut -d: -f1)
    if [ -n "$idx" ] && [ -n "$rul" ] && [ -n "$hos" ] && [ "$idx" -lt "$prm" ] && [ "$prm" -lt "$rul" ] && [ "$rul" -lt "$hos" ]; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml order must be indexes < promote-dev.sh < rules < hosting"; failed=$((failed+1)); fi
    # the fieldOverrides gate must run before any cloud access, and must not be conditional
    fo=$(grep -n 'check-field-overrides.sh' <<<"$code" | head -1 | cut -d: -f1); auth=$(grep -n 'google-github-actions/auth@' <<<"$code" | head -1 | cut -d: -f1)
    if [ -n "$fo" ] && [ -n "$auth" ] && [ "$fo" -lt "$auth" ]; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml must run check-field-overrides.sh before the GCP auth step"; failed=$((failed+1)); fi
    # here-strings, not pipes: under pipefail an early `grep -q` exit can SIGPIPE the first grep and flip the result
    if grep -q 'if:' <<<"$(grep -B4 'check-field-overrides.sh' <<<"$code")"; then echo "FAIL deploy-dev.yml: the fieldOverrides gate must not be conditional (no if:)"; failed=$((failed+1)); else pass=$((pass+1)); fi
    # every live-change step must be gated on the effective mode, and the recover step must exist
    gated=$(grep -c "steps.mode.outputs.dry_run == 'false'" <<<"$code" || true)
    if [ "$gated" -ge 7 ]; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml: only $gated steps are gated on dry_run == 'false' (need install, indexes, wait, stale check, recover, rules, hosting)"; failed=$((failed+1)); fi
    if [ "$(grep -c 'PROMOTE_MARKER:' <<<"$code")" -ge 2 ]; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml: both the promote step and the recover step must set PROMOTE_MARKER"; failed=$((failed+1)); fi
    if [ "$(grep -n 'timeout-minutes:' <<<"$code" | wc -l)" -ge 4 ]; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml: job, index wait, promote and recover steps must each have a timeout-minutes"; failed=$((failed+1)); fi
    if grep -q 'RECOVER: "true"' <<<"$code" && grep -q 'always()' <<<"$code"; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml must run the always() recover step (RECOVER=true)"; failed=$((failed+1)); fi
  fi
fi

# --- check-stale-commit.sh: promote a moved-on run only when every change since is in paths-ignore
S=$p/checks/check-stale-commit.sh
s1=1111111111111111111111111111111111111111
s2=2222222222222222222222222222222222222222
# cmp <file> <status> <path...>: a compare response; "old>new" is a rename
cmp() {
  local out=$1 st=$2
  shift 2
  printf '%s\n' "$@" | jq -R 'split(">") | if length == 2 then {filename: .[1], previous_filename: .[0], status: "renamed"} else {filename: .[0], status: "modified"} end' |
    jq -s --arg st "$st" '{status: $st, total_commits: 1, files: .}' >"$out"
}
expect_msg "stale: same commit promotes without compare data" 0 "is main's head" "$S" "$s1" "$s1"
cmp "$tmp/c" ahead docs/plans/x.md README.md app/README.md .claude/skills/a/SKILL.md docs/x_research/shot.png
expect_msg "stale: docs-only move promotes" 0 "only paths-ignore files" "$S" "$s1" "$s2" "$tmp/c"
cmp "$tmp/c" ahead docs/plans/x.md backend/internal/posts/service.go
expect_msg "stale: one code file refuses" 1 "1 changed path(s) outside paths-ignore" "$S" "$s1" "$s2" "$tmp/c"
cmp "$tmp/c" ahead "backend/x.go>docs/x.go"
expect "stale: a rename out of code refuses (old path counts)" 1 "$S" "$s1" "$s2" "$tmp/c"
cmp "$tmp/c" ahead firebase/firestore.rules
expect "stale: rules are not docs" 1 "$S" "$s1" "$s2" "$tmp/c"
cmp "$tmp/c" ahead docs.go
expect "stale: a docs-like name outside docs/ refuses" 1 "$S" "$s1" "$s2" "$tmp/c"
cmp "$tmp/c" diverged docs/x.md
expect_msg "stale: diverged refuses" 1 "not strictly ahead" "$S" "$s1" "$s2" "$tmp/c"
cmp "$tmp/c" behind docs/x.md
expect "stale: behind refuses" 1 "$S" "$s1" "$s2" "$tmp/c"
jq -n '{status: "ahead", files: [range(300) | {filename: "docs/f\(.).md"}]}' >"$tmp/c"
expect_msg "stale: 300 files fail closed" 1 "at most 300" "$S" "$s1" "$s2" "$tmp/c"
jq -n '{status: "ahead"}' >"$tmp/c"
expect_msg "stale: no file list refuses" 1 "no file list" "$S" "$s1" "$s2" "$tmp/c"
printf 'not json' >"$tmp/c"
expect "stale: unreadable compare data refuses" 1 "$S" "$s1" "$s2" "$tmp/c"
expect_msg "stale: moved without compare data refuses" 1 "no compare data" "$S" "$s1" "$s2"
expect "stale: a short sha is a usage error" 2 "$S" 1111 "$s2"
expect "stale: no arguments is a usage error" 2 "$S"
if [ -f "$wf" ]; then
  # the script's patterns must be exactly the workflow's on.push.paths-ignore list
  wf_pat=$(tr -d '\r' <"$wf" | awk '/^    paths-ignore:/ { on = 1; next } on && /^      - / { sub(/^      - /, ""); gsub(/"/, ""); print; next } on { exit }')
  if [ -n "$wf_pat" ] && [ "$wf_pat" = "$(bash "$S" --print-patterns)" ]; then pass=$((pass+1)); else echo "FAIL check-stale-commit.sh PATTERNS differ from deploy-dev.yml paths-ignore"; failed=$((failed+1)); fi
  if grep -q 'check-stale-commit.sh "\$SHA" "\$head"' <<<"$(grep -v '^[[:space:]]*#' "$wf")"; then pass=$((pass+1)); else echo "FAIL deploy-dev.yml must run check-stale-commit.sh in the stale-commit step"; failed=$((failed+1)); fi
fi

# --- authenticated-smoke.sh and prod-smoke.sh: their own fixture file (fake curl), run here so the required CI step covers it
# Every step that signs a smoke account in also passes the App Check debug token: without it that step fails once App Check is enforced.
for wf in deploy-dev promote-prod; do
  f=$p/../../.github/workflows/$wf.yml
  signs_in=$(grep -c '^ *SMOKE_PASSWORD: ' "$f"); sends=$(grep -c '^ *SMOKE_APP_CHECK_DEBUG_TOKEN: ' "$f")
  if [ "$signs_in" -gt 0 ] && [ "$signs_in" = "$sends" ]; then pass=$((pass+1)); else echo "FAIL $wf.yml: $signs_in steps set SMOKE_PASSWORD, $sends set SMOKE_APP_CHECK_DEBUG_TOKEN"; failed=$((failed+1)); fi
done
expect "authenticated smoke tests" 0 "$here/smoke-test.sh"
expect "bookmarks smoke tests (dev-only, W2-16)" 0 "$here/bookmarks-smoke-test.sh"
expect "features smoke tests" 0 "$here/features-smoke-test.sh"
expect "closed rules and storage tests" 0 "$here/closed-test.sh"

# --- check-until-dates.sh: a time-boxed marker must not outlive its date
U="$p/checks/check-until-dates.sh"
ud="$tmp/until"
mkdir -p "$ud/envs/prod" "$ud/.terraform"
export UNTIL_TODAY=2026-12-22
printf 'resource "x" "y" {\n  a = 1\n}\n' >"$ud/envs/prod/main.tf"
expect_msg "until: no markers pass" 0 "0 until: marker" "$U" "$ud"
printf 'a = 1 # cost-approved: ADR-0022 until:2026-12-31\n' >"$ud/envs/prod/main.tf"
expect_msg "until: future date passes" 0 "1 until: marker" "$U" "$ud"
printf 'a = 1 # cost-approved: ADR-0022 until:2026-12-22\n' >"$ud/envs/prod/main.tf"
expect "until: today passes" 0 "$U" "$ud"
printf 'a = 1 # cost-approved: ADR-0022 until:2026-12-21\n' >"$ud/envs/prod/main.tf"
expect_msg "until: past date fails" 1 "expired marker until:2026-12-21" "$U" "$ud"
printf 'a = 1 # until:2026-13-45\n' >"$ud/envs/prod/main.tf"
expect_msg "until: impossible month fails clearly" 1 "malformed marker" "$U" "$ud"
printf 'a = 1 # until:2026-02-30\n' >"$ud/envs/prod/main.tf"
expect_msg "until: 30 February fails clearly" 1 "malformed marker" "$U" "$ud"
printf 'a = 1 # until:soon\n' >"$ud/envs/prod/main.tf"
expect_msg "until: not a date fails clearly" 1 "want until:YYYY-MM-DD" "$U" "$ud"
printf 'a = 1 # until:2026-12-2\n' >"$ud/envs/prod/main.tf"
expect_msg "until: short date fails clearly" 1 "malformed marker" "$U" "$ud"
printf 'a = 1 # prose until: the date passes\n' >"$ud/envs/prod/main.tf"
expect_msg "until: followed by a space is prose, not a marker" 0 "0 until: marker" "$U" "$ud"
printf 'a = 1 # until:2026-12-31 and until:2026-12-01\n' >"$ud/envs/prod/main.tf"
expect_msg "until: a second marker on the same line is checked" 1 "expired marker until:2026-12-01" "$U" "$ud"
printf 'a = 1 # until:2026-12-21\r\n' >"$ud/envs/prod/main.tf"
expect_msg "until: CRLF file, past date fails" 1 "expired marker until:2026-12-21" "$U" "$ud"
printf 'a = 1 # until:2026-12-22\r\n' >"$ud/envs/prod/main.tf"
expect "until: CRLF file, today passes" 0 "$U" "$ud"
printf 'a = 1 # until:2020-01-01\n' >"$ud/envs/prod/terraform.tfvars.example"
printf 'a = 1\n' >"$ud/envs/prod/main.tf"
expect_msg "until: tfvars.example is scanned" 1 "terraform.tfvars.example" "$U" "$ud"
rm -f "$ud/envs/prod/terraform.tfvars.example"
printf 'a = 1 # until:2020-01-01\n' >"$ud/.terraform/provider.tf"
printf 'a = 1 # until:2020-01-01\n' >"$ud/envs/prod/notes.md"
expect "until: .terraform and other file types are ignored" 0 "$U" "$ud"
UNTIL_TODAY=2026-12-23 expect_msg "until: the date override is honoured (a day later)" 0 "0 until: marker" "$U" "$ud"
printf 'a = 1 # until:2026-12-22\n' >"$ud/envs/prod/main.tf"
UNTIL_TODAY=2026-12-23 expect "until: marker expires the day after" 1 "$U" "$ud"
UNTIL_TODAY=tomorrow expect_msg "until: a bad UNTIL_TODAY is a usage error" 2 "not a YYYY-MM-DD" "$U" "$ud"
unset UNTIL_TODAY
expect "until: missing directory is a usage error" 2 "$U" "$tmp/does-not-exist"

# --- check-ttl-before-flag.sh: the dailyStats TTL and each env's guard stay in place (F2 creator insights)
TT="$p/checks/check-ttl-before-flag.sh"
td=$tmp/ttl
mkttl() {
  rm -rf "$td"; mkdir -p "$td/modules/firestore" "$td/envs/dev" "$td/envs/prod"
  cp "$p/../../infra/terraform/modules/firestore/variables.tf" "$td/modules/firestore/"
  cp "$p/../../infra/terraform/envs/dev/main.tf" "$td/envs/dev/"
  cp "$p/../../infra/terraform/envs/prod/main.tf" "$td/envs/prod/"
}
expect "repository keeps the dailyStats TTL and guards" 0 "$TT" "$p/../../infra/terraform"
mkttl; sed -i 's/collection = "dailyStats"/collection = "dailyStatz"/' "$td/modules/firestore/variables.tf"
expect_msg "ttl: dailyStats entry renamed" 1 "daily_stats_expire_at" "$TT" "$td"
mkttl; sed -i 's/"creator_insights_ttl_guard"/"creator_insights_guard_gone"/' "$td/envs/prod/main.tf"
expect_msg "ttl: prod guard removed" 1 "envs/prod/main.tf has no" "$TT" "$td"
mkttl; sed -i 's/contains(module.firestore.ttl_collections, "dailyStats")/true/' "$td/envs/dev/main.tf"
expect_msg "ttl: dev guard no longer checks dailyStats" 1 "must allow only off" "$TT" "$td"
mkttl; printf 'module "x" {\n  ttl_fields = {}\n}\n' >>"$td/envs/dev/main.tf"
expect_msg "ttl: an env overrides ttl_fields" 1 "sets ttl_fields" "$TT" "$td"
expect "ttl: missing directory is a usage error" 2 "$TT" "$tmp/does-not-exist"

expect "candidate source and digest" 0 "$here/candidate-image-test.sh"
origin=https://api-prod-abc.run.app
PROD_API_BASE_URL=$origin expect "mobile origin matches service" 0 "$p/checks/check-mobile-origin.sh" "$origin"
PROD_API_BASE_URL='' expect "mobile origin missing" 1 "$p/checks/check-mobile-origin.sh" "$origin"
PROD_API_BASE_URL=https://other.run.app expect "mobile origin differs" 1 "$p/checks/check-mobile-origin.sh" "$origin"
RECAPTCHA_SITE_KEY=6LcAbCdEfGhIjKlMnOpQrStUvWxYz0123456789_- expect "recaptcha key present" 0 "$p/checks/check-recaptcha-site-key.sh"
RECAPTCHA_SITE_KEY='' expect "recaptcha key missing" 1 "$p/checks/check-recaptcha-site-key.sh"
RECAPTCHA_SITE_KEY='not a key' expect "recaptcha key malformed" 1 "$p/checks/check-recaptcha-site-key.sh"
# Keys audit K-4: the iOS build gate
IC="$p/checks/check-ios-crypto.sh"
fio="$p/../../app/lib/core/crypto/crypto_engine_factory_io.dart"
printf 'if (Platform.isAndroid || Platform.isIOS) return NativeCryptoEngine();\n' >"$tmp/factory-ios.dart"
printf 'if (isAndroid) return NativeCryptoEngine();\n' >"$tmp/factory-android.dart"
jq '.envs.prod.flags.E2EE_REQUIRED.mode = "off" | .envs.prod.flags.E2EE_CLAIM.mode = "off"' "$ceil" | tr -d '\r' >"$tmp/ceil-noreq"
jq '.envs.prod.flags.E2EE_REQUIRED.mode = "off" | .envs.prod.flags.E2EE_CLAIM.mode = "allowlist"' "$ceil" | tr -d '\r' >"$tmp/ceil-claim"
jq 'del(.envs.prod.flags.E2EE_CLAIM)' "$ceil" | tr -d '\r' >"$tmp/ceil-noclaim"
expect_msg "ios gate: the committed app and ceiling refuse the build" 1 "no iOS build while the app has no MLS engine on iOS" "$IC" "$fio" "$ceil"
expect "ios gate: an engine on iOS lets the build through" 0 "$IC" "$tmp/factory-ios.dart" "$ceil"
expect "ios gate: prod cannot require encryption" 0 "$IC" "$tmp/factory-android.dart" "$tmp/ceil-noreq"
expect_msg "ios gate: the claim alone holds it" 1 "E2EE_CLAIM=allowlist" "$IC" "$tmp/factory-android.dart" "$tmp/ceil-claim"
expect_msg "ios gate: a missing ceiling entry fails closed" 1 "cannot judge the prod ceiling for E2EE_CLAIM" "$IC" "$tmp/factory-android.dart" "$tmp/ceil-noclaim"
expect "ios gate: a missing factory fails closed" 1 "$IC" "$tmp/nope.dart" "$ceil"
expect "billing candidate configuration" 0 "$here/billing-config-test.sh"
expect "media-screen deploy" 0 "$here/media-screen-deploy-test.sh"
# --- the order of the release workflows (static): each step named here must come before the next one
order() { # order <workflow> <fixed string>...
  local wf=$1 last=0 at code s; shift
  code=$(grep -v '^[[:space:]]*#' "$p/../../.github/workflows/$wf" | tr -d '\r')
  for s in "$@"; do
    at=$(awk -v s="$s" -v last="$last" 'NR > last && index($0, s) { print NR; exit }' <<<"$code")
    if [ -z "$at" ]; then echo "FAIL $wf: '$s' is missing or out of order"; failed=$((failed+1)); return; fi
    last=$at
  done
  pass=$((pass+1))
}
order deploy-dev.yml wait-firestore-indexes.sh "run: bash scripts/promotion/deploy-media-screen.sh" promote-dev.sh "if: always()" 'RECOVER: "true"' "if: always()" "deploy-media-screen.sh rollback" firestore:rules
order release-prod.yml check-release-commit.sh google-github-actions/auth@ "ko build"
order promote-prod.yml check-release-commit.sh google-github-actions/auth@ check-release-evidence.sh "prod-canary.sh capture" "prod-rollback.sh arm 10" \
  "bash scripts/promotion/deploy-media-screen.sh" '=10"' "prod-canary.sh record" "prod-rollback.sh disarm" "if: always()" "prod-rollback.sh recover" \
  "prod-canary.sh verify" "prod-rollback.sh arm 100" '=100"' "prod-canary.sh confirm" "prod-rollback.sh disarm" "if: always()" "prod-rollback.sh recover" \
  "firebase-deploy.sh hosting"
expect "hosting smoke" 0 "$here/hosting-smoke-test.sh"
expect "release evidence gate" 0 "$here/release-evidence-test.sh"
expect "retention evidence" 0 "$here/retention-test.sh"
expect "insights estimate reconciliation" 0 "$here/insights-estimate-test.sh"
expect "release commit gate" 0 "$here/release-commit-test.sh"
expect "prod rollback" 0 "$here/prod-rollback-test.sh"
expect "wait for composite and single-field indexes" 0 "$here/wait-indexes-test.sh"
echo "promotion fixture tests: $pass passed, $failed failed"
[ "$failed" -eq 0 ]
