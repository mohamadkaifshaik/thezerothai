#!/usr/bin/env bash
# Usage: refresh-timings.sh flutter <job log>...       -> scripts/ci/timings/flutter.tsv     (ms per test file)
#        refresh-timings.sh go-names <job log>...      -> scripts/ci/timings/go-names.tsv   (ms per top-level Go test name)
#        refresh-timings.sh go-packages <job log>...   -> scripts/ci/timings/go-packages.tsv (ms per package with unit tests)
#        refresh-timings.sh go-costs <-v job log>...   -> scripts/ci/timings/go-test-costs.tsv (ms per package and top-level Go test name)
# Regenerates the timing files scripts/ci/shard.sh packs shards by (greedy, longest first). Each file is "<ms>\t<item>" (go-test-costs.tsv: "<ms>\t<package>\t<name>").
# shard.sh treats an item missing from a file as unmeasured and estimates it, so a stale file is slower, never wrong;
# refresh it now and then (after a big test is added or a suite doubles), from the logs of ONE recent green ci.yml run:
#   gh run list --workflow ci.yml --status success --limit 5
#   gh run view <run-id> --json jobs --jq '.jobs[] | [.databaseId, .name] | @tsv'
#   gh api --allow-escape-sequences repos/{owner}/{repo}/actions/jobs/<job-id>/logs > shard-<i>.log     (one per shard job)
#   bash scripts/ci/refresh-timings.sh flutter flutter-shard-*.log        # "flutter test (shard i of n)" jobs
#   bash scripts/ci/refresh-timings.sh go-names int-shard-*.log           # "make test-int (shard i of n)" jobs
#   bash scripts/ci/refresh-timings.sh go-packages unit-shard-*.log       # "go unit tests (shard i of n)" jobs
# How the numbers are derived (all of them estimates; CI logs carry no per-item clock):
#   flutter: flutter's github reporter prints one timestamped line per test; the time between a line and the one before
#     it in the same log is charged to the file of the later line (files run concurrently, so this is a rough share).
#   go-names: `go test` prints one `ok <pkg> <seconds>` line per package, not per test. For each shard log, a package's
#     seconds (less 1 s of startup) are split evenly over the package's test names that ran in that shard, so heavy
#     tests show up as heavy only through the shard they happened to share with their neighbours; a name two packages
#     share gets both shares. The names of a shard come from `shard.sh go-names <i>/<n>` as it is now: run this on the
#     logs of a run made at this checkout's test set and with the timings (or SHARD_TIMINGS_DIR=<none>) that run used.
#     That even split hides a package's heavy tests (internal/apiserver runs in every shard and made the shards uneven), so
#     when the logs are `go test -v` output (run test-int once with -v for a refresh; CI does not), a name's time is
#     its own `--- PASS: <name> (<s>s)` line (FAIL and SKIP lines too; subtests, which are indented, are not counted),
#     summed over the packages that print it, and the rule above is not used. All logs must be one kind or the other.
#   go-packages: the package's `ok` seconds plus 1.5 s for compiling and linking its race test binary.
#   go-costs: what pack-names.sh packs test-int by (shard.sh go-names|go-run uses it when it matches the checkout). Packages run in
#     parallel inside a shard and a package's tests one after another (a package's per-test seconds add up to its `ok` seconds
#     within a few percent), so, as a model, a shard takes about as long as its biggest package (a test's time also depends on
#     what else runs in its shard, so one run's costs transfer only roughly to another assignment): the cost is kept per package and per name, from the
#     `--- PASS|FAIL|SKIP: Name (s)` lines of `go test -v` output, each charged to the package of the `ok` line that follows. Needs a
#     verbose, green run of the test-int shards (CI runs them without -v):
#       gh workflow run ci.yml --ref <branch> -f verbose_test_int=true      then download the "make test-int (shard i of n)" logs as above
#       bash scripts/ci/refresh-timings.sh go-costs int-shard-*.log
# Needs bash, awk, grep, sed. BACKEND_DIR (default backend) names the Go module for go-names. REFRESH_OUT_DIR (default
# scripts/ci/timings) is where the file is written; SHARD_TIMINGS_DIR is only read, by the shard.sh calls of plain go-names.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
out=${REFRESH_OUT_DIR:-$root/scripts/ci/timings}
usage="usage: refresh-timings.sh flutter|go-names|go-packages|go-costs <job log>..."
mode=${1:-}
[ "$#" -ge 2 ] || { echo "$usage" >&2; exit 2; }
shift
for f in "$@"; do [ -f "$f" ] || { echo "refresh-timings.sh: no log at $f" >&2; exit 2; }; done
tab=$(printf '\t')
vline='^[0-9-]+T[0-9:.]+Z --- (PASS|FAIL|SKIP): [^ ]+ \('
# A log is `go test -v` output only if it has top-level "=== RUN" or "--- PASS:" lines: a plain run prints "--- FAIL:" for a failing test too.
vdetect='^[0-9-]+T[0-9:.]+Z (=== RUN |--- PASS: )'

# clean <log>...: ANSI colour and CRs out, the logs one after the other with a marker line after each.
clean() {
	local f
	for f in "$@"; do
		sed -e 's/\x1b\[[0-9;]*[A-Za-z]//g' -e 's/\r$//' "$f"
		echo "@@LOG-END"
	done
}

# go-names logs are either all `go test -v` output (top-level "--- PASS: Name (1.23s)" lines) or all plain; mode go-names-verbose
# is the first kind. (grep -c reads every line: a `grep -q` would SIGPIPE the sed under pipefail.)
if [ "$mode" = go-costs ]; then
	for f in "$@"; do
		if [ "$(clean "$f" | grep -cE "$vdetect" || true)" -eq 0 ]; then
			echo "refresh-timings.sh: $f has no go test -v output (top-level '=== RUN' or '--- PASS:' lines): run test-int with -v" >&2
			exit 2
		fi
	done
fi
if [ "$mode" = go-names ]; then
	verbose=0
	for f in "$@"; do
		if [ "$(clean "$f" | grep -cE "$vdetect" || true)" -gt 0 ]; then verbose=$((verbose + 1)); fi
	done
	if [ "$verbose" -gt 0 ] && [ "$verbose" -lt "$#" ]; then
		echo "refresh-timings.sh: go-names logs mix -v output and plain output: give one kind" >&2
		exit 2
	fi
	if [ "$verbose" -gt 0 ]; then mode=go-names-verbose; fi
fi

# ok_lines <log>...: "<package relative to backend>\t<ms>" for every passing package, "@@LOG-END" after each log.
ok_lines() {
	clean "$@" | awk -F '\t' '
		/^@@LOG-END/ { print; next }
		/Z ok[ \t]/ {
			pkg = $2; sec = $3
			sub(/.*\/backend\//, "", pkg); sub(/s$/, "", sec)
			if (sec ~ /^[0-9.]+$/) printf "%s\t%d\n", pkg, sec * 1000 + 0.5
		}'
}

case "$mode" in
flutter)
	clean "$@" | awk '
		/^@@LOG-END/ { prev = 0; next }
		/^[0-9-]+T[0-9:.]+Z / && /\/app\/test\/[^ ]*_test\.dart: / {
			split($1, a, "T"); split(a[2], t, ":"); s = t[1] * 3600 + t[2] * 60 + t[3]
			i = index($0, "/app/test/"); p = substr($0, i + 5); j = index(p, "_test.dart: "); p = substr(p, 1, j + 9)
			ms[p] += prev ? (s - prev) * 1000 : 0
			seen[p] = 1; prev = s
		}
		END { for (p in seen) printf "%d\t%s\n", (ms[p] < 100 ? 100 : ms[p] + 0.5), p }' |
		LC_ALL=C sort -t "$tab" -k2,2 >"$out/flutter.tsv" ;;
go-names)
	# <package>\t<name> for every top-level test name, the set shard.sh go-names finds.
	(cd "$root/${BACKEND_DIR:-backend}" && { grep -rE --include='*_test.go' --exclude-dir=testdata '^func (Test|Example|Fuzz)[[:alnum:]_]*\(' . || true; }) |
		sed -E 's#^\./(.*)/[^/]*_test\.go:func ([[:alnum:]_]+)\(.*#\1\t\2#' |
		LC_ALL=C sort -u | awk -F '\t' '$2 != "TestMain"' >"$out/.pkgnames.tmp"
	: >"$out/.weights.tmp"
	for f in "$@"; do
		# Which shard this log is: the job prints "==> go test, test-int shard <i>/<n> (...)".
		spec=$(clean "$f" | sed -n 's/.*==> go test, test-int shard \([0-9][0-9]*\/[0-9][0-9]*\).*/\1/p' | head -n 1)
		[ -n "$spec" ] || { echo "refresh-timings.sh: $f has no '==> go test, test-int shard i/n' line" >&2; exit 2; }
		bash "$root/scripts/ci/shard.sh" go-names "$spec" >"$out/.shardnames.tmp"
		ok_lines "$f" >"$out/.ok.tmp"
		# Per package of this log: its seconds (less 1 s startup) are split over the package's names that ran in this shard.
		awk -F '\t' '
			FILENAME ~ /\.ok\.tmp$/ { if ($1 != "@@LOG-END") t[$1] = $2; next }
			FILENAME ~ /\.shardnames\.tmp$/ { inshard[$1] = 1; next }
			{ if ($2 in inshard) { n[$1]++; pk[++m] = $1; nm[m] = $2 } }
			END {
				for (i = 1; i <= m; i++) {
					v = t[pk[i]] - 1000
					printf "%d\t%s\n", (v < 0 ? 0 : v) / n[pk[i]], nm[i]
				}
			}' "$out/.ok.tmp" "$out/.shardnames.tmp" "$out/.pkgnames.tmp" >>"$out/.weights.tmp"
	done
	awk -F '\t' '{ w[$2] += $1 } END { for (x in w) printf "%d\t%s\n", (w[x] < 10 ? 10 : w[x]), x }' "$out/.weights.tmp" |
		LC_ALL=C sort -t "$tab" -k2,2 >"$out/go-names.tsv"
	rm -f "$out"/.pkgnames.tmp "$out"/.weights.tmp "$out"/.shardnames.tmp "$out"/.ok.tmp ;;
go-names-verbose)
	# One row per top-level name: its --- line seconds, summed over every package that prints the name (shard.sh -run runs
	# the name in each of them), at least 10 ms. Subtest lines are indented, so the pattern (which needs "Z ---") skips them.
	clean "$@" | VLINE=$vline awk '
		/^@@LOG-END/ { next }
		$0 ~ ENVIRON["VLINE"] {
			sec = $5; gsub(/[()s]/, "", sec)
			ms[$4] += sec * 1000
		}
		END { for (x in ms) printf "%d\t%s\n", (ms[x] < 10 ? 10 : int(ms[x] + 0.5)), x }' |
		LC_ALL=C sort -t "$tab" -k2,2 >"$out/go-names.tsv" ;;
go-costs)
	# <ms>\t<package>\t<name>: each top-level --- line is charged to the package of the "ok <pkg>" line that closes its block
	# (package relative to backend/); a block closed by "FAIL <pkg>" is dropped; a name's times add up within a package; 10 ms floor.
	clean "$@" | VLINE=$vline awk '
		/^@@LOG-END/ { k = 0; next }
		$0 ~ ENVIRON["VLINE"] {
			split($0, t, " "); sec = t[5]; gsub(/[()s]/, "", sec)
			k++; nm[k] = t[4]; sc[k] = sec * 1000
			next
		}
		/Z ok[ \t]/ {
			split($0, b, "\t"); pkg = b[2]; sub(/.*\/backend\//, "", pkg)
			for (j = 1; j <= k; j++) ms[pkg SUBSEP nm[j]] += sc[j]
			k = 0; next
		}
		/Z FAIL[ \t]/ { k = 0 }
		END { for (key in ms) { split(key, kk, SUBSEP); printf "%d\t%s\t%s\n", (ms[key] < 10 ? 10 : int(ms[key] + 0.5)), kk[1], kk[2] } }' |
		LC_ALL=C sort -t "$tab" -k2,2 -k3,3 >"$out/go-test-costs.tsv" ;;
go-packages)
	ok_lines "$@" | awk -F '\t' '!/^@@LOG-END/ { printf "%d\t./%s\n", $2 + 1500, $1 }' |
		LC_ALL=C sort -t "$tab" -k2,2 >"$out/go-packages.tsv" ;;
*) echo "$usage" >&2; exit 2 ;;
esac
kind=${mode%-verbose}
if [ "$mode" = go-costs ]; then kind=go-test-costs; fi
echo "wrote $(wc -l <"$out/$kind.tsv" | tr -d ' ') rows to $out/$kind.tsv"
