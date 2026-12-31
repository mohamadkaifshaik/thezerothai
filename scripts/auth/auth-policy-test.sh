#!/usr/bin/env bash
# Offline self-test of auth-policy.sh's verifier: no network, no credentials.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
failed=0
good='{"signIn":{"email":{"enabled":true,"passwordRequired":true},"anonymous":{"enabled":false}},
 "emailPrivacyConfig":{"enableImprovedEmailPrivacy":true},
 "passwordPolicyConfig":{"passwordPolicyEnforcementState":"ENFORCE",
   "passwordPolicyVersions":[{"customStrengthOptions":{"minPasswordLength":15,"maxPasswordLength":4096}}]}}'
# case <name> <want-exit> <jq filter applied to the good config>
case_() {
  jq "$3" <<<"$good" >"$tmp/c.json"
  bash "$here/auth-policy.sh" check-json "$tmp/c.json" >"$tmp/out" 2>&1
  local rc=$?
  if [ "$rc" = "$2" ]; then pass=$((pass + 1)); else echo "FAIL $1: exit $rc, want $2"; sed 's/^/    /' "$tmp/out"; failed=$((failed + 1)); fi
}
case_ "the policy passes" 0 '.'
case_ "a longer minimum passes" 0 '.passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions.minPasswordLength = 18'
case_ "enumeration protection off" 1 '.emailPrivacyConfig.enableImprovedEmailPrivacy = false'
case_ "enumeration protection unset" 1 'del(.emailPrivacyConfig)'
case_ "policy only notified" 1 '.passwordPolicyConfig.passwordPolicyEnforcementState = "NOTIFY"'
case_ "no password policy" 1 'del(.passwordPolicyConfig)'
case_ "minimum too short" 1 '.passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions.minPasswordLength = 14'
case_ "64 characters permitted" 0 '.passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions.maxPasswordLength = 64'
case_ "maximum too short" 1 '.passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions.maxPasswordLength = 63'
case_ "missing maximum" 1 'del(.passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions.maxPasswordLength)'
case_ "malformed minimum" 1 '.passwordPolicyConfig.passwordPolicyVersions[0].customStrengthOptions.minPasswordLength = "15"'
case_ "force upgrade would block older passwords" 1 '.passwordPolicyConfig.forceUpgradeOnSignin = true'
case_ "enumeration setting is a boolean" 1 '.emailPrivacyConfig.enableImprovedEmailPrivacy = "true"'
case_ "anonymous sign-in on" 1 '.signIn.anonymous.enabled = true'
bash "$here/auth-policy.sh" bogus x >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then pass=$((pass + 1)); else echo "FAIL usage: exit $rc, want 2"; failed=$((failed + 1)); fi
bash "$here/auth-policy.sh" check 'Bad_Project' >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then pass=$((pass + 1)); else echo "FAIL bad project id: exit $rc, want 2"; failed=$((failed + 1)); fi
# check and apply against a fake gcloud and curl: the access token must never be on a command line, where every process of the
# computer can read it.
mkdir "$tmp/bin"
printf '#!/usr/bin/env bash\necho fake-access-token\n' >"$tmp/bin/gcloud"
cat >"$tmp/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${*//$'\n'/ }" >>"$FAKE_ARGS"
case " $* " in *" -H @- "*) cat >>"$FAKE_STDIN" ;; esac
case " $* " in *" PATCH "*) ;; *) cat "$FAKE_CONFIG" ;; esac
EOF
chmod +x "$tmp/bin/gcloud" "$tmp/bin/curl"
printf '%s' "$good" >"$tmp/good.json"
for mode in check apply; do
  : >"$tmp/args"; : >"$tmp/stdin"
  PATH="$tmp/bin:$PATH" FAKE_ARGS=$tmp/args FAKE_STDIN=$tmp/stdin FAKE_CONFIG=$tmp/good.json \
    bash "$here/auth-policy.sh" "$mode" demo-project >"$tmp/out" 2>&1; rc=$?
  calls=$(grep -c . "$tmp/args"); [ "$mode" = check ] && want=1 || want=2
  if [ "$rc" = 0 ] && [ "$calls" = "$want" ] && ! grep -q fake-access-token "$tmp/args" "$tmp/out" &&
    [ "$(grep -cx 'Authorization: Bearer fake-access-token' "$tmp/stdin")" = "$want" ]; then
    pass=$((pass + 1))
  else
    echo "FAIL $mode keeps the token off the command line: exit $rc, $calls call(s)"; sed 's/^/    /' "$tmp/out" "$tmp/args"; failed=$((failed + 1))
  fi
done
echo "auth policy tests: $pass passed, $failed failed"
[ "$failed" -eq 0 ]
