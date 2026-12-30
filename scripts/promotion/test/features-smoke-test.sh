#!/usr/bin/env bash
# Fixture tests for features-smoke.sh against a fake curl (test/fakebin-smoke). No network; every value below is made up.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
S=$(dirname "$here")/smoke/features-smoke.sh
export PATH="$here/fakebin-smoke:$here/fakebin:$PATH"
unset GITHUB_ACTIONS SMOKE_REFERER SMOKE_APP_CHECK_DEBUG_TOKEN FIREBASE_APP_ID APP_CHECK_URL
for f in "$here/fakebin-smoke/curl" "$here/fakebin/sleep"; do [ -x "$f" ] || { echo "FAIL: $f is not executable; refusing to run against real tools" >&2; exit 2; }; done
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
detail() { printf '{"code":"failed_precondition","message":"FAKE-MSG","details":[{"type":"dzeroth.common.v1.ErrorDetail","debug":{"reason":"ERROR_REASON_%s"}}]}' "$1"; }
bad() { echo "FAIL $*"; sed 's/^/    /' "$FAKE/out"; failed=$((failed + 1)); }
# t <name> <want-exit> <last line> [<Method> <code> <body>]...
t() {
  local name=$1 want=$2 last=$3 rc=0 sec; shift 3
  FAKE=$(mktemp -d "$tmp/c.XXXX"); export FAKE
  while [ $# -gt 0 ]; do echo "$2" >"$FAKE/feat-$1-code"; [ -z "$3" ] || printf '%s' "$3" >"$FAKE/feat-$1-body"; shift 3; done
  SMOKE_EMAIL=fake.person@example.invalid SMOKE_PASSWORD=FAKE-PW FIREBASE_API_KEY=FAKE-KEY IDENTITY_TOOLKIT_URL=http://127.0.0.1:1 \
    bash "$S" http://127.0.0.1:2 >"$FAKE/out" 2>&1 || rc=$?
  [ "$rc" = "$want" ] && [ "$(tail -n 1 "$FAKE/out")" = "$last" ] || bad "$name: exit $rc, want $want and '$last'"
  for sec in fake.person FAKE-PW FAKE-ID-TOKEN FAKE-SIGNED FAKE-MSG 0123456789abcdef; do ! grep -q "$sec" "$FAKE/out" || bad "$name printed $sec"; done
  ! grep -q -e FAKE-PW -e FAKE-ID-TOKEN "$FAKE/argv.log" || bad "$name: a secret is on a command line"
}
called() { grep -q "/$1\$" "$FAKE/argv.log"; }
PASS='features smoke: PASS'
off=$(detail FEATURE_DISABLED)

t "all on" 0 "$PASS"
[ "$(cat "$FAKE/calls")" = 8 ] || bad "all on: $(cat "$FAKE/calls") calls, want 8"
grep -q '"scheduledId":"0123456789abcdef0123456789abcdef"' "$FAKE/argv.8" || bad "the cancel must name the post that was scheduled"
# A month ahead: a cancel that is lost leaves time to act.
at=$(grep -oE '"publishAt":"[^"]*"' "$FAKE/argv.7" | cut -d'"' -f4)
days=$((($(date -d "$at" +%s) - $(date +%s)) / 86400)); [ "$days" -ge 29 ] || bad "publishAt is only $days days ahead"

t "messages off" 0 "$PASS" ListConversations 400 "$off"
grep -q 'off for this account' "$FAKE/out" || bad "off must be said"
t "posts off: nothing to cancel" 0 "$PASS" SchedulePost 400 "$off"
! called CancelScheduledPost || bad "cancelled a post that was never scheduled"
t "the account's email is not verified" 0 "$PASS" SchedulePost 400 "$(detail EMAIL_NOT_VERIFIED)"
grep -q '::warning title=Smoke account::post was not checked' "$FAKE/out" || bad "an unchecked step must warn"
# Scheduling is a Plus ability: a smoke account without Plus is refused, which is the right answer and not a broken release.
plus=$(detail SUBSCRIPTION_REQUIRED)
free='{"tier":"SUBSCRIPTION_TIER_FREE","verificationState":"VERIFICATION_STATE_NO_SUBSCRIPTION"}'
t "scheduling needs Plus and the account is Free" 0 "$PASS" GetMySubscription 200 "$free" SchedulePost 403 "$plus"
grep -q '::warning title=Smoke account::post was not checked' "$FAKE/out" || bad "an unchecked step must warn"
! called CancelScheduledPost || bad "cancelled a post that was never scheduled"
t "scheduling needs Plus and billing is off" 0 "$PASS" GetMySubscription 400 "$off" SchedulePost 403 "$plus"
t "a Plus account is refused" 1 'features smoke: FAIL at post' GetMySubscription 200 '{"tier":"SUBSCRIPTION_TIER_PLUS"}' SchedulePost 403 "$plus"
t "only scheduling may need Plus" 1 'features smoke: FAIL at timeline' GetMySubscription 200 "$free" GetHomeTimeline 403 "$plus"
t "timeline broken" 1 'features smoke: FAIL at timeline' GetHomeTimeline 500 '{"code":"internal","message":"FAKE-MSG"}'
t "an unknown refusal is a failure" 1 'features smoke: FAIL at notifications' ListNotifications 400 "$(detail PROFILE_REQUIRED)"
t "uploads cannot be signed" 1 'features smoke: FAIL at upload' CreateUpload 500 '{"code":"internal"}'
t "an upload address that is not Google's" 1 'features smoke: FAIL at upload' CreateUpload 200 '{"targets":[{"full":{"url":"https://example.com/x"},"thumb":{"url":"https://example.com/x"}}]}'
t "not the RPC's answer" 1 'features smoke: FAIL at billing' GetMySubscription 200 '<html>'
t "the cancel is refused" 1 'features smoke: FAIL at cancel-post' CancelScheduledPost 500 '{"code":"internal"}'
grep -q 'A test post is still scheduled' "$FAKE/out" || bad "a post left behind must be said"
t "too late to cancel" 1 'features smoke: FAIL at cancel-post' CancelScheduledPost 200 '{"scheduledPost":{"status":"SCHEDULED_POST_STATUS_PUBLISHED"}}'
[ "$failed" -eq 0 ] && echo "features smoke fixtures passed"
