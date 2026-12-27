#!/usr/bin/env bash
# Usage: android-crypto-tests.sh [<device serial>]   (default emulator-5554; run from anywhere, flutter and adb on PATH)
# Runs the encryption tests that need a real Android device: the Rust MLS library through its bridge, the vault key in the
# Android Keystore, the vault database and session, and the device keys. nightly.yml runs it on an emulator; it also runs on
# a phone. Every target is attempted, and any failure fails the script.
# A target whose tests were all skipped passes in Flutter, so each log must also say that tests passed: these tests are skipped
# on other platforms, and a wrong platform check would otherwise turn them off unseen.
set -uo pipefail
cd "$(dirname "$0")/../../app" || exit 1
device=${1:-emulator-5554}
port=${MLS_VECTORS_PORT:-8089}
log=$(mktemp)
trap 'rm -f "$log"' EXIT
failed=()

run() { # run <target> <command...>
  local name=$1; shift
  echo "::group::$name"
  if "$@" 2>&1 | tee "$log"; then
    grep -q 'All tests passed' "$log" || { echo "::error::$name: no test ran"; failed+=("$name"); }
  else
    echo "::error::$name failed"
    failed+=("$name")
  fi
  echo "::endgroup::"
}

# The driver serves the test vectors on the host; the device's own port must lead there.
adb -s "$device" reverse "tcp:$port" "tcp:$port" || exit 1
run crypto_engine_test flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/crypto_engine_test.dart -d "$device" "--dart-define=MLS_VECTORS_PORT=$port"
for t in vault_key_channel_test vault_cipher_test vault_database_test vault_session_test device_keys_test; do
  # The reporter is named: on GitHub Actions the default one words its last line in another way.
  run "$t" flutter test --reporter expanded "integration_test/$t.dart" -d "$device"
done

if [ "${#failed[@]}" -gt 0 ]; then
  echo "failed: ${failed[*]}" >&2
  exit 1
fi
echo "every Android encryption target passed"
