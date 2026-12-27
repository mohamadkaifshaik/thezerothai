#!/usr/bin/env bash
# Fixture test for hosting-smoke.sh against a fake curl. No network.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
S=$(dirname "$here")/smoke/hosting-smoke.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/build/mls"
echo 'boot v2' >"$tmp/build/flutter_bootstrap.js"
echo 'wasm v2' >"$tmp/build/mls/dzmls_web_bg.wasm"
# $FAKE/<path with / as _>.{code,type,body,csp} override the healthy answers below.
cat >"$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
url=${*: -1}; path=/${url#*://*/}
while [ $# -gt 0 ]; do case $1 in -D) head=$2; shift ;; -o) out=$2; shift ;; esac; shift; done
code=200 type='text/html; charset=utf-8' body='<html>' csp="default-src 'self'" cache=no-cache
case $path in
  /welcome) body='<html><script src="flutter_bootstrap.js">' ;;
  /flutter_bootstrap.js) type='text/javascript' body='boot v2' ;;
  /mls/*) type=application/wasm body='wasm v2' ;;
  /api/health) type=text/plain body=ok ;;
  /post/*) code=404 cache=no-store ;;
  /.well-known/*) type=application/json body='[{"target":{}}]' ;;
esac
k=$FAKE/${path//\//_}
for v in code type body csp cache; do [ ! -f "$k.$v" ] || printf -v "$v" '%s' "$(cat "$k.$v")"; done
{ echo "HTTP/2 $code"; echo "Content-Type: $type"; echo "Cache-Control: $cache"; [ -z "$csp" ] || echo "Content-Security-Policy: $csp"; } >"$head"
echo "$body" >"$out"
printf '%s' "$code"
FAKE
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH" SMOKE_ATTEMPTS=2 SMOKE_DELAY=0
failed=0
t() { # t <name> <want-exit> <override=value or ''>
  local rc=0; FAKE=$(mktemp -d "$tmp/c.XXXX"); export FAKE
  [ -z "$3" ] || printf '%s' "${3#*=}" >"$FAKE/${3%%=*}"
  bash "$S" https://site.example "$tmp/build" >"$FAKE/out" 2>&1 || rc=$?
  [ "$rc" = "$2" ] || { echo "FAIL $1: exit $rc, want $2"; sed 's/^/    /' "$FAKE/out"; failed=$((failed + 1)); }
}
t "healthy site" 0 ''
t "landing page down" 1 '_.code=500'
t "no CSP header" 1 '_.csp='
t "app route does not boot the app" 1 '_welcome.body=<html>'
t "an older build is still served" 1 '_flutter_bootstrap.js.body=boot v1'
t "the encryption wasm is a rewrite to the app" 1 '_mls_dzmls_web_bg.wasm.type=text/html'
t "API rewrite broken" 1 '_api_health.body=<html>'
t "post pages do not reach the API" 1 '_post_0000000000000000001.code=200'
t "app links not JSON" 1 '_.well-known_assetlinks.json.body=nope'
t "placeholder is a warning in dev" 0 '_.well-known_assetlinks.json.body=["REPLACE_WITH_X"]'
APP_LINKS_REQUIRED=true t "placeholder fails in prod" 1 '_.well-known_assetlinks.json.body=["REPLACE_WITH_X"]'
rc=0; bash "$S" http://site.example >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || { echo "FAIL plain http must be refused"; failed=$((failed + 1)); }
[ "$failed" -eq 0 ] && echo "hosting smoke fixtures passed"
