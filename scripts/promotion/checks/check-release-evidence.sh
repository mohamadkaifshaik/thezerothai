#!/usr/bin/env bash
# Read-only check, used at both stages. Never print the protected evidence.
# Arguments: stage (10|100), tag, commit, verified Cloud Run digest, run, jobs and artifacts JSON.
set -euo pipefail
[ "$#" -eq 7 ] || exit 2
refuse() {
  echo "::error::Missing or mismatched production evidence. See releases/README.md." >&2
  exit 1
}
[[ $1 =~ ^(10|100)$ && $2 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $3 =~ ^[0-9a-f]{40}$ && $4 =~ ^sha256:[0-9a-f]{64}$ ]] || refuse
jq -es --arg stage "$1" --arg tag "$2" --arg sha "$3" --arg image "$4" \
  --slurpfile runs "$5" --slurpfile jobs "$6" --slurpfile artifacts "$7" '
  def reference: type == "string" and test("[^[:space:]]");
  def succeeded: .status == "completed" and .conclusion == "success";
  ("android-aab-" + $tag + "-attempt-") as $aab_prefix |
  length == 1 and ($runs|length) == 1 and ($jobs|length) == 1 and ($artifacts|length) == 1 and (
    .[0] as $e | $runs[0] as $run |
    $e.tag == $tag and $e.sha == $sha and $e.image_digest == $image and
    $e.approved == true and ($e.reviewer|reference) and
    ($stage != "100" or ($e.devices_passed == true and ($e.device_record|reference))) and
    ($e.crash_record|reference) and
    ($e.migrations_record|reference) and ($e.retention_record|reference) and ($e.auth_record|reference) and
    $e.crash_readable == true and
    ($e.android_digest | type == "string" and test("^sha256:[a-f0-9]{64}$")) and
    ($e.run_id | type == "number" and . > 0 and floor == .) and $e.run_id == $run.id and
    $run.path == ".github/workflows/release-prod.yml" and
    ($run.event == "push" or $run.event == "workflow_dispatch") and
    $run.head_sha == $sha and $run.head_branch == $tag and ($run|succeeded) and
    any($jobs[0].jobs[]; .run_id == $run.id and
        .name == "Send the Android Dart and Rust symbols to Crashlytics" and succeeded) and
    any($artifacts[0].artifacts[];
        (.name | startswith($aab_prefix) and (ltrimstr($aab_prefix) | test("^[1-9][0-9]*$"))) and
        .expired == false and .digest == $e.android_digest)
  )' <<<"${PROD_RELEASE_EVIDENCE:-}" >/dev/null 2>&1 || refuse
echo "Verified release evidence (stage $1), candidate image, symbols and signed Android artifact."
