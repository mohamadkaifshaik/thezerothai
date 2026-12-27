#!/usr/bin/env bash
# Dev-only bookmarks smoke of an API URL: signs in as a smoke account and checks that the bookmark RPCs are routed, authenticated
# and answer as the FEATURE_BOOKMARKS mode allows (the account outside an allowlist, or the flag on for everyone) on the candidate. Run by promote-dev.sh (step 4b) right after
# authenticated-smoke.sh, against the same 0% candidate and with the same credentials. It is NOT run against prod: prod-smoke.sh only
# runs authenticated-smoke.sh, which stays read-only and knows no bookmark RPC (live prod does not carry them yet).
#
#
# Usage: bookmarks-smoke.sh <base_url>
# Env (never arguments): SMOKE_EMAIL, SMOKE_PASSWORD, FIREBASE_API_KEY (public client config, not a secret), the same contract as
#   authenticated-smoke.sh, and the same optional variables (smoke-lib.sh).
# Steps (strict, fail-closed: ANY mismatch fails, like the authenticated smoke):
#   1. Exchange the App Check debug token, when there is one, and sign in.
#   2. ListBookmarks {"pageSize":20} must be 200 with 0 rows (protojson omits an empty array, so a missing `bookmarks` key is 0 rows).
#      ListBookmarks only needs FEATURE_BOOKMARKS "not globally off", and smoke account A has no bookmarks. Anything else, including a
#      400 FEATURE_DISABLED (the flag is globally off) or any row, fails at list-bookmarks.
#   3. AddBookmark with a fresh key smoke-<epoch>-bm-<4 digits> and a FIXED dummy post id must be EITHER
#      - 400 failed_precondition carrying the ErrorDetail reason FEATURE_DISABLED with metadata feature=bookmarks (the bookmarks gate,
#        not the FEATURE_POSTS one, which has no feature metadata): the flag is not on for account A. The gate runs before ANY Firestore
#        access or input check (backend/internal/engagement/server_bookmarks.go, guardBookmarks), so the answer does not depend on the post.
#      - 404 not_found: the flag is on for account A (dev runs every flag on). The dummy id 0000000000000000001 is a well-formed
#        19-digit post id (ids.ValidPostID) that no post has (Snowflake ids are far larger), so the post lookup refuses it before any
#        write (service_bookmarks.go addBookmark: validate, then resolveViewable, both before repo.Add).
#      Either way no real post is needed and nothing is ever written. Anything else (a 200, LIMIT_REACHED, another code, no ErrorDetail,
#      a 404 without the not_found Connect code) fails at add-bookmark.
# Transient answers (502/503/504, connection errors: a cold start) are retried up to 3 times with a short backoff, on every call; a
# retry resends the same key, so it is a replay. 429 is NOT retried.
# Exit codes: 0 pass, 1 smoke failure, 2 usage or environment error.
#
# The repository is PUBLIC and CI logs are public. Output is ONLY step names, HTTP status codes, the Connect error code (a-z and _
# only), the ErrorDetail reason (A-Z and _ only), the feature name (a-z, 0-9 and _ only) and a bookmark row count, ending with exactly
# `bookmarks smoke: PASS` or `bookmarks smoke: FAIL at <step>` (steps: app-check, sign-in, list-bookmarks, add-bookmark). Never printed: the
# password, the token, any response body or Connect message, the email, any uid. No tracing, no temp files: secrets live in shell
# variables and pipes only, and never in a command line (the sign-in body and the Authorization header reach curl on stdin).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"
# shellcheck source=smoke-lib.sh
. "$here/smoke-lib.sh"

usage() {
  echo "usage: bookmarks-smoke.sh <base_url>  (env: SMOKE_EMAIL SMOKE_PASSWORD FIREBASE_API_KEY)" >&2
  exit 2
}

[ "$#" -eq 1 ] || usage
base=${1%/}

smoke_env
check_url "$base" "base_url"

fail_at() {
  echo "bookmarks smoke: FAIL at $1"
  exit 1
}

# error_parts: sets $ccode (the Connect error code of $body), $reason (the reason of its first dzeroth.common.v1.ErrorDetail, without the
# ERROR_REASON_ prefix) and $feature (that detail's metadata "feature"); each is "" when absent or when $body is not the expected JSON.
# connect-go renders a detail's message as protojson under `debug`, so the enum arrives as its NAME. Every value is sanitized to a
# fixed alphabet and length before it can be printed; the Connect message and everything else in the body are never read.
ccode=""
reason=""
feature=""
error_parts() {
  local pair
  ccode=$(printf '%s' "$body" | jqr 'if type == "object" then (.code // empty | tostring) else empty end' 2>/dev/null | tr -cd 'a-z_' | head -c 40) || ccode=""
  pair=$(printf '%s' "$body" | jqr 'if type == "object" then ([.details[]? | select(.type == "dzeroth.common.v1.ErrorDetail") | .debug | select(type == "object") | "\(.reason // "")|\(.metadata.feature? // "")"] | first // empty) else empty end' 2>/dev/null) || pair=""
  reason=$(printf '%s' "${pair%%|*}" | tr -cd 'A-Z_' | head -c 48) || reason=""
  reason=${reason#ERROR_REASON_}
  feature=$(printf '%s' "${pair#*|}" | tr -cd 'a-z0-9_' | head -c 24) || feature=""
}
# describe: the one status line printed after a call that is not a plain 200.
describe() {
  echo "   HTTP $code${ccode:+ $ccode}${reason:+ reason=$reason}${feature:+ feature=$feature}"
}

sign_in

eng="$base/dzeroth.engagement.v1.EngagementService"

echo "== ListBookmarks (must be 200 with 0 rows: the smoke account has no bookmarks)"
call "$eng/ListBookmarks" '{"pageSize":20}' "$token"
if [ "$code" = "200" ]; then
  # protojson omits an empty repeated field, so a missing key is 0 rows; a present key must be an array.
  rows=$(printf '%s' "$body" | jqr 'if type == "object" and ((.bookmarks // []) | type) == "array" then (.bookmarks // []) | length else empty end' 2>/dev/null) || rows=""
  case $rows in '' | *[!0-9]*) rows="" ;; esac
  body=""
  echo "   HTTP $code rows=${rows:-?}"
  [ "$rows" = "0" ] || fail_at list-bookmarks
else
  error_parts
  body=""
  describe
  fail_at list-bookmarks
fi

# A fixed, well-formed but nonexistent post id: the cohort gate, or else the post lookup, answers before any write (see the header).
add_key="smoke-$(date +%s)-bm-$(printf '%04d' $((RANDOM % 10000)))"
echo "== AddBookmark (must be 400 failed_precondition FEATURE_DISABLED feature=bookmarks, or 404 not_found for the dummy post)"
call "$eng/AddBookmark" "$(jq -nc --arg k "$add_key" '{idempotencyKey: $k, postId: "0000000000000000001"}')" "$token"
error_parts
body=""
describe
{ [ "$code" = "400" ] && [ "$ccode" = "failed_precondition" ] && [ "$reason" = "FEATURE_DISABLED" ] && [ "$feature" = "bookmarks" ]; } ||
  { [ "$code" = "404" ] && [ "$ccode" = "not_found" ]; } || fail_at add-bookmark

echo "bookmarks smoke: PASS"
