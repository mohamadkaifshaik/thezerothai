#!/usr/bin/env bash
# Feature smoke of an API URL: signs in as a smoke account and uses what authenticated-smoke.sh does not: the timeline, notifications,
# messages, billing, an upload and a post. Run on the 0% candidate, before any traffic moves (promote-dev.sh, prod-canary.sh capture).
#
# Usage: features-smoke.sh <base_url>
# Env (never arguments): the contract of authenticated-smoke.sh (smoke-lib.sh).
# Nobody but the smoke account sees any of it:
#   - upload: asks for a signed upload address and sends no file. The unused entry expires by itself. Signing is what can break here.
#   - post: schedules a post 30 days ahead and cancels it at once. If the cancel fails, the smoke fails and says what to do.
# A feature that is off for the account answers FEATURE_DISABLED; that is printed as "off" and passes. EMAIL_NOT_VERIFIED, ACCOUNT_RESTRICTED,
# RATE_LIMITED and QUOTA_EXCEEDED are about the account, not the release: a warning, not a failure. Scheduling needs Plus: for a Free smoke
# account the refusal that says so (SUBSCRIPTION_REQUIRED, feature scheduled_posts) is the right answer to `post`, and nothing is written.
# To have dev check the write too, put the smoke account's uid in BILLING_DEV_PLUS_UIDS. Everything else fails.
# Transient answers (502/503/504, connection errors) are retried with the same idempotency key. Exit codes: 0 pass, 1 failure, 2 usage.
#
# The repository is PUBLIC and CI logs are public. Output is ONLY step names, HTTP status codes and the ErrorDetail reason, ending with
# exactly `features smoke: PASS` or `features smoke: FAIL at <step>`. Never printed: a password, a token, an email, a uid, a post, a
# message, a signed address or any response body.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"
# shellcheck source=smoke-lib.sh
. "$here/smoke-lib.sh"

[ "$#" -eq 1 ] || { echo "usage: features-smoke.sh <base_url>  (env: SMOKE_EMAIL SMOKE_PASSWORD FIREBASE_API_KEY)" >&2; exit 2; }
base=${1%/}
smoke_env
check_url "$base" "base_url"

fail_at() {
  echo "features smoke: FAIL at $1"
  exit 1
}

# reason_of: the ErrorDetail reason of $body without its prefix, reduced to a fixed alphabet; "" when there is none.
reason_of() {
  printf '%s' "$body" | jqr 'if type == "object" then ([.details[]? | select(.type == "dzeroth.common.v1.ErrorDetail") | .debug.reason? // empty] | first // empty) else empty end' 2>/dev/null \
    | tr -cd 'A-Z_' | head -c 48 | sed 's/^ERROR_REASON_//' || true
}

# needs_plus <feature>: whether $body is the refusal of <feature> to an account without Plus.
needs_plus() {
  printf '%s' "$body" | jq -e --arg f "$1" '[.details[]? | select(.type == "dzeroth.common.v1.ErrorDetail") | .debug
    | select(.reason == "ERROR_REASON_SUBSCRIPTION_REQUIRED" and .metadata.feature == $f)] | length > 0' >/dev/null 2>&1
}

# feature <step> <Service/Method> <json> <jq check>: true when the call answered 200 and the check holds. False, without failing, when
# the feature is off or the account may not use it. $body keeps the answer.
feature() {
  local step=$1 reason
  echo "== $step"
  call "$base/dzeroth.$2" "$3" "$token"
  if [ "$code" = 200 ]; then
    echo "   HTTP 200"
    printf '%s' "$body" | jq -e "$4" >/dev/null 2>&1 || fail_at "$step"
    return 0
  fi
  reason=$(reason_of)
  echo "   HTTP $code${reason:+ $reason}"
  if [ "$step" = post ] && needs_plus scheduled_posts; then
    echo "   needs Plus, and this account has none: refused as it should be"
    return 1
  fi
  case $reason in
    FEATURE_DISABLED) echo "   off for this account" ;;
    EMAIL_NOT_VERIFIED | ACCOUNT_RESTRICTED | RATE_LIMITED | QUOTA_EXCEEDED)
      echo "::warning title=Smoke account::$step was not checked: the smoke account answered $reason" ;;
    *) fail_at "$step" ;;
  esac
  return 1
}

sign_in
key="smoke-$(date +%s)-$RANDOM$RANDOM"

feature timeline timeline.v1.TimelineService/GetHomeTimeline '{"pageSize":5}' 'type == "object"' || true
feature notifications notifications.v1.NotificationService/ListNotifications '{"pageSize":5}' 'type == "object"' || true
feature messages messaging.v1.MessagingService/ListConversations '{"folder":"FOLDER_INBOX","pageSize":5}' 'type == "object"' || true
feature billing billing.v1.BillingService/GetMySubscription '{}' 'type == "object"' || true

# The MD5 of nothing in particular: no file is sent.
upload=$(jq -nc --arg k "$key-up" '{idempotencyKey: $k, purpose: "MEDIA_PURPOSE_POST", items: [{contentType: "image/webp", fullSizeBytes: "1024",
  thumbSizeBytes: "512", width: 16, height: 16, fullMd5: "1B2M2Y8AsgTpgAmY7PhCfg==", thumbMd5: "1B2M2Y8AsgTpgAmY7PhCfg=="}]}')
feature upload media.v1.MediaService/CreateUpload "$upload" \
  '.targets[0] | (.full.url | startswith("https://storage.googleapis.com/")) and (.thumb.url | startswith("https://storage.googleapis.com/"))' || true

post=$(jq -nc --arg k "$key-post" '{idempotencyKey: $k, text: "Release check. This post is cancelled at once.",
  publishAt: (now + 30 * 86400 | floor | todate)}')
if feature post posts.v1.PostService/SchedulePost "$post" '.scheduledPost | .status == "SCHEDULED_POST_STATUS_PENDING" and (.scheduledId | test("^[0-9a-f]{32}$"))'; then
  cancel=$(printf '%s' "$body" | jq -c --arg k "$key-cancel" '{idempotencyKey: $k, scheduledId: .scheduledPost.scheduledId}')
  body=""
  echo "== cancel-post"
  call "$base/dzeroth.posts.v1.PostService/CancelScheduledPost" "$cancel" "$token"
  echo "   HTTP $code"
  if [ "$code" != 200 ] || ! printf '%s' "$body" | jq -e '.scheduledPost.status == "SCHEDULED_POST_STATUS_CANCELLED"' >/dev/null 2>&1; then
    echo "::error title=A test post is still scheduled::Sign in as the smoke account and cancel it under scheduled posts; otherwise it is published in 30 days."
    fail_at cancel-post
  fi
fi
body=""

echo "features smoke: PASS"
