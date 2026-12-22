#!/usr/bin/env bash
# Measures the encrypted messages: time to the first message and to a drawn inbox, rows decrypted, frame build times
# (app/test/benchmark/messages_benchmark_test.dart). No server, no emulators.
#
#   scripts/bench-messages.sh LABEL OUT.json
#
# Compare two runs only when they come from the same computer. Run it with nothing else busy.
set -euo pipefail
label="${1:?usage: bench-messages.sh LABEL OUT.json}"
out="${2:?usage: bench-messages.sh LABEL OUT.json}"
mkdir -p "$(dirname "$out")"
out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
cd "$(dirname "$0")/../app"
flutter test test/benchmark/messages_benchmark_test.dart \
	--dart-define=MESSAGES_BENCH="$label" --dart-define=MESSAGES_BENCH_OUT="$out"
