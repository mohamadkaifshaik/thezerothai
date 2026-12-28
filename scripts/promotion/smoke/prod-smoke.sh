#!/usr/bin/env bash
# The founder's terminal wrapper around authenticated-smoke.sh for PROD. Run it from your OWN terminal: never through the assistant's
# `!` prefix, never in CI.
#
# Usage: prod-smoke.sh <base_url> [1|2] [features]        (account 1 by default)
#   features  also runs features-smoke.sh, which writes: it schedules a post and cancels it. Do this once before a release, to see that the
#             smoke account itself is fit for it (verified email, not restricted).
# Env file (default ~/.dzeroth-smoke/prod.env, override with SMOKE_ENV_FILE) defines SMOKE_EMAIL_1, SMOKE_PASSWORD_1, SMOKE_EMAIL_2,
# SMOKE_PASSWORD_2, and SMOKE_APP_CHECK_DEBUG_TOKEN once prod enforces App Check (smoke-lib.sh; the app id is read from the same options
# file as the API key). It lives outside the repo with a user-only ACL, and its contents are never echoed.
# FIREBASE_API_KEY comes from the environment or, if unset, from the web block of app/lib/firebase_options_prod.dart (public client
# config; override the path with FIREBASE_OPTIONS_FILE).
# SMOKE_REFERER (default https://dzeroth.com/, override allowed) is exported: the web API key is restricted by HTTP referrer and the
# sign-in call must carry the app's own origin as Referer (the API key restrictions require it).
# Exit codes: those of authenticated-smoke.sh (0 pass, 1 smoke failure), or 2 for a usage or environment error here.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"

die() { echo "FAIL: $*" >&2; exit 2; }

if [ "$#" -lt 1 ] || [ "$#" -gt 3 ]; then die "usage: prod-smoke.sh <base_url> [1|2] [features]"; fi
base=$1
account=${2:-1}
case $account in 1 | 2) ;; *) die "account must be 1 or 2" ;; esac
case ${3:-} in '' | features) ;; *) die "the third argument can only be: features" ;; esac

env_file=${SMOKE_ENV_FILE:-$HOME/.dzeroth-smoke/prod.env}
[ -f "$env_file" ] || die "env file not found: $env_file"

# Refuse a group- or world-accessible env file where the mode means something. On Windows (Git Bash) stat cannot tell the real ACL,
# so the check is skipped there: make sure the file is readable by your user only (icacls).
case $(uname -s) in
  MINGW* | MSYS* | CYGWIN*)
    echo "note: file permissions are not checked on Windows; the env file must be readable by your user only (icacls)" >&2
    ;;
  *)
    mode=$(stat -c '%a' "$env_file" 2>/dev/null || stat -f '%Lp' "$env_file" 2>/dev/null || true)
    if [ -n "$mode" ]; then
      case $mode in
        *00 | 0) ;; # user-only (rwx for the owner, nothing for group or others)
        *) die "$env_file is accessible by group or others (mode $mode); run: chmod 600 \"$env_file\"" ;;
      esac
    fi
    ;;
esac

# shellcheck source=/dev/null
. "$env_file"

email_var=SMOKE_EMAIL_$account
password_var=SMOKE_PASSWORD_$account
[ -n "${!email_var:-}" ] || die "$email_var is not set in the env file"
[ -n "${!password_var:-}" ] || die "$password_var is not set in the env file"
SMOKE_EMAIL=${!email_var}
SMOKE_PASSWORD=${!password_var}
export SMOKE_EMAIL SMOKE_PASSWORD

if [ -z "${FIREBASE_API_KEY:-}" ]; then
  opts=${FIREBASE_OPTIONS_FILE:-$here/../../../app/lib/firebase_options_prod.dart}
  [ -r "$opts" ] || die "FIREBASE_API_KEY is unset and $opts is not readable"
  FIREBASE_API_KEY=$(firebase_web_api_key "$opts")
  [ -n "$FIREBASE_API_KEY" ] || die "could not find the web apiKey in $opts; set FIREBASE_API_KEY"
fi
export FIREBASE_API_KEY
SMOKE_REFERER=${SMOKE_REFERER:-https://dzeroth.com/}
export SMOKE_REFERER
if [ -n "${SMOKE_APP_CHECK_DEBUG_TOKEN:-}" ]; then
  FIREBASE_APP_ID=${FIREBASE_APP_ID:-$(firebase_web_app_id "${FIREBASE_OPTIONS_FILE:-$here/../../../app/lib/firebase_options_prod.dart}")}
  export SMOKE_APP_CHECK_DEBUG_TOKEN FIREBASE_APP_ID
fi

if [ "${3:-}" = features ]; then
  bash "$here/authenticated-smoke.sh" "$base"
  exec bash "$here/features-smoke.sh" "$base"
fi
exec bash "$here/authenticated-smoke.sh" "$base"
