#!/usr/bin/env bash
# Offline fixtures, no release credentials.
set -euo pipefail
check=$(cd "$(dirname "$0")/../checks" && pwd)/check-release-evidence.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sha=$(printf 'a%.0s' {1..40})
image=sha256:$(printf 'b%.0s' {1..64})
android=sha256:$(printf 'c%.0s' {1..64})
record=$(jq -n --arg sha "$sha" --arg image "$image" --arg android "$android" '{
  tag:"v1.0.0",sha:$sha,image_digest:$image,android_digest:$android,run_id:42,approved:true,
  reviewer:"reviewer",devices_passed:true,crash_readable:true,
  device_record:"test/1",crash_record:"test/2",retention_record:"test/3",auth_record:"test/4",migrations_record:"test/5"}')
jq -n --arg sha "$sha" '{id:42,run_attempt:1,head_sha:$sha,head_branch:"v1.0.0",event:"push",
 path:".github/workflows/release-prod.yml",status:"completed",conclusion:"success"}' > "$tmp/run"
echo '{"jobs":[{"run_id":42,"name":"Send the Android Dart and Rust symbols to Crashlytics","status":"completed","conclusion":"success"}]}' > "$tmp/jobs"
jq -n --arg digest "$android" '{artifacts:[{name:"android-aab-v1.0.0-attempt-1",expired:false,digest:$digest}]}' > "$tmp/artifacts"
verify() {
  local stage=$1 evidence=$2
  PROD_RELEASE_EVIDENCE="$evidence" bash "$check" "$stage" v1.0.0 "$sha" "$image" "$tmp/run" "$tmp/jobs" "$tmp/artifacts"
}
verify 10 "$record"
verify 100 "$record"
# Stage 10 does not require real-phone evidence yet (signed AAB hits the main URL until traffic moves).
stage10_only=$(jq '.devices_passed=false | del(.device_record)' <<<"$record")
verify 10 "$stage10_only"
# Partial re-run of a failed symbols job increments run_attempt while the signed bundle stays attempt-1.
jq '.run_attempt=2' "$tmp/run" > "$tmp/run.rerun"
mv "$tmp/run.rerun" "$tmp/run"
verify 10 "$stage10_only"
verify 100 "$record"
jq '.run_attempt=1' "$tmp/run" > "$tmp/run.reset"
mv "$tmp/run.reset" "$tmp/run"

reject() {
  local stage=$1 evidence=$2 label=$3
  if verify "$stage" "$evidence" >/dev/null 2>&1; then echo "unexpected pass (stage $stage): $label"; exit 1; fi
}
reject 50 "$record" 'invalid stage'
reject 10 '' empty
reject 100 '' empty
reject 100 "$record $record" multiple
reject 100 "$stage10_only" 'stage 100 without device evidence'
for filter in '.tag="v1.1.0"' '.sha="other"' '.image_digest=.android_digest' '.android_digest=.image_digest' \
 '.run_id=43' '.crash_readable=false' 'del(.auth_record)' \
 'del(.migrations_record)' 'del(.retention_record)' '.approved=false'; do
  reject 10 "$(jq "$filter" <<<"$record")" "$filter"
  reject 100 "$(jq "$filter" <<<"$record")" "$filter"
done
for filter in '.devices_passed=false' '.devices_passed="true"' '.device_record=" "' 'del(.device_record)'; do
  reject 100 "$(jq "$filter" <<<"$record")" "$filter"
done
for file in run jobs artifacts; do
  cp "$tmp/$file" "$tmp/original"
  case $file in
    run) filters=('.path="ci.yml"' '.head_branch="main"' '.conclusion="failure"');;
    jobs) filters=('.jobs=[]' '.jobs[0].conclusion="skipped"');;
    artifacts) filters=(
      '.artifacts[0].expired=true'
      '.artifacts[0].name="unsigned"'
      '.artifacts[0].name="android-aab-v1.1.0-attempt-1"'
      '.artifacts[0].name="android-aab-v1.0.0-attempt-0"'
      '.artifacts[0].name="android-aab-v1.0.0-attempt-1x"'
    );;
  esac
  for filter in "${filters[@]}"; do
    jq "$filter" "$tmp/original" > "$tmp/$file"
    reject 10 "$record" "$filter"
    reject 100 "$record" "$filter"
  done
  cp "$tmp/original" "$tmp/$file"
done
echo "Release evidence fixtures passed."
