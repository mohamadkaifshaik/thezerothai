#!/usr/bin/env bash
# Firebase Auth / Identity Platform settings that Terraform cannot manage yet (auth audit P1-3): google-beta 8.12's
# google_identity_platform_config has no fields for the password policy or email enumeration protection. This script
# sets and checks them through the Identity Toolkit admin API (projects.updateConfig / getConfig).
#
#   auth-policy.sh check <project-id>      read the live config and verify it (exit 1 on drift)
#   auth-policy.sh apply <project-id>      PATCH the two settings, then check
#   auth-policy.sh check-json <file>       verify a getConfig response saved to <file> (offline; the self-test uses it)
#
# Policy:
#   - email enumeration protection on (emailPrivacyConfig.enableImprovedEmailPrivacy): sign-in errors no longer say
#     whether an address has an account, and fetchSignInMethodsForEmail returns nothing;
#   - password policy ENFORCE with a minimum of 15 characters, the same minimum the app's forms check
#     (app/lib/features/auth/domain/password_policy.dart). forceUpgradeOnSignin stays false, so an
#     existing shorter password still signs in; it must meet the policy the next time it changes.
#
# Needs gcloud credentials with firebaseauth.configs.update (apply) or .get (check). Prints no credentials and no
# user data.
set -euo pipefail

min_length=15
api=https://identitytoolkit.googleapis.com/admin/v2

usage() {
  echo "usage: $0 check|apply <project-id> | check-json <file>" >&2
  exit 2
}

# verify <json>: exit 1 with one line per problem.
verify() {
  local json=$1 bad=0
  if ! jq -e '.emailPrivacyConfig.enableImprovedEmailPrivacy == true' <<<"$json" >/dev/null; then
    echo "drift: email enumeration protection is off (emailPrivacyConfig.enableImprovedEmailPrivacy)" >&2
    bad=1
  fi
  if [ "$(jq -r '.passwordPolicyConfig.passwordPolicyEnforcementState // "OFF"' <<<"$json")" != "ENFORCE" ]; then
    echo "drift: the password policy is not enforced (passwordPolicyConfig.passwordPolicyEnforcementState)" >&2
    bad=1
  fi
  if ! jq -e --argjson min "$min_length" '
    .passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions |
    (.minPasswordLength | type == "number" and floor == . and . >= $min) and
    (.maxPasswordLength | type == "number" and floor == . and . >= 64) and
    .minPasswordLength <= .maxPasswordLength
  ' <<<"$json" >/dev/null; then
    echo "drift: require a password minimum of at least $min_length and a maximum of at least 64" >&2
    bad=1
  fi
  if ! jq -e '.passwordPolicyConfig.forceUpgradeOnSignin | . == null or . == false' <<<"$json" >/dev/null; then
    echo "drift: existing passwords must still work at sign-in during migration" >&2
    bad=1
  fi
  if [ "$(jq -r '.signIn.anonymous.enabled // false' <<<"$json")" = "true" ]; then
    echo "drift: anonymous sign-in is enabled" >&2
    bad=1
  fi
  if [ "$bad" -ne 0 ]; then
    return 1
  fi
  echo "auth policy ok: enumeration protection on, password policy enforced (min >= $min_length, max >= 64), anonymous sign-in off"
}

[ $# -eq 2 ] || usage
mode=$1
case $mode in
  check-json)
    [ -f "$2" ] || usage
    verify "$(cat "$2")"
    exit $?
    ;;
  check | apply) ;;
  *) usage ;;
esac

project=$2
[[ $project =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]] || { echo "invalid project id" >&2; exit 2; }
token=$(gcloud auth print-access-token)
# api_call <curl args...>: the token goes in on stdin, so it never shows in the process list.
api_call() { printf 'Authorization: Bearer %s\n' "$token" | curl -sS --fail-with-body -H @- -H "X-Goog-User-Project: $project" "$@"; }

if [ "$mode" = apply ]; then
  body=$(jq -n --argjson min "$min_length" '{
    emailPrivacyConfig: {enableImprovedEmailPrivacy: true},
    passwordPolicyConfig: {
      passwordPolicyEnforcementState: "ENFORCE",
      forceUpgradeOnSignin: false,
      passwordPolicyVersions: [{customStrengthOptions: {minPasswordLength: $min, maxPasswordLength: 4096}}]
    }
  }')
  api_call -X PATCH -H "Content-Type: application/json" \
    "$api/projects/$project/config?updateMask=emailPrivacyConfig,passwordPolicyConfig" -d "$body" >/dev/null
fi
verify "$(api_call "$api/projects/$project/config")"
