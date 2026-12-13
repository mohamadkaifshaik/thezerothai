#!/usr/bin/env bash
# Usage: lcov-summary.sh <lcov.info> <path prefix>...
# Prints one Markdown table row per prefix (lines hit / lines found, percent) over the lcov records whose SF path starts
# with that prefix, for a report (nightly media coverage, media audit 4C.3). Report-only: it never gates. A prefix with no
# records prints "no records" so a moved folder shows up instead of reading as 0%. Lines are counted from DA records; a
# line seen twice (two test runs merged into one file) counts once, hit if either run hit it.
# `flutter test --coverage` records only files some test imports, so the last column counts the .dart files under the
# prefix (resolved from the current directory, the app root) that have no record at all: code no test even loads.
set -euo pipefail
fail() { echo "lcov-summary.sh: $*" >&2; exit 1; }
[ "$#" -ge 2 ] || fail "usage: lcov-summary.sh <lcov.info> <path prefix>..."
info=$1
shift
[ -f "$info" ] || fail "no lcov file at $info"

echo "| Path | Lines hit | Lines | Coverage | Files no test loads |"
echo "|---|---:|---:|---:|---:|"
recorded=$(grep '^SF:' "$info" | cut -c4- | LC_ALL=C sort -u)
for prefix in "$@"; do
	unloaded=""
	if [ -d "$prefix" ]; then
		unloaded=$(find "$prefix" -name '*.dart' ! -name '*.g.dart' ! -name '*.freezed.dart' | LC_ALL=C sort |
			LC_ALL=C comm -23 - <(echo "$recorded") | wc -l | tr -d ' ')
	fi
	awk -v unloaded="$unloaded" -v prefix="$prefix" '
		/^SF:/ { sf = substr($0, 4); keep = index(sf, prefix) == 1; next }
		keep && /^DA:/ {
			split(substr($0, 4), f, ",")
			key = sf ":" f[1]
			if (!(key in seen)) { seen[key] = 0; found++ }
			if (f[2] + 0 > 0 && !seen[key]) { seen[key] = 1; hit++ }
		}
		END {
			if (found == 0) printf "| `%s` | | | no records | %s |\n", prefix, unloaded
			else printf "| `%s` | %d | %d | %.1f%% | %s |\n", prefix, hit, found, 100 * hit / found, unloaded
		}' "$info"
done
