#!/usr/bin/env bash
# Fixture tests for authenticated-smoke.sh and prod-smoke.sh against a fake curl (test/fakebin-smoke). No network, no credentials:
# every value below is a made-up string chosen to be easy to grep for. The key assertion is that NONE of the secrets ever shows up
# in the scripts' output or in the arguments curl was started with.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
p=$(dirname "$here")
fx=$here/fixtures
export PATH="$here/fakebin-smoke:$here/fakebin:$PATH"
# CI sets GITHUB_ACTIONS=true, which makes the script print its ::add-mask:: line. Only the dedicated Actions test below turns it on.
unset GITHUB_ACTIONS
# SMOKE_REFERER is opt-in; an inherited value would change what the tests below see.
unset SMOKE_REFERER
# So is App Check.
unset SMOKE_APP_CHECK_DEBUG_TOKEN FIREBASE_APP_ID APP_CHECK_URL
# The fakes must be executable (git on Windows can drop the bit); otherwise PATH would skip them and the REAL curl would run.
for f in "$here/fakebin-smoke/curl" "$here/fakebin/sleep"; do
  [ -x "$f" ] || { echo "FAIL: $f is not executable; refusing to run against real tools" >&2; exit 2; }
done
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
failed=0

TOKEN='FAKE-ID-TOKEN-xyz'
PASSWORD='FAKE-PW-xyz'
EMAIL='fake.person@example.invalid'
APIKEY='FAKE-API-KEY-123'
S=$p/smoke/authenticated-smoke.sh
P=$p/smoke/prod-smoke.sh

check() { # check <name> <condition...>
  local name=$1
  shift
  if "$@"; then pass=$((pass + 1)); else echo "FAIL $name"; failed=$((failed + 1)); fi
}
eq() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$1" "$tmp/out"; }
hasnt() { ! grep -qF -- "$1" "$tmp/out"; }
calls() { cat "$FAKE/calls" 2>/dev/null || echo 0; }
# in_file <needle> <file>: the file contains the needle (as a fixed string)
in_file() { grep -qF -- "$1" "$2"; }
not_in_file() { ! grep -qF -- "$1" "$2"; }

# A fresh fake state; sets FAKE.
setup() {
  FAKE=$tmp/state
  export FAKE
  rm -rf "$FAKE"
  mkdir -p "$FAKE"
  : >"$FAKE/argv.log"
}

# run [args...]: runs the smoke with the fake credentials; sets rc, out.
run() {
  SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY IDENTITY_TOOLKIT_URL=http://127.0.0.1:1 \
    bash "$S" http://127.0.0.1:2 "$@" >"$tmp/out" 2>&1
  rc=$?
}

# secrecy <name>: nothing secret in the output, and curl never received one in its arguments (the API key is public, so it may).
secrecy() {
  local name=$1 s
  for s in "$TOKEN" "$PASSWORD" "$EMAIL"; do
    check "$name: output has no $s" hasnt "$s"
    check "$name: curl argv has no $s" not_in_file "$s" "$FAKE/argv.log"
  done
  check "$name: output has no response body" hasnt '"idToken"'
}

# --- success path
setup; run
check "success exits 0" eq "$rc" 0
check "success: PASS line" has 'authenticated smoke: PASS'
check "success: ends with the PASS line" eq "$(tail -n 1 "$tmp/out")" 'authenticated smoke: PASS'
check "success: prints the handle" has 'handle: smoke_a'
check "success: 4 calls (sign-in, unauthenticated GetMe, GetMe, GetProfile)" eq "$(calls)" 4
secrecy "success"
# the secrets did reach curl, on stdin (so the secrecy checks above are not vacuous)
check "token reached curl on stdin" in_file "Authorization: Bearer $TOKEN" "$FAKE/stdin.3"
check "password reached curl on stdin" in_file "$PASSWORD" "$FAKE/stdin.1"
check "the API key (public) is in the sign-in URL" in_file "key=$APIKEY" "$FAKE/argv.log"

# --- App Check: the debug token is exchanged first, and every later call carries the App Check token
DEBUG_TOKEN='FAKE-DEBUG-TOKEN-xyz'
APP_CHECK='FAKE-APP-CHECK-xyz'
APP_ID='1:123456789012:web:0f401dfe5fc016a7a7a546'
run_ac() { SMOKE_APP_CHECK_DEBUG_TOKEN=$DEBUG_TOKEN FIREBASE_APP_ID=${APP_ID_V-$APP_ID} APP_CHECK_URL=http://127.0.0.1:3 run; }
ac_secrecy() {
  local s
  secrecy "$1"
  for s in "$DEBUG_TOKEN" "$APP_CHECK"; do
    check "$1: output has no $s" hasnt "$s"
    check "$1: curl argv has no $s" not_in_file "$s" "$FAKE/argv.log"
  done
}
setup; touch "$FAKE/enforce"; run
check "enforced, no debug token: fails" eq "$rc" 1
check "enforced, no debug token: at sign-in" has 'FAIL at sign-in'
check "enforced, no debug token: says App Check was not sent" has 'App Check: not sent'
setup; touch "$FAKE/enforce"; run_ac
check "enforced, with a debug token: passes" eq "$rc" 0
check "app check: 5 calls" eq "$(calls)" 5
check "app check: the exchange names the project number and the app" in_file "http://127.0.0.1:3/v1/projects/123456789012/apps/$APP_ID:exchangeDebugToken?key=$APIKEY" "$FAKE/argv.1"
check "app check: the exchange body" eq "$(jq -c . "$FAKE/stdin.1")" "{\"debugToken\":\"$DEBUG_TOKEN\"}"
for n in 2 3 4 5; do check "app check: call $n carries the token" in_file "X-Firebase-AppCheck: $APP_CHECK" "$FAKE/stdin.$n"; done
check "app check: the unauthenticated GetMe still has no ID token" not_in_file Authorization "$FAKE/stdin.3"
check "app check: the password still reaches curl on stdin" in_file "$PASSWORD" "$FAKE/stdin.2"
ac_secrecy "app check"
setup; SMOKE_REFERER=https://dzeroth.com/ run_ac
check "app check: the exchange carries the Referer" in_file "Referer: https://dzeroth.com/" "$FAKE/argv.1"
check "app check: sign-in carries the Referer" in_file "Referer: https://dzeroth.com/" "$FAKE/argv.2"
check "app check: GetMe has no Referer" not_in_file Referer "$FAKE/argv.4"
setup; echo 403 >"$FAKE/appcheck-code"; echo '{"error":{"message":"FAKE-MSG"}}' >"$FAKE/appcheck-body"; run_ac
check "app check: a refused debug token fails" eq "$rc" 1
check "app check: FAIL at app-check" has 'authenticated smoke: FAIL at app-check'
check "app check: no sign-in after a refusal" eq "$(calls)" 1
check "app check: the refusal body is not printed" hasnt FAKE-MSG
ac_secrecy "app check refused"
for b in '{}' '{"token":"two words"}' '{"token":"a\"b"}'; do
  setup; echo "$b" >"$FAKE/appcheck-body"; run_ac
  check "app check: the answer $b is refused" has 'authenticated smoke: FAIL at app-check'
done
for id in '' 'nonsense' '1:12:web:XYZ/../..'; do
  setup; APP_ID_V=$id run_ac
  check "app check: app id '$id' exits 2" eq "$rc" 2
  check "app check: app id '$id': no call" eq "$(calls)" 0
done
setup; GITHUB_ACTIONS=true run_ac
check "app check: masked in Actions" has "::add-mask::$APP_CHECK"

# --- handle handling
setup; run --handle smoke_a
check "--handle matching GetMe passes" eq "$rc" 0
setup; echo '{"profile":{"handle":"Smoke_A"}}' >"$FAKE/getprofile-body"; run
check "handle comparison is case-insensitive" eq "$rc" 0

# --- sign-in failure
setup; echo 400 >"$FAKE/signin-code"; echo '{"error":{"message":"INVALID_PASSWORD"}}' >"$FAKE/signin-body"; run
check "sign-in 400 fails" eq "$rc" 1
check "sign-in 400: FAIL at sign-in" has 'authenticated smoke: FAIL at sign-in'
check "sign-in 400: no further call" eq "$(calls)" 1
secrecy "sign-in 400"
check "sign-in 400: the error body is not printed" hasnt INVALID_PASSWORD
setup; echo '{"noToken":true}' >"$FAKE/signin-body"; run
check "sign-in 200 without a token fails" eq "$rc" 1
check "sign-in without token: FAIL at sign-in" has 'authenticated smoke: FAIL at sign-in'

# --- usage and environment errors exit 2
setup
for v in SMOKE_EMAIL SMOKE_PASSWORD FIREBASE_API_KEY; do
  (
    export SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY
    unset "$v"
    bash "$S" http://127.0.0.1:2
  ) >"$tmp/out" 2>&1
  rc=$?
  check "missing $v exits 2" eq "$rc" 2
  check "missing $v: names the variable" has "$v is required"
done
SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY bash "$S" >"$tmp/out" 2>&1
check "no arguments exits 2" eq "$?" 2
SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY bash "$S" http://127.0.0.1:2 --bogus >"$tmp/out" 2>&1
check "unknown option exits 2" eq "$?" 2
SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY bash "$S" http://example.com >"$tmp/out" 2>&1
check "plain http to a real host exits 2" eq "$?" 2
SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY bash "$S" https://user:pw@example.com >"$tmp/out" 2>&1
check "credentials in the URL exit 2" eq "$?" 2
SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY IDENTITY_TOOLKIT_URL=http://example.com bash "$S" http://127.0.0.1:2 >"$tmp/out" 2>&1
check "the password is never sent over plain http to a real host" eq "$?" 2
check "no call for any usage error" eq "$(calls)" 0
secrecy "usage errors"

# --- auth must be enforced
setup; echo 200 >"$FAKE/getme-unauth-code"; run
check "unauthenticated GetMe 200 fails" eq "$rc" 1
check "unauthenticated 200: FAIL at unauthenticated-getme" has 'authenticated smoke: FAIL at unauthenticated-getme'
check "unauthenticated 200: stops before the authenticated calls" eq "$(calls)" 2
secrecy "auth open"
setup; echo 403 >"$FAKE/getme-unauth-code"; run
check "unauthenticated GetMe 403 fails (only 401 proves enforcement)" eq "$rc" 1

# --- authenticated GetMe
setup; echo 401 >"$FAKE/getme-codes"; run
check "authenticated GetMe 401 fails" eq "$rc" 1
check "GetMe 401: FAIL at getme" has 'authenticated smoke: FAIL at getme'
check "GetMe 401: no retry on a 401" eq "$(calls)" 3
setup; echo '{"profile":{}}' >"$FAKE/getme-body"; run
check "GetMe without a handle fails" eq "$rc" 1
check "GetMe without a handle: FAIL at getme" has 'authenticated smoke: FAIL at getme'
secrecy "getme failures"

# --- cold start: retry only transient answers
setup; printf '503\n503\n200\n' >"$FAKE/getme-codes"; run
check "GetMe 503 twice then 200 passes" eq "$rc" 0
check "503 twice: PASS" has 'authenticated smoke: PASS'
check "503 twice: 3 GetMe attempts (6 calls in all)" eq "$(calls)" 6
secrecy "retry"
setup; printf '503\n503\n503\n503\n503\n' >"$FAKE/getme-codes"; run
check "GetMe 503 always fails" eq "$rc" 1
check "503 always: FAIL at getme" has 'authenticated smoke: FAIL at getme'
check "503 always: gives up after 3 attempts" eq "$(calls)" 5
setup; printf 'conn\n200\n' >"$FAKE/getme-codes"; run
check "a connection error is retried" eq "$rc" 0
setup; printf '502\n504\n200\n' >"$FAKE/getme-codes"; run
check "502 and 504 are retried" eq "$rc" 0
setup; printf '500\n200\n' >"$FAKE/getme-codes"; run
check "500 is NOT retried" eq "$rc" 1

# --- GetProfile
setup; echo '{"profile":{"handle":"someone_else"}}' >"$FAKE/getprofile-body"; run
check "GetProfile handle mismatch fails" eq "$rc" 1
check "mismatch: FAIL at getprofile" has 'authenticated smoke: FAIL at getprofile'
setup; echo 404 >"$FAKE/getprofile-code"; run
check "GetProfile 404 fails" eq "$rc" 1
check "GetProfile 404: FAIL at getprofile" has 'authenticated smoke: FAIL at getprofile'
setup; run --handle other_handle
check "--handle is what GetProfile asks for (mismatch with the fake answer fails)" eq "$rc" 1
check "--handle: the requested handle is in the request" in_file other_handle "$FAKE/argv.log"
secrecy "getprofile failures"

# --- GitHub Actions: the token is masked before any other use, and that line is the only place it appears
setup
SMOKE_EMAIL=$EMAIL SMOKE_PASSWORD=$PASSWORD FIREBASE_API_KEY=$APIKEY IDENTITY_TOOLKIT_URL=http://127.0.0.1:1 GITHUB_ACTIONS=true \
  bash "$S" http://127.0.0.1:2 >"$tmp/out" 2>&1
rc=$?
check "Actions run passes" eq "$rc" 0
check "Actions: exactly one ::add-mask:: line" eq "$(grep -c '^::add-mask::' "$tmp/out")" 1
check "Actions: the mask line carries the token" has "::add-mask::$TOKEN"
check "Actions: nothing else in the output carries the token" eq "$(grep -F -- "$TOKEN" "$tmp/out" | grep -vc '^::add-mask::')" 0
mask_line=$(grep -n '^::add-mask::' "$tmp/out" | head -1 | cut -d: -f1)
next_line=$(grep -n 'unauthenticated GetMe' "$tmp/out" | head -1 | cut -d: -f1)
check "Actions: the mask comes before the next step" [ "$mask_line" -lt "$next_line" ]
check "Actions: password absent" hasnt "$PASSWORD"
check "Actions: email absent" hasnt "$EMAIL"
setup; run
check "outside Actions no mask line is printed" hasnt '::add-mask::'

# --- prod-smoke.sh
envfile=$tmp/prod.env
{
  echo "SMOKE_EMAIL_1=$EMAIL"
  echo "SMOKE_PASSWORD_1=$PASSWORD"
  echo "SMOKE_EMAIL_2=second.person@example.invalid"
  echo "SMOKE_PASSWORD_2=FAKE-PW-2-xyz"
} >"$envfile"
chmod 600 "$envfile" 2>/dev/null || true
OPTS=$fx/firebase-options-prod.dart.txt
prod() { # prod <args...>
  SMOKE_ENV_FILE=${ENVF:-$envfile} FIREBASE_OPTIONS_FILE=$OPTS IDENTITY_TOOLKIT_URL=http://127.0.0.1:1 bash "$P" "$@" >"$tmp/out" 2>&1
  rc=$?
}
unset FIREBASE_API_KEY
{ cat "$envfile"; echo "SMOKE_APP_CHECK_DEBUG_TOKEN=$DEBUG_TOKEN"; } >"$tmp/prod-ac.env"
chmod 600 "$tmp/prod-ac.env" 2>/dev/null || true
setup; touch "$FAKE/enforce"; APP_CHECK_URL=http://127.0.0.1:3 ENVF=$tmp/prod-ac.env prod http://127.0.0.1:2
check "prod-smoke passes with App Check enforced" eq "$rc" 0
check "prod-smoke takes the WEB app id from the options file" in_file "/projects/000/apps/1:000:web:fake:exchangeDebugToken" "$FAKE/argv.1"
ac_secrecy "prod-smoke app check"
setup; prod http://127.0.0.1:2
check "prod-smoke passes with account 1 by default" eq "$rc" 0
check "prod-smoke takes the WEB key from the options file" in_file "key=FAKE-WEB-KEY" "$FAKE/argv.log"
check "prod-smoke does not take the android key" not_in_file FAKE-ANDROID-KEY "$FAKE/argv.log"
check "prod-smoke does not take the ios key" not_in_file FAKE-IOS-KEY "$FAKE/argv.log"
check "prod-smoke signs in as account 1" in_file "$EMAIL" "$FAKE/stdin.1"
secrecy "prod-smoke"
check "prod-smoke does not echo the env file (account 2 email)" hasnt second.person
check "prod-smoke does not echo the env file (account 2 password)" hasnt FAKE-PW-2-xyz
setup; prod http://127.0.0.1:2 2
check "prod-smoke account 2 passes" eq "$rc" 0
check "prod-smoke signs in as account 2" in_file "second.person@example.invalid" "$FAKE/stdin.1"
check "prod-smoke account 2: account 1 password not used" not_in_file "$PASSWORD" "$FAKE/stdin.1"
# the real options file has CRLF in a Windows working copy
sed 's/$/\r/' "$fx/firebase-options-prod.dart.txt" >"$tmp/options-crlf.dart"
setup; OPTS=$tmp/options-crlf.dart prod http://127.0.0.1:2
check "prod-smoke reads a CRLF options file" eq "$rc" 0
check "prod-smoke CRLF: the web key, without a stray CR" in_file "key=FAKE-WEB-KEY" "$FAKE/argv.log"
OPTS=$fx/firebase-options-prod.dart.txt
setup; FIREBASE_API_KEY=FROM-ENV-KEY prod http://127.0.0.1:2
check "FIREBASE_API_KEY from the environment wins" in_file "key=FROM-ENV-KEY" "$FAKE/argv.log"
unset FIREBASE_API_KEY
setup; OPTS=$tmp/does-not-exist prod http://127.0.0.1:2
check "no api key anywhere exits 2" eq "$rc" 2
check "no api key: a clear message" has 'FIREBASE_API_KEY is unset'
echo 'class X {}' >"$tmp/no-key.dart"
setup; OPTS=$tmp/no-key.dart prod http://127.0.0.1:2
check "options file without a web key exits 2" eq "$rc" 2
OPTS=$fx/firebase-options-prod.dart.txt
setup; prod
check "prod-smoke without a URL exits 2" eq "$rc" 2
setup; prod http://127.0.0.1:2 3
check "prod-smoke account 3 exits 2" eq "$rc" 2
setup; ENVF=$tmp/missing.env prod http://127.0.0.1:2
check "missing env file exits 2" eq "$rc" 2
echo "SMOKE_EMAIL_1=$EMAIL" >"$tmp/partial.env"
chmod 600 "$tmp/partial.env" 2>/dev/null || true
setup; ENVF=$tmp/partial.env prod http://127.0.0.1:2
check "env file without the password exits 2" eq "$rc" 2
check "incomplete env file: names the variable, not a value" has 'SMOKE_PASSWORD_1 is not set'
secrecy "prod-smoke errors"
case $(uname -s) in
  MINGW* | MSYS* | CYGWIN*) echo "note: the group/world-readable env file test is skipped on Windows (stat cannot see the ACL)" ;;
  *)
    chmod 644 "$envfile"
    setup; prod http://127.0.0.1:2
    check "a group/world-readable env file is refused" eq "$rc" 2
    check "refusal says how to fix it" has 'chmod 600'
    check "refusal makes no call" eq "$(calls)" 0
    chmod 600 "$envfile"
    ;;
esac

# --- SMOKE_REFERER: the referrer-restricted web key needs the app's origin as Referer, on the sign-in request ONLY
REF=https://dzeroth.com/
setup; SMOKE_REFERER=$REF run
check "SMOKE_REFERER set: passes" eq "$rc" 0
check "SMOKE_REFERER: sign-in carries exactly that Referer" eq "$(grep -c '^Referer: ' "$FAKE/argv.1")" 1
check "SMOKE_REFERER: sign-in Referer value" in_file "Referer: $REF" "$FAKE/argv.1"
check "SMOKE_REFERER: unauthenticated GetMe has no Referer" not_in_file "Referer" "$FAKE/argv.2"
check "SMOKE_REFERER: GetMe has no Referer" not_in_file "Referer" "$FAKE/argv.3"
check "SMOKE_REFERER: GetProfile has no Referer" not_in_file "Referer" "$FAKE/argv.4"
check "SMOKE_REFERER: still 4 calls" eq "$(calls)" 4
secrecy "referer"
setup; run
check "SMOKE_REFERER unset: passes" eq "$rc" 0
check "SMOKE_REFERER unset: no Referer on any call" not_in_file "Referer" "$FAKE/argv.log"
setup; SMOKE_REFERER='' run
check "SMOKE_REFERER empty: no Referer on any call" not_in_file "Referer" "$FAKE/argv.log"
for bad in http://dzeroth.com/ "https://dzeroth.com/ x" https://user@dzeroth.com/ dzeroth.com; do
  setup; SMOKE_REFERER=$bad run
  check "invalid SMOKE_REFERER '$bad' exits 2" eq "$rc" 2
  check "invalid SMOKE_REFERER '$bad': names the variable" has 'SMOKE_REFERER'
  check "invalid SMOKE_REFERER '$bad': no call is made" eq "$(calls)" 0
done
setup; prod http://127.0.0.1:2
check "prod-smoke defaults SMOKE_REFERER to https://dzeroth.com/" in_file "Referer: https://dzeroth.com/" "$FAKE/argv.1"
check "prod-smoke default: GetMe has no Referer" not_in_file "Referer" "$FAKE/argv.3"
setup; SMOKE_REFERER=https://www.dzeroth.com/ prod http://127.0.0.1:2
check "prod-smoke honours a SMOKE_REFERER override" in_file "Referer: https://www.dzeroth.com/" "$FAKE/argv.1"
check "prod-smoke override: the default is not sent" not_in_file "Referer: https://dzeroth.com/" "$FAKE/argv.1"
setup; SMOKE_REFERER=http://dzeroth.com/ prod http://127.0.0.1:2
check "prod-smoke with an invalid SMOKE_REFERER exits 2" eq "$rc" 2

echo "authenticated smoke tests: $pass passed, $failed failed"
[ "$failed" -eq 0 ]
