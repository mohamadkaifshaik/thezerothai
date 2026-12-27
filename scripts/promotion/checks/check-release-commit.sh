#!/usr/bin/env bash
# Usage: check-release-commit.sh <sha> <compare.json> <runs.json>
# release-prod.yml and promote-prod.yml act only on a commit that is on main and that passed the whole of CI. A tag can point at
# any commit, and ci.yml does not run on a push to main: a pull request run tests another commit (main squash-merges) and
# skips the job groups the change does not need. So a release needs a run of ci.yml started by hand on exactly this commit,
# which runs every group (Actions > CI > Run workflow).
#   compare.json  gh api repos/<owner>/<repo>/compare/main...<sha>
#   runs.json     gh api "repos/<owner>/<repo>/actions/workflows/ci.yml/runs?head_sha=<sha>&event=workflow_dispatch&per_page=100"
# The newest such run decides. Exit 0: go on. Exit 1: refuse. Exit 2: usage.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"
[ $# -eq 3 ] || { echo "usage: $0 <sha> <compare.json> <runs.json>" >&2; exit 2; }
sha=$1
[[ $sha =~ ^[0-9a-f]{40}$ ]] || { echo "FAIL: the commit must be a 40-hex SHA" >&2; exit 2; }
need_tool jq
need_file "$2"
need_file "$3"
refuse() { echo "::error::Refusing to release ${sha:0:7}: $*" >&2; exit 1; }

# `behind` or `identical` relative to main: every commit up to this one is on main.
status=$(jqr '.status // "missing"' "$2" 2>/dev/null) || status=unreadable
case $status in
  behind | identical) ;;
  *) refuse "the commit is not on main (compare status: $status). Tag a commit of main." ;;
esac

run=$(jq -c --arg sha "$sha" '[.workflow_runs[] | select(.head_sha == $sha and .event == "workflow_dispatch"
  and ((.path // "") | startswith(".github/workflows/ci.yml")))] | sort_by(.created_at) | last // empty' "$3" 2>/dev/null) \
  || refuse "cannot read the list of CI runs."
[ -n "$run" ] || refuse "no full CI run on this commit. Start one (Actions > CI > Run workflow, on this tag or on main while it is at this commit), wait until it is green, then re-run this workflow."
result=$(jqr 'if .status == "completed" then .conclusion else .status end' <<<"$run")
[ "$result" = "success" ] || refuse "the newest full CI run on this commit is '$result' ($(jqr '.html_url' <<<"$run")). It must be green; then re-run this workflow."
echo "ok: ${sha:0:7} is on main and passed the full CI ($(jqr '.html_url' <<<"$run"))"
