#!/usr/bin/env bash
# Fixture test for checks/check-release-commit.sh. No network, no credentials.
set -uo pipefail
S=$(cd "$(dirname "$0")/.." && pwd)/checks/check-release-commit.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sha=$(printf 'a%.0s' {1..40})
failed=0
compare() { jq -n --arg s "$1" '{status:$s}' >"$tmp/compare.json"; }
runs() { printf '%s' "$1" | jq --arg sha "$sha" '{workflow_runs: map({head_sha:$sha,event:"workflow_dispatch",path:".github/workflows/ci.yml",status:"completed",conclusion:"success",created_at:"2026-12-27T10:00:00Z",html_url:"u"} + .)}' >"$tmp/runs.json"; }
t() { # t <name> <want-exit> <message>
  local rc=0; bash "$S" "$sha" "$tmp/compare.json" "$tmp/runs.json" >"$tmp/out" 2>&1 || rc=$?
  if [ "$rc" != "$2" ] || ! grep -q "$3" "$tmp/out"; then echo "FAIL $1: exit $rc (want $2, '$3')"; sed 's/^/    /' "$tmp/out"; failed=$((failed + 1)); fi
}
runs '[{}]'
compare behind; t "a main commit with a full green CI run" 0 "ok:"
compare identical; t "main's head" 0 "ok:"
compare ahead; t "a commit main does not have" 1 "not on main"
compare diverged; t "a side branch" 1 "not on main"
echo '{}' >"$tmp/compare.json"; t "unreadable compare" 1 "not on main"
compare behind
runs '[]'; t "no CI run" 1 "no full CI run"
runs '[{"event":"pull_request"}]'; t "a pull request run may have skipped jobs" 1 "no full CI run"
runs '[{"head_sha":"bbbb"}]'; t "another commit's run" 1 "no full CI run"
runs '[{"path":".github/workflows/other.yml"}]'; t "another workflow" 1 "no full CI run"
runs '[{"conclusion":"failure"}]'; t "red CI" 1 "failure"
runs '[{"status":"in_progress","conclusion":null}]'; t "CI still running" 1 "in_progress"
runs '[{},{"conclusion":"failure","created_at":"2026-12-27T11:00:00Z"}]'; t "the newest run decides: red" 1 "failure"
runs '[{"conclusion":"cancelled"},{"created_at":"2026-12-27T11:00:00Z"}]'; t "the newest run decides: green" 0 "ok:"
echo 'x' >"$tmp/runs.json"; t "unreadable runs" 1 "cannot read"
[ "$failed" -eq 0 ] && echo "release commit fixtures passed"
