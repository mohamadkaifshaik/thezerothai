#!/usr/bin/env bash
# Time to the first message of an encrypted one-to-one chat, on a connected device in profile mode: this checkout against an
# older commit, in turn (messages plan, P0 exit criterion 6). Scripted data, no server, no account.
#
#   scripts/bench-messages-phone.sh [DEVICE_ID]
#
# On Windows run it in Git Bash. DEVICE_ID is from `flutter devices`; it may be left out with one phone connected.
# IT REPLACES THE DZEROTH APP ON THAT PHONE AND REMOVES IT AT THE END, with the chats stored in it.
#
# The old code is messages P0.4 with the benchmark added and no app change: the first commit of pull request 1462, which is
# not on main. It is checked out in a temporary worktree and gets this checkout's benchmark files. ROUNDS (default 2) repeats
# old and new.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
base=efd7f95720ec9c624c38506d6c0e18ef93ed332b
rounds="${ROUNDS:-2}"
device=()
if [ "$#" -gt 0 ]; then device=(-d "$1"); fi

work="$(mktemp -d)"
old="$work/old"
cleanup() {
	git -C "$root" worktree remove --force "$old" >/dev/null 2>&1 || true
	rm -rf "$work"
}
trap cleanup EXIT
git cat-file -e "$base^{commit}" 2>/dev/null || git fetch --quiet origin refs/pull/1462/head
git worktree add --quiet --detach "$old" "$base"
for path in test/benchmark/messages_benchmark_test.dart test/features/messages/groups/fake_group_reads.dart integration_test/messages_benchmark_test.dart; do
	cp "app/$path" "$old/app/$path"
done
# Not in git, and needed for an Android build: where the SDK is.
if [ -f app/android/local.properties ]; then cp app/android/local.properties "$old/app/android/local.properties"; fi

run() { # run LABEL APP_DIR
	echo "== $1 =="
	(
		cd "$2"
		flutter drive --profile ${device[@]+"${device[@]}"} \
			--driver=test_driver/integration_test.dart \
			--target=integration_test/messages_benchmark_test.dart \
			--dart-define=MESSAGES_BENCH="$1" \
			--dart-define=MESSAGES_BENCH_OPEN_ONLY=true \
			--dart-define=MESSAGES_BENCH_RUNS=21
	) >"$work/$1.log" 2>&1 || {
		tail -n 40 "$work/$1.log"
		return 1
	}
	grep -o 'BENCH {.*}' "$work/$1.log" | sed "s/^BENCH/$1/" | tee -a "$work/results"
}

for ((i = 1; i <= rounds; i++)); do
	run "old-$i" "$old/app"
	run "new-$i" "$root/app"
done

echo
echo "Median time to the first message, in ms:"
sed -E 's/^([a-z]+-[0-9]+) .*"size":([0-9]+),"first_paint_ms":([0-9.]+).*/\2 messages  \1  \3/' "$work/results" | sort -s -n -k1,1
