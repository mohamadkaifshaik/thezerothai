#!/usr/bin/env bash
# Fixture tests for check-rules-closed.sh, check-web-auth-domain.sh and storage-closed-smoke.sh (fake curl). No network.
set -uo pipefail
p=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
t() { # t <name> <want-exit> <command...>
  local name=$1 want=$2 rc=0; shift 2
  "$@" >"$tmp/out" 2>&1 || rc=$?
  [ "$rc" = "$want" ] || { echo "FAIL $name: exit $rc, want $want"; sed 's/^/    /' "$tmp/out"; failed=$((failed + 1)); }
}
rules() { printf '%s\n' "service cloud.firestore { match /{d=**} {" "$1" "} }" >"$tmp/r"; }
R=$p/checks/check-rules-closed.sh
t "the repository's rules are closed" 0 bash "$R" "$p/../../firebase/firestore.rules" "$p/../../firebase/storage.rules"
rules 'allow read, write: if false; // allow read: if true;'; t "a comment does not count" 0 bash "$R" "$tmp/r"
rules 'allow read: if request.auth != null;'; t "signed-in reads" 1 bash "$R" "$tmp/r"
rules 'allow read;'; t "no condition at all" 1 bash "$R" "$tmp/r"
rules $'allow read, write: if false;\nallow get:\n  if true;'; t "a second statement over two lines" 1 bash "$R" "$tmp/r"
rules 'allow read: if false || true;'; t "false is not the whole condition" 1 bash "$R" "$tmp/r"
rules ''; t "no allow statement" 1 bash "$R" "$tmp/r"

mkdir "$tmp/bin"
# $GCS and $FB: the answer of each service for demo-project-media; every other bucket is closed.
cat >"$tmp/bin/curl" <<'F'
#!/usr/bin/env bash
url=${*: -1}
case $url in https://storage.*) c=401; [[ $url != */demo-project-media/* ]] || c=${GCS:-401} ;; *) c=412; [[ $url != */demo-project-media/* ]] || c=${FB:-412} ;; esac
printf '%s' "$c"
F
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"
S=$p/smoke/storage-closed-smoke.sh
t "closed" 0 bash "$S" demo-project
GCS=200 t "a public bucket" 1 bash "$S" demo-project
FB=200 t "open Firebase rules" 1 bash "$S" demo-project
FB=403 t "linked to Firebase, closed rules: they must be deployed from now on" 1 bash "$S" demo-project
GCS=000 t "no answer is not a pass" 2 bash "$S" demo-project
GCS=000 FB=200 t "open wins over unclear" 1 bash "$S" demo-project
t "a bad project id" 2 bash "$S" 'x/y'
D=$p/checks/check-web-auth-domain.sh
for d in "" dzeroth.com auth.dev.dzeroth.com; do WEB_AUTH_DOMAIN=$d t "sign-in domain '$d'" 0 bash "$D"; done
for d in https://dzeroth.com DZEROTH.COM localhost dzeroth.com/x dzeroth.com:443 -a.com; do WEB_AUTH_DOMAIN=$d t "sign-in domain '$d'" 1 bash "$D"; done
[ "$failed" -eq 0 ] && echo "closed rules and storage fixtures passed"
