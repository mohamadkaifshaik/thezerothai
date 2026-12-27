#!/usr/bin/env bash
# Smoke of the deployed web app through Firebase Hosting: the site, its security header, the rewrites to the API, the encryption
# wasm and the app-link file. The API smokes call Cloud Run directly, so nothing else notices a broken Hosting deploy.
#
# Usage: hosting-smoke.sh <origin> [<web-out-dir>]
#   <web-out-dir>  the build that was just deployed (app/build/web): the site must serve exactly its flutter_bootstrap.js and wasm.
# Env: APP_LINKS_REQUIRED=true  fail when assetlinks.json still holds its placeholder (prod); otherwise a warning.
#      SMOKE_ATTEMPTS, SMOKE_DELAY  tries per page and seconds between them (default 5 and 5): a release takes a moment to spread.
# Read only, no credentials. Prints paths and status codes. Exit codes: 0 pass, 1 failure, 2 usage.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then echo "usage: hosting-smoke.sh <origin> [<web-out-dir>]" >&2; exit 2; fi
origin=${1%/}
out=${2:-}
case $origin in https://* | http://127.0.0.1:*) ;; *) echo "FAIL: <origin> must be an https URL" >&2; exit 2 ;; esac
[ -z "$out" ] || [ -d "$out" ] || { echo "FAIL: no build at $out" >&2; exit 2; }
need_tool curl
need_tool jq
attempts=${SMOKE_ATTEMPTS:-5}
delay=${SMOKE_DELAY:-5}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fetch() { # fetch <path>: sets $code, $work/head (lower case) and $work/body
  code=$(curl -s --max-time 20 -D "$work/raw" -o "$work/body" -w '%{http_code}' "$origin$1") || code=000
  tr -d '\r' <"$work/raw" 2>/dev/null | tr '[:upper:]' '[:lower:]' >"$work/head" || true
}
# page <path> <want-code> <check command...>: retries until the code and the check are right.
page() {
  local path=$1 want=$2 i; shift 2
  for ((i = 1; i <= attempts; i++)); do
    fetch "$path"
    if [ "$code" = "$want" ] && "$@"; then echo "ok: $path ($code)"; return 0; fi
    [ "$i" = "$attempts" ] || sleep "$delay"
  done
  fail "$path: HTTP $code, want $want and: $*"
}
is_type() { grep -q "^content-type: $1" "$work/head"; }
has_csp() { grep -q '^content-security-policy: ' "$work/head"; }
site() { is_type text/html && has_csp && grep -qi "$1" "$work/body"; }
same_as_build() { [ -z "$out" ] || cmp -s "$work/body" "$out/$1"; }
app_file() { is_type "$1" && same_as_build "$2"; }
api_page() { is_type text/html && grep -q '^cache-control: no-store' "$work/head"; }
health() { [ "$(tr -d '[:space:]' <"$work/body")" = ok ]; }
links() { is_type application/json && jq -e 'type == "array" and length > 0' "$work/body" >/dev/null 2>&1; }

page / 200 site '<html'
page /welcome 200 site flutter_bootstrap.js
page /flutter_bootstrap.js 200 app_file text/javascript flutter_bootstrap.js
page /mls/dzmls_web_bg.wasm 200 app_file application/wasm mls/dzmls_web_bg.wasm
page /api/health 200 health
page /post/0000000000000000001 404 api_page # no such post: the 404 is the API's page, so the rewrite works
page /.well-known/assetlinks.json 200 links
if grep -q REPLACE_WITH_ "$work/body"; then
  if [ "${APP_LINKS_REQUIRED:-false}" = true ]; then
    fail "/.well-known/assetlinks.json still holds its placeholder: shared links would open the browser, not the app"
  else
    echo "::warning::assetlinks.json holds its placeholder; shared links open the browser, not the app"
  fi
fi
finish
