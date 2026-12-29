#!/usr/bin/env bash
# Read-only check, used at both stages. Never print the protected evidence.
# Arguments: tag, commit, verified Cloud Run digest, run, jobs and artifacts JSON.
set -euo pipefail
[ "$#" -eq 6 ] || exit 2
refuse() {
  echo "::error::Missing or mismatched production evidence. See releases/README.md." >&2
  exit 1
}
[[ $1 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $2 =~ ^[0-9a-f]{40}$ && $3 =~ ^sha256:[0-9a-f]{64}$ ]] || refuse
jq -es --arg tag "$1" --arg sha "$2" --arg image "$3" \
  --slurpfile runs "$4" --slurpfile jobs "$5" --slurpfile artifacts "$6" '
  def reference: type == "string" and test("[^[:space:]]");
  def succeeded: .status == "completed" and .conclusion == "success";
  length == 1 and ($runs|length) == 1 and ($jobs|length) == 1 and ($artifacts|length) == 1 and (
    .[0] as $e | $runs[0] as $run |
    $e.tag == $tag and $e.sha == $sha and $e.image_digest == $image and
    $e.approved == true and ($e.reviewer|reference) and
    ($e.device_record|reference) and ($e.crash_record|reference) and
    ($e.migrations_record|reference) and ($e.retention_record|reference) and ($e.auth_record|reference) and
    $e.devices_passed == true and $e.crash_readable == true and
    ($e.android_digest | type == "string" and test("^sha256:[a-f0-9]{64}$")) and
    ($e.run_id | type == "number" and . > 0 and floor == .) and $e.run_id == $run.id and
    $run.path == ".github/workflows/release-prod.yml" and
    ($run.event == "push" or $run.event == "workflow_dispatch") and
    $run.head_sha == $sha and $run.head_branch == $tag and ($run|succeeded) and
    any($jobs[0].jobs[]; .run_id == $run.id and
        .name == "Send the Android Dart and Rust symbols to Crashlytics" and succeeded) and
    any($artifacts[0].artifacts[];
        .name == ("android-aab-" + $tag + "-attempt-" + ($run.run_attempt|tostring)) and
        .expired == false and .digest == $e.android_digest)
  )' <<<"${PROD_RELEASE_EVIDENCE:-}" >/dev/null 2>&1 || refuse
echo "Verified release evidence, candidate image, symbols and signed Android artifact."
