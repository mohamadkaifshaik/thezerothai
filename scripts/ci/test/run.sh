#!/usr/bin/env bash
# Fixture tests for the CI shard scripts (scripts/ci). No network, no toolchains: shard.sh runs against a throwaway
# app/backend tree and against this checkout, cover.sh merge against made-up profiles. cover.sh gate needs Go and the
# real sources, so `make test` and `make test-int-cover` exercise it in CI instead.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
ci=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# The fixture cases below pin the untimed packing; the timed packing has its own cases and a repo-wide run further down.
export SHARD_TIMINGS_DIR=$tmp/no-timings
pass=0
failed=0

# expect <name> <want-exit> <command...>   (stdout goes to $tmp/out, stderr to $tmp/err)
expect() {
	local name=$1 want=$2
	shift 2
	"$@" >"$tmp/out" 2>"$tmp/err"
	local rc=$?
	if [ "$rc" = "$want" ]; then
		pass=$((pass + 1))
	else
		echo "FAIL $name: exit $rc, want $want"
		sed 's/^/    /' "$tmp/out" "$tmp/err"
		failed=$((failed + 1))
	fi
}
# expect_out <name> <want stdout> <command...>: exit 0 and exactly that stdout
expect_out() {
	local name=$1 want=$2
	shift 2
	expect "$name" 0 "$@"
	if [ "$(cat "$tmp/out")" != "$want" ]; then
		echo "FAIL $name: stdout differs"
		diff <(printf '%s\n' "$want") "$tmp/out" | sed 's/^/    /'
		failed=$((failed + 1))
	fi
}
# expect_err <name> <pattern> <command...>: exit 1 and stderr containing the pattern
expect_err() {
	local name=$1 pat=$2
	shift 2
	expect "$name" 1 "$@"
	if ! grep -q -- "$pat" "$tmp/err"; then
		echo "FAIL $name: stderr lacks '$pat'"
		sed 's/^/    /' "$tmp/err"
		failed=$((failed + 1))
	fi
}

shard() { bash "$ci/shard.sh" "$@"; }

# --- usage ---
expect usage-none 2 shard
expect usage-mode 2 shard unit-files 0/1
expect usage-spec 2 shard go-run 1
expect usage-nan 2 shard go-run a/b
expect usage-zero-total 2 shard go-run 0/0
expect usage-index-too-big 2 shard flutter-files 3/3

# --- fixture tree ---
fx=$tmp/fx
mkdir -p "$fx/app/test/b" "$fx/app/test/support" "$fx/app/lib" "$fx/backend/p1/testdata" "$fx/backend/p2"
# bytes <n>: n bytes (x) on stdout
bytes() { head -c "$1" /dev/zero | tr '\0' x; }
bytes 10 >"$fx/app/test/a_test.dart"
bytes 30 >"$fx/app/test/b/a_test.dart"
bytes 20 >"$fx/app/test/b/c_test.dart"
bytes 20 >"$fx/app/test/z_test.dart"
printf 'aaaaa\nbbbbb\n' >"$fx/app/test/lf_test.dart"         # 12 bytes
printf 'aaaaa\r\nbbbbb\r\n' >"$fx/app/test/crlf_test.dart" # 14 bytes, 12 without CRs
: >"$fx/app/test/e_test.dart"
touch "$fx/app/test/support/helpers.dart" "$fx/app/lib/not_test.dart.txt"
cat >"$fx/backend/p1/a_test.go" <<'EOF'
package p1

func TestMain(m *testing.M) {}
func TestB(t *testing.T) {}
func TestA(t *testing.T) {}
func ExampleA() {}
func FuzzParse(f *testing.F) {}
func helper() {}
	func TestIndentedIsNotTopLevel(t *testing.T) {}
EOF
cat >"$fx/backend/p2/b_test.go" <<'EOF'
//go:build integration

package p2

func TestA(t *testing.T) {}
func TestC_sub(t *testing.T) {}
EOF
echo 'func TestInTestdata(t *testing.T) {}' >"$fx/backend/p1/testdata/x_test.go"
echo 'func TestNotATestFile(t *testing.T) {}' >"$fx/backend/p1/a.go"
fxenv=(env APP_DIR="$fx/app" BACKEND_DIR="$fx/backend")

# Bin packing, largest first, ties by name: b/a 30, b/c 20, z 20, crlf 12, lf 12, a 10, e 0; each into the lightest
# shard, ties to the lowest index. Output is byte-sorted.
lines() { printf '%s\n' "$@"; }
expect_out flutter-all "$(lines test/a_test.dart test/b/a_test.dart test/b/c_test.dart test/crlf_test.dart test/e_test.dart \
	test/lf_test.dart test/z_test.dart)" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 0/1
# 2 shards: 0 gets b/a(30) crlf(42) a(52) e(52, tie to 0); 1 gets b/c(20) z(40) lf(52)
expect_out flutter-0of2 "$(lines test/a_test.dart test/b/a_test.dart test/crlf_test.dart test/e_test.dart)" \
	"${fxenv[@]}" bash "$ci/shard.sh" flutter-files 0/2
expect_out flutter-1of2 "$(lines test/b/c_test.dart test/lf_test.dart test/z_test.dart)" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 1/2
# 3 shards pin both tie rules: b/c before z (by name, so b/c gets the empty shard 1), crlf before lf (by name) into
# shard 1 (lowest index of the equal loads 20/20), e into shard 1 (lowest index of the equal loads 32/32).
expect_out flutter-0of3 "$(lines test/a_test.dart test/b/a_test.dart)" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 0/3
expect_out flutter-1of3 "$(lines test/b/c_test.dart test/crlf_test.dart test/e_test.dart)" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 1/3
expect_out flutter-2of3 "$(lines test/lf_test.dart test/z_test.dart)" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 2/3
expect_out flutter-leading-zero "$(lines test/lf_test.dart test/z_test.dart)" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 02/03
expect_err flutter-empty "is empty" "${fxenv[@]}" bash "$ci/shard.sh" flutter-files 7/8
# CRs do not count: p is 25 bytes, q 30 in CRLF but 24 without CRs, so p is the larger and goes first (to shard 0).
crlf=$tmp/crlf
mkdir -p "$crlf/app/test"
printf 'aaaa\n%.0s' 1 2 3 4 5 >"$crlf/app/test/p_test.dart"
printf 'aaa\r\n%.0s' 1 2 3 4 5 6 >"$crlf/app/test/q_test.dart"
expect_out flutter-crlf "test/p_test.dart" env APP_DIR="$crlf/app" bash "$ci/shard.sh" flutter-files 0/2
mkdir -p "$tmp/noapp/test"
expect_err flutter-no-tests "is empty" env APP_DIR="$tmp/noapp" bash "$ci/shard.sh" flutter-files 0/1

# Names, sorted and unique (TestA is in both packages; TestMain, testdata/, non-_test.go and indented decls are out):
# ExampleA FuzzParse TestA TestB TestC_sub
expect_out go-all '^(ExampleA|FuzzParse|TestA|TestB|TestC_sub)$' "${fxenv[@]}" bash "$ci/shard.sh" go-run 0/1
expect_out go-0of2 '^(ExampleA|TestA|TestC_sub)$' "${fxenv[@]}" bash "$ci/shard.sh" go-run 0/2
expect_out go-1of2 '^(FuzzParse|TestB)$' "${fxenv[@]}" bash "$ci/shard.sh" go-run 1/2
expect_out go-leading-zero '^(FuzzParse|TestB)$' "${fxenv[@]}" bash "$ci/shard.sh" go-run 01/02
expect_err go-empty "is empty" "${fxenv[@]}" bash "$ci/shard.sh" go-run 5/6
mkdir -p "$tmp/nobackend"
expect_err go-no-tests "is empty" env BACKEND_DIR="$tmp/nobackend" bash "$ci/shard.sh" go-run 0/1

expect_out go-names-1of2 "$(printf '%s\n' FuzzParse TestB)" "${fxenv[@]}" bash "$ci/shard.sh" go-names 1/2

# Packages: every directory with a unit test file (not testdata/, .x/ or _x/). p2 has only an integration-tagged test
# file, so it is out. p1 also gets a 5000-byte integration file that weighs 0: p3 (1000+) is the heaviest and packs first.
mkdir -p "$fx/backend/p3" "$fx/backend/.hidden" "$fx/backend/_skip"
{ echo 'package p3'; bytes 1000; echo; } >"$fx/backend/p3/c_test.go"
{ printf '//go:build integration\n\npackage p1\n'; bytes 5000; echo; } >"$fx/backend/p1/big_integration_test.go"
echo 'package h' >"$fx/backend/.hidden/h_test.go"
echo 'package s' >"$fx/backend/_skip/s_test.go"
expect_out go-packages-all "$(lines ./p1 ./p3)" "${fxenv[@]}" bash "$ci/shard.sh" go-packages 0/1
expect_out go-packages-0of2 ./p3 "${fxenv[@]}" bash "$ci/shard.sh" go-packages 0/2
expect_out go-packages-1of2 ./p1 "${fxenv[@]}" bash "$ci/shard.sh" go-packages 1/2
expect_err go-packages-empty "is empty" "${fxenv[@]}" bash "$ci/shard.sh" go-packages 2/3
# Only the exact `//go:build integration` line marks an integration file: a package whose only test is !integration
# (or any other constraint) is a unit package and must be listed, never silently dropped.
mkdir -p "$fx/backend/p4"
printf '//go:build !integration\n\npackage p4\n' >"$fx/backend/p4/d_test.go"
expect_out go-packages-not-integration "$(lines ./p1 ./p3 ./p4)" "${fxenv[@]}" bash "$ci/shard.sh" go-packages 0/1
expect_err go-packages-none "is empty" env BACKEND_DIR="$tmp/nobackend" bash "$ci/shard.sh" go-packages 0/1

# --- timed packing: <SHARD_TIMINGS_DIR>/<kind>.tsv, "<ms>	<item>" ---
tm=$tmp/timings
mkdir -p "$tm"
timed=(env SHARD_TIMINGS_DIR="$tm" APP_DIR="$fx/app" BACKEND_DIR="$fx/backend")
# Fully timed (CRLF line endings, a stale row for a file that does not exist): z 100, b/c 90, lf 80, b/a 5, a 5, crlf 5, e 5.
# Greedy, longest first, ties by name, 2 shards: z->0 (100), b/c->1 (90), lf->1 (170), a/b-a/crlf/e (5 each, ties by name)
# -> shard 0 (105), 0 (110), 0 (115)... shard 0 stays lighter than 170, so shard 0 gets all four.
printf '100	test/z_test.dart
90	test/b/c_test.dart
80	test/lf_test.dart
5	test/b/a_test.dart
5	test/a_test.dart
5	test/crlf_test.dart
5	test/e_test.dart
999	test/gone_test.dart
' >"$tm/flutter.tsv"
expect_out flutter-timed-0of2 "$(lines test/a_test.dart test/b/a_test.dart test/crlf_test.dart test/e_test.dart test/z_test.dart)" 	"${timed[@]}" bash "$ci/shard.sh" flutter-files 0/2
expect_out flutter-timed-1of2 "$(lines test/b/c_test.dart test/lf_test.dart)" "${timed[@]}" bash "$ci/shard.sh" flutter-files 1/2
# Mixed: only lf (12 bytes, 6000 ms) and z (20 bytes, 200 ms) are measured, so 6200/32 = 193 ms per byte; the rest are
# estimated: b/a 30 bytes 5812, b/c 20 bytes 3875, crlf 12 bytes 2325, a 10 bytes 1937, e 0. Longest first: lf->0, b/a->1,
# b/c->1 (9687), crlf->0 (8325), a->0 (10262), z->1 (9887), e->1.
printf '6000	test/lf_test.dart
200	test/z_test.dart
' >"$tm/flutter.tsv"
expect_out flutter-mixed-0of2 "$(lines test/a_test.dart test/crlf_test.dart test/lf_test.dart)" "${timed[@]}" bash "$ci/shard.sh" flutter-files 0/2
expect_out flutter-mixed-1of2 "$(lines test/b/a_test.dart test/b/c_test.dart test/e_test.dart test/z_test.dart)" 	"${timed[@]}" bash "$ci/shard.sh" flutter-files 1/2
# A timing file that matches nothing here is the by-size packing again.
printf '5	test/elsewhere_test.dart
' >"$tm/flutter.tsv"
expect_out flutter-stale-only "$(lines test/a_test.dart test/b/a_test.dart test/crlf_test.dart test/e_test.dart)" "${timed[@]}" bash "$ci/shard.sh" flutter-files 0/2
# go-names: TestA 100, TestB 100, TestC_sub 1 measured; ExampleA and FuzzParse unmeasured weigh the mean (67). Longest first, ties by name:
# TestA->0, TestB->1, ExampleA(67)->0? loads 100/100 tie -> 0 (167), FuzzParse(67)->1 (167), TestC_sub(1)->0.
printf '100	TestA
100	TestB
1	TestC_sub
' >"$tm/go-names.tsv"
expect_out go-timed-0of2 '^(ExampleA|TestA|TestC_sub)$' "${timed[@]}" bash "$ci/shard.sh" go-run 0/2
expect_out go-timed-1of2 '^(FuzzParse|TestB)$' "${timed[@]}" bash "$ci/shard.sh" go-run 1/2
# Heavy names are spread, not clustered by sort order: TestA and TestB (heavy) land in different shards of 2.
printf '100	TestA
100	TestB
1	TestC_sub
1	ExampleA
1	FuzzParse
' >"$tm/go-names.tsv"
expect_out go-timed-heavy-split-1 "$(lines TestB)" "${timed[@]}" bash "$ci/shard.sh" go-names 1/3
# go-packages: p1 has a 20-byte... measured p1 5000 ms, p3 100 ms; p4 unmeasured (estimated from bytes).
printf '5000	./p1
100	./p3
' >"$tm/go-packages.tsv"
expect_out go-packages-timed-0of2 ./p1 "${timed[@]}" bash "$ci/shard.sh" go-packages 0/2
expect_out go-packages-timed-1of2 "$(lines ./p3 ./p4)" "${timed[@]}" bash "$ci/shard.sh" go-packages 1/2

# --- per-package packing: <SHARD_TIMINGS_DIR>/go-test-costs.tsv, "<ms>	<package>	<name>" (pack-names.sh) ---
# Fixture tests: p1 has ExampleA FuzzParse TestA TestB, p2 has TestA TestC_sub (TestA is in both packages). All 1000 ms: p1 totals
# 4000, p2 2000. With 2 shards each shard must get 2000 ms of p1 and 1000 ms of p2. By hand: TestA and TestC_sub (the largest
# share of their package, 1e6) first: TestA -> shard 0, TestC_sub -> shard 1 (p2 is already 1000 on shard 0); ExampleA -> shard 1
# (p1 1000 vs 0), FuzzParse -> shard 0 (tie, lowest index), TestB -> shard 1 (p1 2000 vs 1000).
cm=$tmp/costs
mkdir -p "$cm/ok" "$cm/stale" "$cm/unmeasured" "$cm/crlf" "$cm/nomatch"
printf '1000\tp1\tExampleA\n1000\tp1\tFuzzParse\n1000\tp1\tTestA\n1000\tp1\tTestB\n1000\tp2\tTestA\n1000\tp2\tTestC_sub\n' >"$cm/ok/go-test-costs.tsv"
costed() { env SHARD_TIMINGS_DIR="$1" APP_DIR="$fx/app" BACKEND_DIR="$fx/backend" bash "$ci/shard.sh" "${@:2}"; }
expect_out costs-0of2 '^(FuzzParse|TestA)$' costed "$cm/ok" go-run 0/2
expect_out costs-1of2 '^(ExampleA|TestB|TestC_sub)$' costed "$cm/ok" go-run 1/2
# A deleted test, and a row for a package that does not exist, are ignored: same shards.
{ cat "$cm/ok/go-test-costs.tsv"; printf '99999\tp1\tTestGone\n50000\tp9\tTestA\n'; } >"$cm/stale/go-test-costs.tsv"
expect_out costs-stale-rows-ignored '^(FuzzParse|TestA)$' costed "$cm/stale" go-run 0/2
# A new test with no row (TestB here) weighs the mean of its package (1000): same shards.
grep -v 'TestB' "$cm/ok/go-test-costs.tsv" >"$cm/unmeasured/go-test-costs.tsv"
expect_out costs-unmeasured-package-mean '^(ExampleA|TestB|TestC_sub)$' costed "$cm/unmeasured" go-run 1/2
# CRLF line endings in the file (a Windows checkout without an eol attribute for .tsv): same shards.
sed 's/$/\r/' "$cm/ok/go-test-costs.tsv" >"$cm/crlf/go-test-costs.tsv"
expect_out costs-crlf '^(FuzzParse|TestA)$' costed "$cm/crlf" go-run 0/2
# A cost file that matches nothing in this checkout is no timing at all: the untimed round robin (as go-0of2 / go-1of2 above).
printf '5\tzz\tNope\n' >"$cm/nomatch/go-test-costs.tsv"
expect_out costs-no-match-falls-back '^(ExampleA|TestA|TestC_sub)$' costed "$cm/nomatch" go-run 0/2
# go-names prints the same names as go-run packs, and every shard count is a partition of the fixture's names.
for n in 1 2 3; do
	: >"$cm/union"
	for ((i = 0; i < n; i++)); do costed "$cm/ok" go-names "$i/$n" >>"$cm/union"; done
	if [ "$(LC_ALL=C sort "$cm/union")" = "$(lines ExampleA FuzzParse TestA TestB TestC_sub)" ]; then pass=$((pass + 1)); else echo "FAIL costs-partition-$n: the shards are not a partition"; failed=$((failed + 1)); fi
done

# --- this checkout: for several shard counts the shards are disjoint and together are exactly the whole suite ---
# go-names is the whole list (one regex for every name is over go-run's size limit); go-run must hold the same names.
items_of() { # <mode> <spec>: one item per line (go-run regexes are unpacked into names)
	if [ "$1" = go-run ]; then shard go-run "$2" | sed -E 's/^\^\(//; s/\)\$$//' | tr '|' '\n'; else shard "$1" "$2"; fi
}
for timings in none real; do
if [ "$timings" = real ]; then export SHARD_TIMINGS_DIR=$ci/timings; else export SHARD_TIMINGS_DIR=$tmp/no-timings; fi
for mode in flutter-files go-run go-names go-packages; do
	full=$mode
	[ "$mode" = go-run ] && full=go-names
	shard "$full" 0/1 >"$tmp/all" || { echo "FAIL repo-$mode: shard.sh $full 0/1 failed"; failed=$((failed + 1)); continue; }
	[ -s "$tmp/all" ] || { echo "FAIL repo-$mode: no items in this checkout"; failed=$((failed + 1)); continue; }
	for n in 2 3 4 6 7; do
		# At 2 shards half the suite's names make a -run regex over go-run's 100000-byte guard, which shard.sh reports ("raise
		# this suite's shard count"): with go-test-costs.tsv one shard holds most of the (cheap) names, and untimed the suite
		# itself has grown past twice the guard. CI never runs go-run on 2 shards; go-names (the names themselves, no regex)
		# covers every shard count here, 2 included.
		if [ "$mode" = go-run ] && [ "$n" = 2 ]; then continue; fi
		: >"$tmp/union"
		for ((i = 0; i < n; i++)); do items_of "$mode" "$i/$n" >>"$tmp/union"; done
		if [ "$(LC_ALL=C sort "$tmp/union")" = "$(LC_ALL=C sort "$tmp/all")" ]; then
			pass=$((pass + 1))
		else
			echo "FAIL repo-$mode-$n ($timings timings): the $n shards are not a partition of the suite"
			diff <(LC_ALL=C sort "$tmp/all") <(LC_ALL=C sort "$tmp/union") | head -10 | sed 's/^/    /'
			failed=$((failed + 1))
		fi
	done
done
done

# --- test-int-shard.sh: TEST_INT_VERBOSE adds -v (a one-off run for refresh-timings.sh go-costs; CI runs without it) ---
fakebin=$tmp/fakebin
mkdir -p "$fakebin"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >"$GO_ARGS_FILE"\n' >"$fakebin/go"
chmod +x "$fakebin/go"
go_args() { # <extra env assignment or ''>: the arguments test-int-shard.sh 0/6 gives `go`
	rm -f "$tmp/go-args"
	env GO_ARGS_FILE="$tmp/go-args" PATH="$fakebin:$PATH" $1 bash "$ci/test-int-shard.sh" 0/6 >/dev/null 2>"$tmp/err" && cat "$tmp/go-args"
}
if [ "$(go_args "" | sed -n '1,2p' | paste -sd' ' -)" = "test -tags=integration" ]; then pass=$((pass + 1)); else echo "FAIL test-int-no-verbose: want 'test -tags=integration' first"; failed=$((failed + 1)); fi
if [ "$(go_args "TEST_INT_VERBOSE=1" | sed -n '1,3p' | paste -sd' ' -)" = "test -v -tags=integration" ]; then pass=$((pass + 1)); else echo "FAIL test-int-verbose: want 'test -v -tags=integration' first"; sed 's/^/    /' "$tmp/err"; failed=$((failed + 1)); fi
if [ "$(go_args "TEST_INT_VERBOSE=" | sed -n '1,2p' | paste -sd' ' -)" = "test -tags=integration" ]; then pass=$((pass + 1)); else echo "FAIL test-int-verbose-empty: an empty TEST_INT_VERBOSE must not add -v"; failed=$((failed + 1)); fi

# --- changed-groups.sh: which ci.yml job groups a change needs (fail open) ---
ALL='go_checks=true go_unit=true int=true flutter=true promotion=true crypto=true crypto_web=true android=true e2ee_smoke=true speech=true'
groups_of() { printf '%s\n' "$@" | bash "$ci/changed-groups.sh" | paste -sd' ' -; }
expect_out groups-docs "go_checks=false go_unit=false int=false flutter=false promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of docs/plan.md .claude/rules/x.md README.md releases/v1-readiness.md
expect_out groups-app "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of app/lib/main.dart app/test/a_test.dart docs/x.md
expect_out groups-backend "go_checks=true go_unit=true int=true flutter=false promotion=true crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of backend/internal/posts/service.go
expect_out groups-infra "go_checks=false go_unit=true int=false flutter=false promotion=true crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of infra/terraform/envs/dev/main.tf
expect_out groups-app-and-backend "go_checks=true go_unit=true int=true flutter=true promotion=true crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of app/lib/main.dart backend/x.go infra/terraform/x.tf README.md
expect_out groups-app-and-backend-flags "go_checks=true go_unit=true int=true flutter=true promotion=true crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of app/lib/main.dart backend/x.go
for shared in proto/dzeroth/a/v1/a.proto testdata/x.json scripts/ci/shard.sh Makefile .github/workflows/ci.yml firebase/firestore.rules \
	firebase.json osv-scanner.toml testdata/mls/vectors-v1.json scripts/crypto/build-web.sh loadtest/a.js docs2/a.md '"quoted/p\303\251.md"'; do
	expect_out "groups-shared-$shared" "$ALL" groups_of "$shared" docs/a.md
done
expect_out groups-crypto-only "go_checks=false go_unit=false int=false flutter=false promotion=false crypto=true crypto_web=true android=true e2ee_smoke=false speech=false" groups_of crypto/dzmls/src/lib.rs crypto/Cargo.lock docs/x.md
expect_out groups-app-rust "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=true crypto_web=true android=true e2ee_smoke=false speech=false" groups_of app/rust/src/lib.rs
expect_out groups-app-video "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=true e2ee_smoke=false speech=false" groups_of app/lib/features/media/data/video/video_conversion_native.dart
expect_out groups-video-fixture "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=true e2ee_smoke=false speech=false" groups_of app/integration_test/post_video_test.dart
expect_out groups-app-storage "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=false e2ee_smoke=true speech=false" groups_of app/lib/core/storage/database.dart
expect_out groups-app-crypto-dart "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=true crypto_web=true android=true e2ee_smoke=true speech=false" groups_of app/lib/core/crypto/web_crypto_engine.dart
expect_out groups-app-session-dart "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=false e2ee_smoke=true speech=false" groups_of app/lib/core/session/session_end.dart
expect_out groups-app-shared-media "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=true e2ee_smoke=false speech=false" groups_of app/lib/shared/media/video_source.dart
expect_out groups-app-vault-dart "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=false e2ee_smoke=true speech=false" groups_of app/lib/core/vault/secure_vault.dart
expect_out groups-app-keys-dart "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=false e2ee_smoke=true speech=false" groups_of app/lib/features/keys/domain/device_keys_service.dart
expect_out groups-app-web-worker "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=true crypto_web=true android=false e2ee_smoke=false speech=false" groups_of app/web/mls_worker.js
expect_out groups-app-pubspec "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=true e2ee_smoke=true speech=false" groups_of app/pubspec.lock docs/x.md
expect_out groups-app-pubspec-yaml "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=true e2ee_smoke=true speech=false" groups_of app/pubspec.yaml
expect_out groups-app-android "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=true e2ee_smoke=false speech=false" groups_of app/android/app/build.gradle.kts
expect_out groups-app-rust-builder "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=true e2ee_smoke=false speech=false" groups_of app/rust_builder/android/build.gradle
expect_out groups-app-rust-builder-not-rust "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of app/rust_builderx/a app/lib/main.dart
expect_out groups-app-rust-asr "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=true e2ee_smoke=false speech=true" groups_of app/rust_asr/src/lib.rs
expect_out groups-app-asr-worker "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=true" groups_of app/web/asr_worker.js app/test/web/asr_worker_test.mjs
expect_out groups-e2ee-backend "go_checks=true go_unit=true int=true flutter=false promotion=true crypto=false crypto_web=false android=false e2ee_smoke=true speech=false" groups_of backend/internal/keys/service.go docs/x.md
expect_out groups-e2ee-backend-platform "go_checks=true go_unit=true int=true flutter=false promotion=true crypto=false crypto_web=false android=false e2ee_smoke=true speech=false" groups_of backend/pkg/platform/config/config.go
expect_out groups-e2ee-app-messages "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=true android=false e2ee_smoke=true speech=false" groups_of app/lib/features/messages/domain/e2ee/sender/commit_runner.dart
expect_out groups-e2ee-smoke-test "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=true speech=false" groups_of app/test/e2e_emulator/smoke_world.dart
expect_out groups-e2ee-accounts-data "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=true speech=false" groups_of app/lib/features/onboarding/data/identity_repository.dart app/lib/features/account/data/account_repository.dart
expect_out groups-e2ee-not-accounts-ui "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of app/lib/features/onboarding/presentation/a.dart app/lib/features/account/presentation/b.dart
expect_out groups-e2ee-not-other-test "go_checks=true go_unit=false int=false flutter=true promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of app/test/features/messages/a_test.dart app/lib/features/feed/a.dart
expect_out groups-e2ee-not-messagingx "go_checks=true go_unit=true int=true flutter=false promotion=true crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" groups_of backend/internal/messagingx/a.go backend/x.go
expect_out groups-empty-list "$ALL" groups_of
expect_out groups-all-flag "$ALL" bash -c "bash '$ci/changed-groups.sh' --all | paste -sd' ' -"
expect_out groups-crlf-input "go_checks=false go_unit=false int=false flutter=false promotion=false crypto=false crypto_web=false android=false e2ee_smoke=false speech=false" bash -c "printf 'docs/a.md\r\n' | bash '$ci/changed-groups.sh' | paste -sd' ' -"

# --- cover.sh merge ---
cov=$tmp/cov
mkdir -p "$cov"
for i in 0 1 2; do printf 'mode: atomic\npkg/f.go:1.1,2.2 1 %s\npkg/g.go:3.1,4.2 2 0\n' "$i" >"$cov/c-shard-$i-of-3.out"; done
expect merge-ok 0 bash "$ci/cover.sh" merge "$cov/m.out" "$cov/c-shard-0-of-3.out" "$cov/c-shard-1-of-3.out" "$cov/c-shard-2-of-3.out"
if [ "$(grep -c '^mode: ' "$cov/m.out")" = 1 ] && [ "$(head -1 "$cov/m.out")" = "mode: atomic" ] && [ "$(tail -n +2 "$cov/m.out")" = "$(printf 'pkg/f.go:1.1,2.2 1 3\npkg/g.go:3.1,4.2 2 0')" ]; then
	pass=$((pass + 1))
else
	echo "FAIL merge-ok-content: want one leading mode line and each of the 2 blocks once, counts added up"
	sed 's/^/    /' "$cov/m.out"
	failed=$((failed + 1))
fi
printf 'mode: set\npkg/f.go:1.1,2.2 1 1\n' | tee "$cov/t-shard-0-of-2.out" >"$cov/t-shard-1-of-2.out"
expect_out merge-set-mode "mode: set pkg/f.go:1.1,2.2 1 1" bash -c "bash '$ci/cover.sh' merge '$cov/t.out' '$cov'/t-shard-*-of-2.out >/dev/null && paste -sd' ' '$cov/t.out'"
printf 'mode: set\npkg/f.go:1.1,2.2 1\n' >"$cov/b-shard-0-of-1.out"
expect_err merge-broken-line "not a coverage block" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/b-shard-0-of-1.out"
expect_err merge-missing "shard 1 of 3 is missing" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/c-shard-0-of-3.out" "$cov/c-shard-2-of-3.out"
expect_err merge-twice "given twice" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/c-shard-0-of-3.out" "$cov/c-shard-0-of-3.out" "$cov/c-shard-2-of-3.out"
printf 'mode: atomic\n' >"$cov/c-shard-1-of-2.out"
expect_err merge-mixed "different shard counts" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/c-shard-0-of-3.out" "$cov/c-shard-1-of-2.out"
printf 'mode: set\npkg/f.go:1.1,2.2 1 1\n' >"$cov/s-shard-1-of-2.out"
printf 'mode: atomic\n' >"$cov/s-shard-0-of-2.out"
expect_err merge-mode "want 'mode: atomic'" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/s-shard-0-of-2.out" "$cov/s-shard-1-of-2.out"
printf 'pkg/f.go:1.1,2.2 1 1\n' >"$cov/n-shard-0-of-1.out"
expect_err merge-no-mode "mode line" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/n-shard-0-of-1.out"
expect_err merge-name "not named" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/m.out"
expect_err merge-unexpanded-glob "no profile at" bash "$ci/cover.sh" merge "$cov/m.out" "$cov/none-shard-*-of-*.out"
expect_err merge-none "no shard profiles" bash "$ci/cover.sh" merge "$cov/m.out"
expect_err gate-no-profile "no profile at" bash "$ci/cover.sh" gate "$cov/absent.out" 70 internal/
printf 'mode: set\nexample.com/m/internal/posts/a.go:1.1,2.2 1 1\nexample.com/m/internal/media/sub/b.go:1.1,2.2 1 1\n' >"$cov/pkg.out"
expect_err gate-pkg-slash "must end in /" bash "$ci/cover.sh" gate-pkg "$cov/pkg.out" 70 internal/media
# A subpackage's blocks are not the package's: internal/media/sub/ alone leaves internal/media/ with none.
expect_err gate-pkg-none "no blocks of internal/media/" bash "$ci/cover.sh" gate-pkg "$cov/pkg.out" 70 internal/media/
expect_err gate-pkg-no-profile "no profile at" bash "$ci/cover.sh" gate-pkg "$cov/absent.out" 70 internal/media/
expect usage-cover 1 bash "$ci/cover.sh" frobnicate
# --- lcov-summary.sh ---
printf 'SF:lib/features/media/a.dart\nDA:1,1\nDA:2,0\nend_of_record\nSF:lib/features/media/a.dart\nDA:2,3\nDA:3,0\nend_of_record\nSF:lib/other/b.dart\nDA:1,1\nend_of_record\n' >"$cov/l.info"
# Line 2 appears twice and is hit once: it counts once, as hit. lib/other/ is outside both prefixes.
# Run from $cov: lib/features/media/ holds a.dart (recorded) and c.dart (no test loads it); lib/shared/media/ is absent.
mkdir -p "$cov/lib/features/media"
touch "$cov/lib/features/media/a.dart" "$cov/lib/features/media/c.dart" "$cov/lib/features/media/c.g.dart"
expect_out lcov-merge-and-prefix "| Path | Lines hit | Lines | Coverage | Files no test loads |
|---|---:|---:|---:|---:|
| \`lib/features/media/\` | 2 | 3 | 66.7% | 1 |
| \`lib/shared/media/\` | | | no records |  |" bash -c "cd '$cov' && bash '$ci/lcov-summary.sh' l.info lib/features/media/ lib/shared/media/"
expect_err lcov-no-file "no lcov file" bash "$ci/lcov-summary.sh" "$cov/absent.info" lib/
expect_err lcov-usage "usage" bash "$ci/lcov-summary.sh" "$cov/l.info"


# --- refresh-timings.sh go-names from `go test -v` logs: per-test times, not a package's seconds split over its names ---
rt=$tmp/refresh
mkdir -p "$rt/out"
T=2026-12-09T08:00:00.0000000Z
# Package one: TestAlpha 1.50 s (a subtest, indented, is not counted), TestBeta 0.04 s, TestGamma skipped, TestDelta failed 2.00 s.
printf '%s\n' \
	"$T === RUN   TestAlpha" \
	"$T     --- PASS: TestAlpha/sub (0.20s)" \
	"$T --- PASS: TestAlpha (1.50s)" \
	"$T --- PASS: TestBeta (0.04s)" \
	"$T --- SKIP: TestGamma (0.00s)" \
	"$T --- FAIL: TestDelta (2.00s)" \
	"$(printf '%s ok  \tgithub.com/x/backend/internal/p1\t4.100s' "$T")" >"$rt/v1.log"
# Package two (another shard's log): TestAlpha again, 0.50 s: a name two packages share weighs both.
printf '%s\n' \
	"$T --- PASS: TestAlpha (0.50s)" \
	"$(printf '%s ok  \tgithub.com/x/backend/internal/p2\t1.000s' "$T")" >"$rt/v2.log"
printf '%s\n' "$(printf '%s ok  \tgithub.com/x/backend/internal/p3\t3.000s' "$T")" >"$rt/plain.log"
# REFRESH_OUT_DIR is where the file goes; SHARD_TIMINGS_DIR (what shard.sh reads, "none" for an untimed split) must not move it,
# so it points at a directory that does not exist here.
refresh_names() { SHARD_TIMINGS_DIR=$rt/never-created REFRESH_OUT_DIR=$rt/out bash "$ci/refresh-timings.sh" go-names "$@" >/dev/null && cat "$rt/out/go-names.tsv"; }
expect_out refresh-verbose-names "$(printf '2000\tTestAlpha\n40\tTestBeta\n2000\tTestDelta\n10\tTestGamma')" refresh_names "$rt/v1.log" "$rt/v2.log"
expect refresh-verbose-mixed 2 refresh_names "$rt/v1.log" "$rt/plain.log"
grep -q "mix" "$tmp/err" || { echo "FAIL refresh-verbose-mixed: stderr lacks 'mix'"; sed 's/^/    /' "$tmp/err"; failed=$((failed + 1)); }
# A plain (no -v) log of a failing run still has a top-level "--- FAIL:" line: that alone is not -v output, so the plain path
# runs (and, with no "==> go test, test-int shard" line in this fixture, rejects the log) instead of writing a one-row file.
printf '%s\n' "$T --- FAIL: TestFlaky (3.10s)" "$(printf '%s FAIL\tgithub.com/x/backend/internal/p4\t3.200s' "$T")" >"$rt/failonly.log"
expect refresh-plain-fail-not-verbose 2 refresh_names "$rt/failonly.log"
grep -q "has no '==> go test, test-int shard" "$tmp/err" || { echo "FAIL refresh-plain-fail-not-verbose: stderr lacks the plain-path message"; sed 's/^/    /' "$tmp/err"; failed=$((failed + 1)); }

# --- refresh-timings.sh go-costs: per (package, test name) times from `go test -v` logs, for pack-names.sh ---
# Block of a package = its top-level --- lines up to the "ok <pkg>" line that closes it; a failed package ("FAIL <pkg>") is dropped.
printf '%s\n' \
	"$T === RUN   TestA" \
	"$T --- PASS: TestA (1.50s)" \
	"$T     --- PASS: TestA/sub (0.20s)" \
	"$(printf '%s ok  \tgithub.com/x/backend/internal/p1\t4.100s' "$T")" \
	"$T --- PASS: TestA (0.50s)" \
	"$T --- PASS: TestB (0.04s)" \
	"$T --- SKIP: TestD (0.00s)" \
	"$(printf '%s ok  \tgithub.com/x/backend/internal/p2\t1.000s' "$T")" \
	"$T --- FAIL: TestC (2.00s)" \
	"$(printf '%s FAIL\tgithub.com/x/backend/internal/p3\t2.100s' "$T")" >"$rt/costs.log"
refresh_costs() { SHARD_TIMINGS_DIR=$rt/never-created REFRESH_OUT_DIR=$rt/out bash "$ci/refresh-timings.sh" go-costs "$@" >/dev/null && cat "$rt/out/go-test-costs.tsv"; }
expect_out refresh-costs-rows "$(printf '1500\tinternal/p1\tTestA\n500\tinternal/p2\tTestA\n40\tinternal/p2\tTestB\n10\tinternal/p2\tTestD')" refresh_costs "$rt/costs.log"
expect refresh-costs-plain-log 2 refresh_costs "$rt/plain.log"
grep -q "no go test -v output" "$tmp/err" || { echo "FAIL refresh-costs-plain-log: stderr lacks 'no go test -v output'"; sed 's/^/    /' "$tmp/err"; failed=$((failed + 1)); }

# --- pack-names.sh: shards balanced per package (packages of a shard run in parallel, their tests one after another) ---
pn=$tmp/pack
mkdir -p "$pn"
pack() { bash "$ci/pack-names.sh" "$@"; }
# Two packages of ten tests each, 10 s a test. A packer that balances only the sum can put all of P in one shard and all of Q in
# the other (both sum to 100 s); the wall time of a shard is its biggest package, so each shard must hold 5 of each.
: >"$pn/rows"
for i in 0 1 2 3 4 5 6 7 8 9; do printf 'internal/p\tTestP%s\t10000\ninternal/q\tTestQ%s\t10000\n' "$i" "$i" >>"$pn/rows"; done
for i in 0 1; do pack "$i/2" <"$pn/rows" >"$pn/s$i" 2>"$pn/err"; done
for i in 0 1; do
	if [ "$(grep -c '^TestP' "$pn/s$i")" = 5 ] && [ "$(grep -c '^TestQ' "$pn/s$i")" = 5 ]; then
		pass=$((pass + 1))
	else
		echo "FAIL pack-per-package-balance (shard $i): want 5 TestP and 5 TestQ"
		sed 's/^/    /' "$pn/s$i" "$pn/err"
		failed=$((failed + 1))
	fi
done
if [ "$(cat "$pn/s0" "$pn/s1" | LC_ALL=C sort)" = "$(cut -f2 "$pn/rows" | LC_ALL=C sort)" ]; then pass=$((pass + 1)); else echo "FAIL pack-partition: the 2 shards are not a partition"; failed=$((failed + 1)); fi
if [ "$(pack 0/2 <"$pn/rows")" = "$(cat "$pn/s0")" ] && [ -s "$pn/s0" ]; then pass=$((pass + 1)); else echo "FAIL pack-deterministic: a second run differs (or shard 0 is empty)"; failed=$((failed + 1)); fi
# CRLF rows give the same shards.
sed 's/$/\r/' "$pn/rows" >"$pn/rows-crlf"
if [ "$(pack 0/2 <"$pn/rows-crlf")" = "$(cat "$pn/s0")" ]; then pass=$((pass + 1)); else echo "FAIL pack-crlf: CRLF rows changed the shard"; failed=$((failed + 1)); fi
# A name in two packages runs in both, in one shard.
{ cat "$pn/rows"; printf 'internal/p\tTestShared\t7000\ninternal/q\tTestShared\t3000\n'; } >"$pn/rows-shared"
n=0
for i in 0 1 2; do if pack "$i/3" <"$pn/rows-shared" | grep -qx TestShared; then n=$((n + 1)); fi; done
if [ "$n" = 1 ]; then pass=$((pass + 1)); else echo "FAIL pack-shared-name: TestShared is in $n of 3 shards, want 1"; failed=$((failed + 1)); fi
# Tiny and zero totals: no division by zero, still a partition of every name.
printf 'internal/z\tTestZ0\t0\ninternal/z\tTestZ1\t0\ninternal/t\tTestT0\t10\ninternal/t\tTestT1\t10\ninternal/t\tTestT2\t10\n' >"$pn/rows-tiny"
{ pack 0/2 <"$pn/rows-tiny"; pack 1/2 <"$pn/rows-tiny"; } >"$pn/tiny-all" 2>"$pn/err"
if [ "$(LC_ALL=C sort "$pn/tiny-all")" = "$(cut -f2 "$pn/rows-tiny" | LC_ALL=C sort)" ]; then pass=$((pass + 1)); else echo "FAIL pack-tiny-totals: not a partition"; sed 's/^/    /' "$pn/err"; failed=$((failed + 1)); fi
# The first name of every package sees fill 0 on every shard (a tie): ties go to the shard with the least total load, not to shard 0,
# or the heaviest test of every package lands together and the lowest shards carry far more than the rest.
printf 'internal/a\tTestA\t1000\ninternal/b\tTestB\t1000\ninternal/c\tTestC\t1000\n' >"$pn/rows-three"
for i in 0 1 2; do
	if [ "$(pack "$i/3" <"$pn/rows-three" | wc -l | tr -d ' ')" = 1 ]; then pass=$((pass + 1)); else echo "FAIL pack-tie-three-packages (shard $i): want exactly one name per shard"; failed=$((failed + 1)); fi
done
# Six one-test packages over 3 shards: two names each (before: all in shard 0, shards 1 and 2 empty).
: >"$pn/rows-six"
for k in 1 2 3 4 5 6; do printf 'internal/p%s\tTest%s\t500\n' "$k" "$k" >>"$pn/rows-six"; done
for i in 0 1 2; do
	if [ "$(pack "$i/3" <"$pn/rows-six" 2>/dev/null | wc -l | tr -d ' ')" = 2 ]; then pass=$((pass + 1)); else echo "FAIL pack-tie-six-packages (shard $i): want 2 names"; failed=$((failed + 1)); fi
done
# Three packages of six tests (600..100 ms): every package is balanced on its own AND the shards carry about the same in total.
: >"$pn/rows-mixed"
for k in a b c; do for c in 600 500 400 300 200 100; do printf 'internal/%s\tTest%s%s\t%s\n' "$k" "$k" "$c" "$c" >>"$pn/rows-mixed"; done; done
for i in 0 1 2; do pack "$i/3" <"$pn/rows-mixed" >"$pn/m$i"; done
spread=$(for i in 0 1 2; do awk -F '\t' -v f="$pn/m$i" 'BEGIN { while ((getline l < f) > 0) w[l] = 1 } ($2 in w) { s += $3 } END { print s }' "$pn/rows-mixed"; done | sort -n | awk 'NR == 1 { lo = $1 } { hi = $1 } END { printf "%d", hi * 100 / lo }')
if [ "$spread" -le 120 ]; then pass=$((pass + 1)); else echo "FAIL pack-total-load-spread: heaviest shard is $spread% of the lightest (want <= 120)"; failed=$((failed + 1)); fi
expect pack-spec-bare 2 pack 1 </dev/null
expect pack-spec-index-too-big 2 pack 3/3 </dev/null
expect pack-spec-nan 2 pack a/b </dev/null

# fill-app-link-ids.sh: placeholders in, real identities out; malformed values and a missing dir fail.
al=$tmp/applinks
new_web() { rm -rf "$al" && mkdir -p "$al/.well-known" && cp "$ci/../../app/web/.well-known/assetlinks.json" "$ci/../../app/web/.well-known/apple-app-site-association" "$al/.well-known/"; }
fp1=$(printf 'AB:%.0s' $(seq 31))CD
fp2=$(printf '0f:%.0s' $(seq 31))a1
new_web
expect applinks-unset-warns 0 env -u APP_LINK_ANDROID_SHA256 -u APP_LINK_APPLE_TEAM_ID bash "$ci/fill-app-link-ids.sh" "$al"
if grep -q '::warning::' "$tmp/out" && grep -q REPLACE_WITH_APPLE_TEAM_ID "$al/.well-known/apple-app-site-association"; then pass=$((pass + 1)); else echo "FAIL applinks-unset-keeps-placeholders"; failed=$((failed + 1)); fi
new_web
expect applinks-required-fails 1 env -u APP_LINK_ANDROID_SHA256 -u APP_LINK_APPLE_TEAM_ID APP_LINK_IDS_REQUIRED=true bash "$ci/fill-app-link-ids.sh" "$al"
new_web
expect applinks-android-required-fails 1 env -u APP_LINK_ANDROID_SHA256 APP_LINK_APPLE_TEAM_ID=AB12CD34EF APP_LINK_IDS_REQUIRED=android bash "$ci/fill-app-link-ids.sh" "$al"
new_web
expect applinks-android-required-ok 0 env -u APP_LINK_APPLE_TEAM_ID APP_LINK_ANDROID_SHA256="$fp1" APP_LINK_IDS_REQUIRED=android bash "$ci/fill-app-link-ids.sh" "$al"
new_web
expect_err applinks-required-typo 'must be true, false or android' env APP_LINK_IDS_REQUIRED=yes bash "$ci/fill-app-link-ids.sh" "$al"
new_web
expect applinks-fill 0 env APP_LINK_ANDROID_SHA256="$fp1, $fp2" APP_LINK_APPLE_TEAM_ID=AB12CD34EF APP_LINK_IDS_REQUIRED=true bash "$ci/fill-app-link-ids.sh" "$al"
if python3 -c '
import json, sys
a = json.load(open(sys.argv[1] + "/.well-known/assetlinks.json"))
s = json.load(open(sys.argv[1] + "/.well-known/apple-app-site-association"))
fps = a[0]["target"]["sha256_cert_fingerprints"]
assert fps == [sys.argv[2], sys.argv[3].upper()], fps
assert s["applinks"]["details"][0]["appIDs"] == ["AB12CD34EF.com.dzeroth.dzeroth"], s
assert any(c["/"] == "/communities/*" for c in s["applinks"]["details"][0]["components"])
' "$al" "$fp1" "$fp2"; then pass=$((pass + 1)); else echo "FAIL applinks-fill-json"; failed=$((failed + 1)); fi
new_web
expect_err applinks-bad-fingerprint 'not a SHA-256 fingerprint' env APP_LINK_ANDROID_SHA256=AB:CD bash "$ci/fill-app-link-ids.sh" "$al"
new_web
expect_err applinks-bad-team 'not a 10-character Apple Team ID' env APP_LINK_APPLE_TEAM_ID='AB12"; x' bash "$ci/fill-app-link-ids.sh" "$al"
expect_err applinks-no-dir 'missing' bash "$ci/fill-app-link-ids.sh" "$tmp/nowhere"

# --- crypto/build-web.sh: the tool versions it accepts (stub tools, a throwaway tree) ---
bw=$tmp/build-web
mkdir -p "$bw/scripts/crypto" "$bw/crypto" "$bw/bin" "$bw/opt"
cp "$ci/../crypto/build-web.sh" "$bw/scripts/crypto/"
cat >"$bw/bin/wasm-bindgen" <<'STUB'
#!/usr/bin/env bash
[ "$1" = --version ] && { echo "wasm-bindgen 0.2.130"; exit 0; }
while [ $# -gt 0 ]; do [ "$1" = --out-dir ] && out=$2; shift; done
echo js >"$out/dzmls_web.js"; echo wasm >"$out/dzmls_web_bg.wasm"
STUB
printf '#!/usr/bin/env bash\ntouch "%s/built"\n' "$bw" >"$bw/bin/cargo"
cat >"$bw/opt/wasm-opt" <<'STUB'
#!/usr/bin/env bash
[ "$1" = --version ] && { echo "$WASM_OPT_SAYS"; exit 0; }
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
echo optimized >"$out"
STUB
chmod +x "$bw"/bin/* "$bw"/opt/*
for t in bash env dirname awk mkdir wc tr gzip cat mv touch; do ln -s "$(command -v "$t")" "$bw/bin/$t"; done
# build_web <what wasm-opt --version says, or '' for no wasm-opt> [NAME=value...]
build_web() {
	local says=$1 path=$bw/bin
	shift
	rm -f "$bw/built"
	[ -n "$says" ] && path=$bw/opt:$path
	env -u WASM_OPT_REQUIRED PATH="$path" WASM_OPT_SAYS="$says" "$@" bash "$bw/scripts/crypto/build-web.sh"
}
expect build-web-wasm-opt-pinned 0 build_web 'wasm-opt version 120 (version_120)'
if [ "$(cat "$bw/app/web/mls/dzmls_web_bg.wasm")" = optimized ]; then pass=$((pass + 1)); else echo "FAIL build-web-optimizes"; failed=$((failed + 1)); fi
for v in 'wasm-opt version 108' 'wasm-opt version 121 (version_121)' 'wasm-opt version 1200' 'something else'; do
	expect_err "build-web-refuses: $v" 'pins 120' build_web "$v"
	if [ ! -e "$bw/built" ]; then pass=$((pass + 1)); else echo "FAIL build-web-refuses-before-building: $v"; failed=$((failed + 1)); fi
done
expect build-web-no-wasm-opt-warns 0 build_web ''
if grep -q 'warning: wasm-opt not found' "$tmp/err"; then pass=$((pass + 1)); else echo "FAIL build-web-no-wasm-opt-warns: no warning"; failed=$((failed + 1)); fi
expect_err build-web-no-wasm-opt-in-ci 'wasm-opt not found in CI' build_web '' WASM_OPT_REQUIRED=1
# The pins are written twice, in the script and in the action that installs the tools: they must agree.
action=$ci/../../.github/actions/setup-rust/action.yml
for tool in WASM_BINDGEN_VERSION WASM_OPT_VERSION; do
	a=$(sed -n "s/^ *$tool: \"\(.*\)\"\$/\1/p" "$action") b=$(sed -n "s/^$tool=\"\(.*\)\"\$/\1/p" "$ci/../crypto/build-web.sh")
	if [ -n "$a" ] && [ "$a" = "$b" ]; then pass=$((pass + 1)); else echo "FAIL $tool: setup-rust has '$a', build-web.sh '$b'"; failed=$((failed + 1)); fi
done

# --- check-android-bundle.sh: a made-up bundle of libraries built here, so that every rule is seen to fail ---
if command -v gcc >/dev/null && command -v zip >/dev/null && command -v readelf >/dev/null; then
	ab=$tmp/aab
	mkdir -p "$ab/dart" "$ab/noasr"
	echo 'int answer(void) { return 42; }' >"$ab/a.c"
	gcc -g -shared -fPIC -Wl,-z,max-page-size=16384 -o "$ab/full.so" "$ab/a.c"
	gcc -g -shared -fPIC -Wl,-z,max-page-size=4096 -o "$ab/small-pages.so" "$ab/a.c"
	strip -o "$ab/stripped.so" "$ab/full.so"
	strip -o "$ab/small-pages-stripped.so" "$ab/small-pages.so"
	echo x >"$ab/mapping.txt"
	for abi in arm arm64 x64; do echo x >"$ab/dart/app.android-$abi.symbols"; done
	for abi in arm64-v8a armeabi-v7a x86_64; do
		mkdir -p "$ab/dz/$abi" "$ab/asr/$abi"
		cp "$ab/full.so" "$ab/dz/$abi/libdzmls_flutter.so"
		cp "$ab/full.so" "$ab/asr/$abi/libdz_asr.so"
	done
	# bundle <name> <library of the encryption core> [<library of speech>]: a bundle with these for every ABI
	bundle() {
		local root=$ab/$1 abi
		for abi in arm64-v8a armeabi-v7a x86_64; do
			mkdir -p "$root/base/lib/$abi"
			cp "$ab/$2" "$root/base/lib/$abi/libdzmls_flutter.so"
			if [ $# -gt 2 ]; then cp "$ab/$3" "$root/base/lib/$abi/libdz_asr.so"; fi
		done
		(cd "$root" && zip -qr "../$1.aab" base)
	}
	# check_bundle <name> <folder of the unstripped speech libraries>
	check_bundle() { bash "$ci/check-android-bundle.sh" "$ab/$1.aab" "$ab/dart" "$ab/dz" "$ab/mapping.txt" "$ab/$2"; }
	# refused <case> <what it says> <name> <folder>: errors go to stdout, where GitHub reads them
	refused() {
		expect "$1" 1 check_bundle "$3" "$4"
		if grep -q -- "$2" "$tmp/out"; then pass=$((pass + 1)); else
			echo "FAIL $1: does not say '$2'"
			sed 's/^/    /' "$tmp/out"
			failed=$((failed + 1))
		fi
	}
	bundle plain stripped.so
	bundle speech stripped.so stripped.so
	bundle speech-debug stripped.so full.so
	bundle speech-pages stripped.so small-pages-stripped.so
	expect bundle-without-speech 0 check_bundle plain noasr
	expect bundle-with-speech 0 check_bundle speech asr
	refused bundle-speech-lost 'libdz_asr.so is not in the bundle' plain asr
	refused bundle-speech-unasked 'no unstripped .*libdz_asr.so' speech noasr
	refused bundle-speech-not-stripped 'libdz_asr.so still has its debug sections' speech-debug asr
	refused bundle-speech-small-pages 'libdz_asr.so has LOAD segments aligned to' speech-pages asr
else
	echo "skipped: check-android-bundle.sh needs gcc, zip and readelf"
fi

# --- cost-vision.sh (make cost), with a fake gcloud and curl ---
mkdir "$tmp/cost-bin"
cat >"$tmp/cost-bin/gcloud" <<'EOF'
#!/usr/bin/env bash
case "$1" in auth) echo fake-access-token ;; logging) printf '2\n2\n' ;; esac
EOF
cat >"$tmp/cost-bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$FAKE_DIR/cost-args"
case " $* " in *" -H @- "*) cat >"$FAKE_DIR/cost-stdin" ;; esac
printf '{"fields": {"units": {"integerValue": "450"}}}\n200'
EOF
chmod +x "$tmp/cost-bin/gcloud" "$tmp/cost-bin/curl"
expect cost-vision 0 env PATH="$tmp/cost-bin:$PATH" FAKE_DIR="$tmp" bash "$ci/../cost-vision.sh" demo-project
# The token must not be on the command line, where every process of the computer can read it. What the counter does is part of the
# output: past the ceiling the API refuses new images for everyone (backend/internal/media/vision_budget.go).
default_cap=$(sed -n 's/.*"MEDIA_VISION_UNITS_PER_MONTH", *\([0-9]*\).*/\1/p' "$ci/../../backend/pkg/platform/config/composer.go")
if grep -q fake-access-token "$tmp/cost-args" || ! grep -qx 'Authorization: Bearer fake-access-token' "$tmp/cost-stdin" 2>/dev/null; then
	echo "FAIL cost-vision-token: the access token is on curl's command line"
	failed=$((failed + 1))
elif ! grep -q "^Vision units this month .*: 450;.*MEDIA_VISION_UNITS_PER_MONTH ($default_cap unless it is set).*refused" "$tmp/out" || [ -z "$default_cap" ]; then
	echo "FAIL cost-vision-ceiling: the output does not name the monthly ceiling ($default_cap)"
	sed 's/^/    /' "$tmp/out"
	failed=$((failed + 1))
else
	pass=$((pass + 1))
fi

echo "scripts/ci fixture tests: $pass passed, $failed failed"
[ "$failed" = 0 ]
