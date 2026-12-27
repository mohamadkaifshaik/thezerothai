#!/usr/bin/env bash
# Authenticated smoke of an API URL: signs in as a smoke account and calls GetMe and GetProfile with the signed Firebase ID token.
#
# Why: /health is a static handler, so only a real signed token exercises the paths a toolchain or dependency change can break
# (the JWKS key fetch and the Firestore reads, both over outbound TLS).
#
# Usage: authenticated-smoke.sh <base_url> [--handle <handle>]
# Env (never arguments): SMOKE_EMAIL, SMOKE_PASSWORD, FIREBASE_API_KEY (public client config, not a secret).
#   Optional SMOKE_REFERER, SMOKE_APP_CHECK_DEBUG_TOKEN with FIREBASE_APP_ID, and IDENTITY_TOOLKIT_URL: see smoke-lib.sh.
# Steps: [exchange the App Check debug token ->] sign in -> unauthenticated GetMe must be 401 (auth is enforced) -> GetMe 200 with a profile handle -> GetProfile 200, same handle.
# Transient answers (502/503/504, connection errors: a cold start) are retried up to 3 times with a short backoff, on every call.
# Exit codes: 0 pass, 1 smoke failure, 2 usage or environment error.
#
# The repository is PUBLIC and CI logs are public. Output is ONLY step names, HTTP status codes and the handle, ending with exactly
# `authenticated smoke: PASS` or `authenticated smoke: FAIL at <step>`. Never printed: the password, any token, any response body,
# the email, any uid. No tracing, no temp files: secrets live in shell variables and pipes only, and never in a command line
# (the sign-in body and the Authorization header reach curl on stdin).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"
# shellcheck source=smoke-lib.sh
. "$here/smoke-lib.sh"

usage() {
  echo "usage: authenticated-smoke.sh <base_url> [--handle <handle>]  (env: SMOKE_EMAIL SMOKE_PASSWORD FIREBASE_API_KEY)" >&2
  exit 2
}

[ "$#" -ge 1 ] || usage
base=${1%/}
shift
handle_arg=""
while [ "$#" -gt 0 ]; do
  case $1 in
    --handle) [ "$#" -ge 2 ] || usage; handle_arg=$2; shift 2 ;;
    *) usage ;;
  esac
done

smoke_env
check_url "$base" "base_url"

fail_at() {
  echo "authenticated smoke: FAIL at $1"
  exit 1
}

sign_in

rpc="$base/dzeroth.identity.v1.IdentityService"

echo "== unauthenticated GetMe (must be refused)"
call "$rpc/GetMe" '{}'
echo "   HTTP $code"
[ "$code" = "401" ] || fail_at unauthenticated-getme

echo "== GetMe"
call "$rpc/GetMe" '{}' "$token"
echo "   HTTP $code"
[ "$code" = "200" ] || fail_at getme
me_handle=$(printf '%s' "$body" | jqr '.profile.handle // empty') || me_handle=""
body=""
[ -n "$me_handle" ] || fail_at getme
echo "   handle: $me_handle"

want=${handle_arg:-$me_handle}
echo "== GetProfile (handle: $want)"
call "$rpc/GetProfile" "$(jq -n --arg h "$want" '{handle: $h}')" "$token"
echo "   HTTP $code"
[ "$code" = "200" ] || fail_at getprofile
got=$(printf '%s' "$body" | jqr '.profile.handle // empty') || got=""
body=""
[ -n "$got" ] || fail_at getprofile
# The lookup is case-insensitive, so compare case-insensitively.
[ "$(printf '%s' "$got" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$want" | tr '[:upper:]' '[:lower:]')" ] || fail_at getprofile
echo "   handle: $got"

echo "authenticated smoke: PASS"
