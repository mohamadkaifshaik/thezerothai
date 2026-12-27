#!/usr/bin/env bash
# The HTTP calls and the sign-in shared by authenticated-smoke.sh and bookmarks-smoke.sh. Source it after lib.sh; do not run it.
# The caller defines fail_at <step>, which ends the run.
#
# Env (never arguments): SMOKE_EMAIL, SMOKE_PASSWORD, FIREBASE_API_KEY (public client config, not a secret).
#   Optional IDENTITY_TOOLKIT_URL (default https://identitytoolkit.googleapis.com) so the tests can point at a fake.
#   Optional SMOKE_REFERER (an https URL, e.g. https://dzeroth.com/): sent as `Referer:` on the calls to Google only. The web API key is
#   restricted by HTTP referrer, and a terminal sends none, so without it sign-in is refused with 403 API_KEY_HTTP_REFERRER_BLOCKED.
#   Optional SMOKE_APP_CHECK_DEBUG_TOKEN (a secret): a debug token registered for the web app in the Firebase console. It is exchanged
#   for a short-lived App Check token that every later call carries, so the smoke passes while App Check is enforced. It needs
#   FIREBASE_APP_ID (public, 1:<project number>:web:<id>). Without it no App Check token is sent, and an enforced project refuses
#   the smoke (docs/runbooks/auth-production-signoff.md, section 3). Optional APP_CHECK_URL, for the tests.
#
# Never printed, and never in a command line: the password, any token, any response body, the email. Secrets reach curl on stdin.

# https only; plain http is allowed for a loopback address so the fixture tests can use a local fake.
check_url() {
  case $1 in
    https://*) ;;
    http://127.0.0.1 | http://127.0.0.1:* | http://127.0.0.1/* | http://localhost | http://localhost:* | http://localhost/*) ;;
    *) echo "FAIL: $2 must be an https URL (http only for 127.0.0.1 or localhost)" >&2; exit 2 ;;
  esac
  case $1 in *[[:space:]@]*) echo "FAIL: $2 must not contain spaces or credentials" >&2; exit 2 ;; esac
}

# smoke_env: checks the environment and sets $idt and $act (the two Google endpoints).
smoke_env() {
  local v
  need_tool jq
  need_tool curl
  for v in SMOKE_EMAIL SMOKE_PASSWORD FIREBASE_API_KEY; do
    [ -n "${!v:-}" ] || { echo "FAIL: $v is required (environment)" >&2; exit 2; }
  done
  idt=${IDENTITY_TOOLKIT_URL:-https://identitytoolkit.googleapis.com}
  idt=${idt%/}
  check_url "$idt" "IDENTITY_TOOLKIT_URL"
  act=${APP_CHECK_URL:-https://firebaseappcheck.googleapis.com}
  act=${act%/}
  check_url "$act" "APP_CHECK_URL"
  if [ -n "${SMOKE_REFERER:-}" ]; then check_url "$SMOKE_REFERER" "SMOKE_REFERER"; fi
  if [ -n "${SMOKE_APP_CHECK_DEBUG_TOKEN:-}" ] && [[ ! ${FIREBASE_APP_ID:-} =~ ^1:[0-9]+:web:[0-9A-Za-z]+$ ]]; then
    echo "FAIL: SMOKE_APP_CHECK_DEBUG_TOKEN needs FIREBASE_APP_ID, the web app's id (1:<project number>:web:<id>)" >&2
    exit 2
  fi
}

code=""
body=""
app_check=""   # the App Check token, once exchanged: sent on every later call
referer_hdr="" # set for the calls to Google only
# call <url> <json-body> [bearer-token]: sets $code and $body (never printed). Retries only transient answers.
call() {
  local url=$1 payload=$2 token=${3:-} attempt resp
  local args=(-s --max-time 15 -w '\n%{http_code}' -X POST -H 'content-type: application/json')
  [ -z "$referer_hdr" ] || args+=(-H "$referer_hdr")
  for attempt in 1 2 3; do
    if [ -n "$token" ]; then
      # The body of a signed-in call is not secret; the headers are.
      resp=$({
        printf 'Authorization: Bearer %s\n' "$token"
        [ -z "$app_check" ] || printf 'X-Firebase-AppCheck: %s\n' "$app_check"
      } | curl "${args[@]}" -H @- --data-binary "$payload" "$url") || resp=$'\n000'
    elif [ -n "$app_check" ]; then
      # Both the header and the body can be secret and there is one stdin, so they go in as a curl config. Its double-quoted
      # strings read \\, \", \t, \n and \r as JSON does, and the body is JSON, which holds no other raw control character.
      resp=$({
        printf 'header = "X-Firebase-AppCheck: %s"\n' "$app_check"
        printf '%s' "$payload" | jqr -Rs '"data-binary = " + tojson'
      } | curl "${args[@]}" -K - "$url") || resp=$'\n000'
    else
      resp=$(printf '%s' "$payload" | curl "${args[@]}" --data-binary @- "$url") || resp=$'\n000'
    fi
    code=${resp##*$'\n'}
    body=${resp%$'\n'*}
    case $code in 000 | 502 | 503 | 504) [ "$attempt" -lt 3 ] && { sleep $((attempt * 2)); continue; } ;; esac
    break
  done
}

# mask <value>: hides it in the log of a GitHub Actions run (does nothing elsewhere).
mask() { if [ "${GITHUB_ACTIONS:-}" = "true" ]; then echo "::add-mask::$1"; fi; }

# sign_in: exchanges the App Check debug token when there is one, signs in, and sets $token (the Firebase ID token).
sign_in() {
  local payload project
  if [ -n "${SMOKE_REFERER:-}" ]; then referer_hdr="Referer: $SMOKE_REFERER"; fi
  if [ -n "${SMOKE_APP_CHECK_DEBUG_TOKEN:-}" ]; then
    echo "== App Check token"
    project=${FIREBASE_APP_ID#1:}
    # $ENV keeps the secrets out of jq's command line, here and below.
    call "$act/v1/projects/${project%%:*}/apps/$FIREBASE_APP_ID:exchangeDebugToken?key=$FIREBASE_API_KEY" \
      "$(jq -n '{debugToken: $ENV.SMOKE_APP_CHECK_DEBUG_TOKEN}')"
    echo "   HTTP $code"
    [ "$code" = "200" ] || fail_at app-check
    app_check=$(printf '%s' "$body" | jqr '.token // empty') || app_check=""
    body=""
    # A JWT's alphabet: anything else could not go into a header.
    [[ $app_check =~ ^[A-Za-z0-9._-]+$ ]] || { app_check=""; fail_at app-check; }
    mask "$app_check"
  else
    echo "App Check: not sent (SMOKE_APP_CHECK_DEBUG_TOKEN is not set); a project that enforces App Check refuses this smoke"
  fi

  echo "== sign-in"
  payload=$(jq -n '{email: $ENV.SMOKE_EMAIL, password: $ENV.SMOKE_PASSWORD, returnSecureToken: true}')
  call "$idt/v1/accounts:signInWithPassword?key=$FIREBASE_API_KEY" "$payload"
  referer_hdr=""
  unset payload
  echo "   HTTP $code"
  [ "$code" = "200" ] || fail_at sign-in
  token=$(printf '%s' "$body" | jqr '.idToken // empty') || token=""
  body=""
  [ -n "$token" ] || fail_at sign-in
  # Mask BEFORE any further use of the token.
  mask "$token"
}
