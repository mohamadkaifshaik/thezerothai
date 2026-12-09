#!/usr/bin/env bash
# Usage: pack-names.sh <index>/<total>      rows on stdin: <package> TAB <name> TAB <ms>
# Prints the test names of shard <index> (0-based), byte-sorted and unique, one per line.
# For `go test -run <names> ./...` shards (shard.sh go-names / go-run, `make test-int-shard`). The model: inside a shard the packages
# run in parallel but a package's tests one after another, so a shard takes about as long as its biggest package, not as the sum
# over packages. This packer therefore balances every package on its own: names are taken in order of how much of their
# package's per-shard share they use (the largest `ms / (package total / shards)` over the packages a name appears in, ties by
# name), and each goes to the shard where the largest package fill `(shard load of the package + ms) / (package total / shards)`
# over THE NAME'S OWN packages is smallest. Ties (the first name of every package sees fill 0 everywhere) go to the shard with
# the least total load, then to the lowest index, so the heaviest tests of the packages do not all land on shard 0. A name in
# two packages runs in both, so it carries a cost in each and lands in one shard.
# Limits of the model (CI run 48281822740): a test's measured time also depends on what else runs in its shard (one shared
# emulator, 4 vCPUs), so costs measured under one assignment transfer only roughly to another: the shards are balanced on the
# cost file's numbers, not necessarily in a run.
# Same shards on every machine and awk: the same double-precision operations in a fixed order (rows sorted, no array iteration
# order used for a decision), no dependence on awk specifics. A malformed row (not exactly
# three tab-separated fields, empty package or name, ms not a non-negative integer) is an error: a skipped row would be a test
# that no shard runs. CRs at the end of a row are ignored. Empty input prints nothing (the caller decides that is an error).
set -euo pipefail
usage="usage: pack-names.sh <index>/<total>   (rows <package><TAB><name><TAB><ms> on stdin)"
spec=${1:-}
[[ $spec =~ ^([0-9]+)/([0-9]+)$ ]] || { echo "$usage (got '$spec')" >&2; exit 2; }
index=$((10#${BASH_REMATCH[1]}))
total=$((10#${BASH_REMATCH[2]}))
if [ "$total" -lt 1 ] || [ "$index" -ge "$total" ]; then
	echo "shard $spec: need 0 <= index < total" >&2
	exit 2
fi
tab=$(printf '\t')

rows=$(sed 's/\r$//')
[ -n "$rows" ] || exit 0

# Per-package totals, "<package>\t<ms>", and the row check.
totals=$(printf '%s\n' "$rows" | awk -F '\t' '
	NF != 3 || $1 == "" || $2 == "" || $3 !~ /^[0-9]+$/ { printf "pack-names.sh: bad row %d: %s\n", NR, $0 > "/dev/stderr"; bad = 1; exit 1 }
	{ t[$1] += $3 }
	END { if (!bad) for (p in t) printf "%s\t%d\n", p, t[p] }' | LC_ALL=C sort)

# One line per name, "<criticality>\t<name>\t<package>=<ms>;<package>=<ms>", rows taken in (name, package) order so the sums and
# the vectors are built in a fixed order. criticality is the largest ms * shards * 1e6 / package total over the name's packages.
ordered=$(printf '%s\n' "$rows" | LC_ALL=C sort -t "$tab" -k2,2 -k1,1 | TOTALS=$totals awk -F '\t' -v n="$total" '
	BEGIN {
		m = split(ENVIRON["TOTALS"], lines, "\n")
		for (k = 1; k <= m; k++) { split(lines[k], a, "\t"); tot[a[1]] = (a[2] < 1 ? 1 : a[2]) }
	}
	function close_pkg(   crit) {
		vec = vec (vec == "" ? "" : ";") curpkg "=" curms
		crit = curms * n * 1000000 / tot[curpkg]
		if (crit > best) best = crit
		curpkg = ""; curms = 0
	}
	function flush() {
		if (curpkg != "") close_pkg()
		if (name != "") printf "%.0f\t%s\t%s\n", best, name, vec
	}
	{
		if ($2 != name) { flush(); name = $2; vec = ""; best = 0 }
		if ($1 != curpkg) { if (curpkg != "") close_pkg(); curpkg = $1; curms = 0 }
		curms += $3
	}
	END { flush() }')
printf '%s\n' "$ordered" | LC_ALL=C sort -t "$tab" -k1,1nr -k2,2 | TOTALS=$totals awk -F '\t' -v n="$total" -v want="$index" '
	BEGIN {
		m = split(ENVIRON["TOTALS"], lines, "\n")
		for (k = 1; k <= m; k++) { split(lines[k], a, "\t"); tot[a[1]] = (a[2] < 1 ? 1 : a[2]) }
		for (s = 0; s < n; s++) tl[s] = 0
	}
	{
		np = split($3, items, ";")
		bestfill = -1; bests = 0
		for (s = 0; s < n; s++) {
			f = 0
			for (k = 1; k <= np; k++) {
				split(items[k], kv, "=")
				fill = (load[s, kv[1]] + kv[2]) * n * 1000000 / tot[kv[1]]
				if (fill > f) f = fill
			}
			if (bestfill < 0 || f < bestfill || (f == bestfill && tl[s] < tl[bests])) { bestfill = f; bests = s }
		}
		for (k = 1; k <= np; k++) { split(items[k], kv, "="); load[bests, kv[1]] += kv[2]; tl[bests] += kv[2] }
		if (bests == want) print $2
	}' | LC_ALL=C sort -u
