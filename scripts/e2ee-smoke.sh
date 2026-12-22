#!/usr/bin/env bash
# scripts/e2ee-smoke.sh: the encrypted-messaging smoke test (Plan 5a Task 16). Two users, three devices, the real
# API on the Firebase emulators that `make e2ee-smoke` (root Makefile) has already started through `emulators:exec`;
# the client side is app/test/e2e_emulator/e2ee_smoke_test.dart (the real pipeline with the fake MLS engine). Then
# the groups smoke test (app/test/e2e_emulator/groups_smoke_test.dart: an encrypted group stopped by a bad commit and
# reset by its admin) and the accounts smoke test (app/test/e2e_emulator/accounts_smoke_test.dart) run against the same API.
#
# Like scripts/dev.sh, this runs as `bash scripts/e2ee-smoke.sh`, the single cmd.exe-safe line `emulators:exec` gets on
# Windows; everything else (trap, background job, loops) lives here, under a real bash.
#
# The API is built ONCE into a private temp dir and that binary is started in the background, so the pid remembered
# below is the server's own (`go run` would leave a child process holding the port). The trap stops only that pid.
# The script exits with the test's status.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PORT=8081
export PORT

# Feature flags, emulator-only values (backend/pkg/platform/config/config.go):
# - messaging and e2ee_dm on for everyone: the scenario sends, registers devices and starts encryption;
# - graph on (the follows the scenario starts from; already the local default);
# - reports on (step 9 reports a decrypted message);
# - groups, groups_reset and groups_outbox on (the groups smoke test);
# - dm_replies on (step 4a; no RPC checks it: the flag only tells the app);
# - device_sign_out off: step 7's REMOTE removal must not cut the account's other sessions, or the removed device
#   would see SESSION_ENDED instead of finding out that it was removed (the scenario's removed-elsewhere check);
# - public_ids for an allowlist of the second pair only (users c and d of this run), so step 9a sees the flag on
#   (c, d) and off (a, b) against one API.
smoke_run="r$(date +%s)"
export FEATURE_MESSAGING=on
export FEATURE_E2EE_DM=on
export FEATURE_GRAPH=on
export FEATURE_REPORTS=on
export FEATURE_GROUPS=on
export FEATURE_GROUPS_RESET=on
export FEATURE_GROUPS_OUTBOX=on
export FEATURE_DM_REPLIES=on
export FEATURE_DEVICE_SIGN_OUT=off
export FEATURE_PUBLIC_IDS=allowlist
export FEATURE_PUBLIC_IDS_ALLOWLIST="e2eesmoke-${smoke_run}-c,e2eesmoke-${smoke_run}-d"
# Every device of the test calls from the same loopback address; the per-IP limits (120 a minute by default) would
# count four users' devices as one client.
export RATE_LIMIT_PER_IP_PER_MIN=100000
export RATE_LIMIT_PRE_AUTH_IP_PER_MIN=100000
# The per-user messaging and key-directory limits are shared by all of a user's devices (A1 and A2 here), and the
# test nudges far more often than an app would (a push, a resume and an inbox refresh every few seconds while it
# waits), so the defaults (read 30, sync 60, commit 20, keys read 60 a minute) would refuse the test's own polling.
# The client's budgets are still exercised; a refusal of any RPC is recorded and printed with every failure.
export RATE_LIMIT_MESSAGES_READ_PER_MIN=100000
export RATE_LIMIT_MESSAGES_SYNC_PER_MIN=100000
export RATE_LIMIT_MESSAGES_COMMIT_PER_MIN=100000
export RATE_LIMIT_KEYS_READ_PER_MIN=100000

auth_host="${FIREBASE_AUTH_EMULATOR_HOST:-127.0.0.1:9099}"
project="${FIREBASE_PROJECT_ID:-demo-dzeroth-local}"

tmp="$(mktemp -d)"
api_pid=""
cleanup() {
	if [ -n "$api_pid" ]; then
		kill "$api_pid" 2>/dev/null || true
		wait "$api_pid" 2>/dev/null || true
	fi
	rm -rf "$tmp"
}
# Cleanup runs once, on exit; an interrupt or a termination ends the script (with the usual status) instead of
# continuing after the cleanup.
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# The checks below and the readiness wait need curl: say so now rather than fail obscurely later.
command -v curl >/dev/null || {
	echo "e2ee-smoke: curl is required (stale-API check and readiness wait); install it and retry" >&2
	exit 1
}

# A server already answering on the port (a stale API from an earlier run) would take the test's calls with other
# flags: refuse to start rather than test it.
if curl -fsS --max-time 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
	echo "e2ee-smoke: something already answers on port $PORT; stop it first" >&2
	exit 1
fi

exe="$(cd "$root/backend" && go env GOEXE)"
api_bin="$tmp/dzeroth-api$exe"
opsctl_bin="$tmp/opsctl$exe"
(cd "$root/backend" && go build -o "$api_bin" ./cmd/api && go build -o "$opsctl_bin" ./cmd/opsctl)
# Step 10a runs opsctl (`messages takedown`, against the Firestore emulator this process inherits) from the test
# process, which on Windows needs the native path.
opsctl_native="$opsctl_bin"
if command -v cygpath >/dev/null 2>&1; then
	opsctl_native="$(cygpath -w "$opsctl_bin")"
fi
"$api_bin" >"$tmp/api.log" 2>&1 &
api_pid=$!

ready=0
for _ in $(seq 1 60); do
	if ! kill -0 "$api_pid" 2>/dev/null; then
		break
	fi
	if curl -fsS --max-time 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
		ready=1
		break
	fi
	sleep 1
done
# The answer must come from the binary started here: it is still running.
if [ "$ready" = 1 ] && ! kill -0 "$api_pid" 2>/dev/null; then
	ready=0
fi
if [ "$ready" != 1 ]; then
	echo "e2ee-smoke: the API did not answer /health on port $PORT; its last log lines:" >&2
	tail -n 40 "$tmp/api.log" >&2 || true
	exit 1
fi

# Step 10a's `opsctl messages takedown` is a moderator command: it needs a staff actor. A fixed uid is bootstrapped as
# the first ADMIN; on an emulator an earlier run already bootstrapped it, so a closed bootstrap is fine.
export OPSCTL_ACTOR=e2ee-smoke-operator
"$opsctl_bin" staff bootstrap --project "$project" --uid "$OPSCTL_ACTOR" >/dev/null 2>&1 || true

status=0
(cd "$root/app" && flutter test test/e2e_emulator/e2ee_smoke_test.dart \
	--dart-define=E2EE_SMOKE_API="http://127.0.0.1:$PORT" \
	--dart-define=E2EE_SMOKE_AUTH="$auth_host" \
	--dart-define=E2EE_SMOKE_PROJECT="$project" \
	--dart-define=E2EE_SMOKE_RUN="$smoke_run" \
	--dart-define=E2EE_SMOKE_OPSCTL="$opsctl_native") || status=$?
if [ "$status" != 0 ]; then
	echo "e2ee-smoke: the test failed ($status); the API's last log lines:" >&2
	tail -n 60 "$tmp/api.log" >&2 || true
fi

# The groups smoke test runs against the same API, with its own accounts (e2eesmoke-<run>-ga, -gb and -gc). It runs even
# when the messaging test failed, so one run reports both.
groups_status=0
(cd "$root/app" && flutter test test/e2e_emulator/groups_smoke_test.dart \
	--dart-define=GROUPS_SMOKE_API="http://127.0.0.1:$PORT" \
	--dart-define=GROUPS_SMOKE_AUTH="$auth_host" \
	--dart-define=GROUPS_SMOKE_PROJECT="$project" \
	--dart-define=GROUPS_SMOKE_RUN="$smoke_run") || groups_status=$?
if [ "$groups_status" != 0 ]; then
	echo "e2ee-smoke: the groups test failed ($groups_status); the API's last log lines:" >&2
	tail -n 60 "$tmp/api.log" >&2 || true
	if [ "$status" = 0 ]; then
		status=$groups_status
	fi
fi

# The accounts smoke test (audit Phase E) runs against the same API: sign-up to Home, a kill between sign-up and the
# profile, an account switch, and a deletion. It makes its own accounts (acsmoke-<run>-...), none on the public_ids
# allowlist above. It runs even when the messaging test failed, so one run reports both.
accounts_status=0
(cd "$root/app" && flutter test test/e2e_emulator/accounts_smoke_test.dart \
	--dart-define=ACCOUNTS_SMOKE_API="http://127.0.0.1:$PORT" \
	--dart-define=ACCOUNTS_SMOKE_AUTH="$auth_host" \
	--dart-define=ACCOUNTS_SMOKE_PROJECT="$project" \
	--dart-define=ACCOUNTS_SMOKE_RUN="$smoke_run") || accounts_status=$?
if [ "$accounts_status" != 0 ]; then
	echo "e2ee-smoke: the accounts test failed ($accounts_status); the API's last log lines:" >&2
	tail -n 60 "$tmp/api.log" >&2 || true
	if [ "$status" = 0 ]; then
		status=$accounts_status
	fi
fi
exit "$status"
