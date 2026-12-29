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
  PROD_RELEASE_EVIDENCE="$1" bash "$check" v1.0.0 "$sha" "$image" "$tmp/run" "$tmp/jobs" "$tmp/artifacts"
}
verify "$record"
reject() {
  if verify "$1" >/dev/null 2>&1; then echo "unexpected pass: $2"; exit 1; fi
}
reject '' empty
reject "$record $record" multiple
for filter in '.tag="v1.1.0"' '.sha="other"' '.image_digest=.android_digest' '.android_digest=.image_digest' \
 '.run_id=43' '.crash_readable=false' '.devices_passed="true"' '.device_record=" "' 'del(.auth_record)' \
 'del(.migrations_record)' 'del(.retention_record)' '.approved=false'; do
  reject "$(jq "$filter" <<<"$record")" "$filter"
done
for file in run jobs artifacts; do
  cp "$tmp/$file" "$tmp/original"
  case $file in
    run) filters=('.path="ci.yml"' '.head_branch="main"' '.conclusion="failure"' '.run_attempt=2');;
    jobs) filters=('.jobs=[]' '.jobs[0].conclusion="skipped"');;
    artifacts) filters=('.artifacts[0].expired=true' '.artifacts[0].name="unsigned"');;
  esac
  for filter in "${filters[@]}"; do
    jq "$filter" "$tmp/original" > "$tmp/$file"
    reject "$record" "$filter"
  done
  cp "$tmp/original" "$tmp/$file"
done
echo "Release evidence fixtures passed."
