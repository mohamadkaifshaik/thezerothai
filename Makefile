# Root Makefile (works with GNU Make 3.81+ on Windows Git Bash and on Linux CI/ubuntu).
# Every recipe line runs in `bash` so the same syntax works on both platforms.
SHELL := bash
# .SHELLFLAGS needs GNU Make 3.82+; on 3.81 it's silently ignored (recipes still run, just without
# -eu -o pipefail strictness) so this stays compatible with both the 3.81 and 3.82+ requirement.
.SHELLFLAGS := -eu -o pipefail -c

BACKEND_DIR := backend
PROTO_DIR   := proto
APP_DIR     := app
# scripts/dev.sh (N8) reads these via the environment, not Make substitution, since it's invoked as its
# own process by `emulators:exec` rather than interpolated into a Make recipe line.
export BACKEND_DIR
export APP_DIR

# buf may not be on PATH; fall back to where `go install` puts it.
BUF := $(shell command -v buf 2>/dev/null || echo "$$HOME/go/bin/buf")

# N9: -race requires cgo (a real C compiler on PATH). CI's Linux images have one, so CGO_ENABLED=1 there by
# default and -race stays on; plenty of local dev machines (this Windows box included) have CGO_ENABLED=0,
# where passing -race would simply fail to build instead of testing anything. Computed once, used by the
# `test` and `test-int` targets below so `make ci`/`make test`/`make test-int` all work out of the box on
# either platform without a flag callers have to remember.
RACE_FLAG := $(shell go env CGO_ENABLED 2>/dev/null | grep -qx 1 && echo -race || true)

# firebase-tools is not installed globally in this environment (and CI installs it fresh each run);
# use npx so `make emulators`/`make test-int`/`make dev` work the same locally and in CI without
# requiring `npm install -g firebase-tools`. -y avoids the interactive "ok to install" prompt. The version matches the
# one the workflows install: keep them together.
FIREBASE := $(shell command -v firebase 2>/dev/null || echo "npx -y firebase-tools@15.32.0")

# Fixed demo-* project for every emulator run ("demo-* projects are offline").
# Without an explicit --project, firebase-tools falls back to .firebaserc's "default" alias
# (dzeroth-dev) — a real-looking, non-demo project name; every emulator (Auth in particular, which is
# locked to one project by firebase.json's singleProjectMode) would then be pinned to that name instead
# of an obviously-fake one. Matches config.Config's own local-mode default project ID (config.go), so
# tests/e2e need no extra env var to agree with the running emulators on a project ID.
EMULATOR_PROJECT := demo-dzeroth-local

# Every recipe below that starts the Firebase Emulator Suite runs behind scripts/with-private-tmp.sh: a private,
# per-run TEMP/TMP/TMPDIR for the emulator process (and what it starts), removed afterwards. The Storage emulator
# keeps its blobs in os.tmpdir()/firebase/storage/blobs, shared by every suite on the machine whatever the ports and
# project ids, so two concurrent suites wiped each other's blobs and the first one crashed mid-upload (ENOENT, then
# the Auth emulator refused connections; test-report-w3 D-2). Run any raw `firebase emulators:*` the same way, and see
# `bash scripts/...` is a single cmd.exe-safe command line (see dev below).
EMULATOR_TMP := bash scripts/with-private-tmp.sh

.PHONY: proto ci emulators test-int test-int-shard test-int-cover dev cost loadtest fmt vet test test-shard test-cover buf-check proto-check lint flutter-analyze flutter-test e2ee-smoke help

help:
	@echo "Targets: proto ci emulators test-int dev cost loadtest fmt vet test"
	@echo "  ci = fmt vet test buf-check lint flutter-analyze flutter-test (CI runs them as parallel jobs)"
	@echo "  make flutter-test SHARD=0/3 | make test-int-shard SHARD=0/3 + make test-int-cover   # CI shards (scripts/ci/shard.sh)"
	@echo "  make loadtest SCENARIO=identity_getme   # runs loadtest/scenarios/<scenario>.js with k6 (see loadtest/README.md)"
	@echo "  make cost PROJECT_ID=dzeroth-dev        # also queries live Cloud Logging usage"
	@echo "  make e2ee-smoke                         # encrypted-messaging smoke test: emulators + real API + Dart scenario (~5 min)"
	@echo "  make crypto-test                        # MLS core (crypto/): fmt, clippy, host tests"
	@echo "  make crypto-web                         # build the MLS wasm binding into app/web/mls/ (not committed)"
	@echo "  make speech-web                         # build the speech engine for the browser into app/web/asr/ (not committed)"
	@echo "  make drift-worker                       # rebuild app/web/drift_worker.js from the locked drift source"

## proto: buf lint + buf breaking (tolerant of a missing 'main' baseline, e.g. first commit) + generate.
proto:
	@echo "==> buf lint"
	"$(BUF)" lint $(PROTO_DIR)
	@echo "==> buf breaking (against local 'main', tolerant of a missing baseline)"
	@if git rev-parse --verify --quiet main >/dev/null 2>&1; then \
		"$(BUF)" breaking $(PROTO_DIR) --against '.git#branch=main,subdir=proto'; \
	else \
		echo "no local 'main' branch found (first commit / shallow clone) - skipping buf breaking"; \
	fi
	@echo "==> buf generate"
	cd $(PROTO_DIR) && "$(BUF)" generate

## fmt: gofmt check only (never rewrites files in CI). Generated code under backend/gen is never linted.
fmt:
	@echo "==> gofmt check"
	@bad=0; \
	for f in $$(find $(BACKEND_DIR) -name '*.go' -not -path '*/gen/*'); do \
		out=$$(gofmt -l "$$f"); \
		if [ -n "$$out" ]; then echo "not gofmt'd: $$out"; bad=1; fi; \
	done; \
	if [ $$bad -ne 0 ]; then exit 1; fi

## vet: go vet across the backend module.
vet:
	cd $(BACKEND_DIR) && go vet ./...

## test: unit tests only (no emulator needed) with the race detector. Coverage
## is gated here at 70% but only over pkg/platform (-coverpkg): internal/<module>'s repo_firestore.go paths
## need the Firestore emulator to exercise at all, so a unit-only run can never reach 70% honestly on
## internal/ — that combined (unit + integration) number is gated in test-int instead.
## pkg/platform has no such gap (fakes/emulator-free by design),
## so it can hold the line in every plain `go test` run, local or CI.
COVERAGE_THRESHOLD := 70
## MEDIA_COVERAGE_THRESHOLD: backend/internal/media alone (combined unit + integration), gated by test-int and
## test-int-cover on top of internal/'s total. The media pipeline is the app's main untrusted-input path; the gate started
## at its unit-only coverage on 2026-12-13 (78%, media audit 4C.2). Ratchet it up, never down.
MEDIA_COVERAGE_THRESHOLD := 77
test:
	cd $(BACKEND_DIR) && go test $(RACE_FLAG) -shuffle=on -coverprofile=cover.out -coverpkg=./pkg/platform/... ./...
	@echo "==> pkg/platform coverage gate ($(COVERAGE_THRESHOLD)%)"
	@bash scripts/ci/cover.sh gate $(BACKEND_DIR)/cover.out $(COVERAGE_THRESHOLD) pkg/platform

## test-shard: one CI shard of test, SHARD=<index>/<total> (0-based): the packages scripts/ci/shard.sh go-packages puts in
## that shard, writing backend/cover-platform-shard-<index>-of-<total>.out. No gate here: test-cover gates the merged
## profiles of all shards. `make test` itself is unchanged (one run, its own gate).
test-shard:
	@[ -n "$(SHARD)" ] || { echo "usage: make test-shard SHARD=<index>/<total>"; exit 2; }
	bash scripts/ci/test-shard.sh $(SHARD) $(RACE_FLAG)

## test-cover: merges every test-shard profile of one run (all <total> of them, or it fails) into backend/cover.out and
## applies test's pkg/platform coverage gate to it.
test-cover:
	bash scripts/ci/cover.sh merge $(BACKEND_DIR)/cover.out $(BACKEND_DIR)/cover-platform-shard-*-of-*.out
	@echo "==> pkg/platform coverage gate (all shards, $(COVERAGE_THRESHOLD)%)"
	@bash scripts/ci/cover.sh gate $(BACKEND_DIR)/cover.out $(COVERAGE_THRESHOLD) pkg/platform

## ci: everything make ci must pass before any agent declares work done. Prerequisites run left to right.
## .github/workflows/ci.yml runs the same targets as parallel jobs (flutter-test in shards) and reports them together
## under the required check "make ci (...)".
ci: fmt vet test buf-check lint flutter-analyze flutter-test

## buf-check: buf lint, then buf breaking against origin/main and against the newest release tag: main says what this change
## breaks, the tag what it breaks for the apps people have installed (they are hundreds of commits behind). Needs full history and
## tags. A missing baseline is skipped on a laptop and fails in CI, where it would mean that nothing was checked.
buf-check:
	@echo "==> buf lint"
	"$(BUF)" lint $(PROTO_DIR)
	@echo "==> buf breaking (against origin/main)"
	@if git rev-parse --verify --quiet origin/main >/dev/null 2>&1 && git cat-file -e origin/main:$(PROTO_DIR) 2>/dev/null; then \
		"$(BUF)" breaking $(PROTO_DIR) --against '.git#branch=origin/main,subdir=proto'; \
	elif [ -n "$${CI:-}" ]; then echo "::error::no $(PROTO_DIR)/ at origin/main: the API contract was not checked"; exit 1; \
	else echo "no $(PROTO_DIR)/ found at origin/main - skipping buf breaking"; fi
	@tag=$$(git tag -l 'v[0-9]*' --sort=-v:refname | head -n 1); \
	if [ -n "$$tag" ]; then \
		echo "==> buf breaking (against the newest release, $$tag)"; \
		"$(BUF)" breaking $(PROTO_DIR) --against ".git#tag=$$tag,subdir=proto"; \
	elif [ -n "$${CI:-}" ]; then echo "::error::no release tag in the checkout: the contract with installed apps was not checked"; exit 1; \
	else echo "no release tag - skipping"; fi

## proto-check: the committed generated code is what `buf generate` makes of proto/ today. app/lib/gen/google is left out: those
## files come from buf itself and change with its version. Uses the remote plugins (network).
proto-check:
	cd $(PROTO_DIR) && "$(BUF)" generate
	@changed=$$(git status --porcelain -- backend/gen app/lib/gen ':!app/lib/gen/google'); \
	if [ -n "$$changed" ]; then echo "$$changed"; echo "FAIL: generated code differs from proto/: run make proto and commit the result"; exit 1; fi
	@git checkout -q -- app/lib/gen/google

## lint: golangci-lint when it is installed (CI runs it through golangci-lint-action instead).
lint:
	@echo "==> golangci-lint"
	@if command -v golangci-lint >/dev/null 2>&1; then \
		cd $(BACKEND_DIR) && golangci-lint run ./...; \
	else \
		echo "golangci-lint not installed locally; skipping (CI installs and runs it)"; \
	fi

## flutter-analyze: flutter analyze, then the check that the CSP script-src carries the FlutterFire loader hashes.
flutter-analyze:
	@echo "==> flutter analyze"
	cd $(APP_DIR) && flutter analyze
	@echo "==> CSP script-src carries the FlutterFire loader hashes"
	bash scripts/csp/check-firebase-loader-hashes.sh firebase.json $(APP_DIR)

## flutter-test: flutter test. SHARD=<index>/<total> (0-based) runs only that shard's test files (scripts/ci/shard.sh),
## as CI does with one job per shard. An empty or invalid shard fails; it never falls back to the whole suite.
## JOBS=<n> runs n test files at once (default: Flutter's own, half the cores). CI passes every core.
flutter-test:
	@echo "==> flutter test$(if $(SHARD), (shard $(SHARD)))"
	@if [ -z "$(SHARD)" ]; then \
		cd $(APP_DIR) && flutter test $(if $(JOBS),-j $(JOBS)); \
	else \
		files=$$(bash scripts/ci/shard.sh flutter-files "$(SHARD)") || exit 1; \
		echo "$$(echo "$$files" | wc -l | tr -d ' ') test files"; \
		cd $(APP_DIR) && flutter test $(if $(JOBS),-j $(JOBS)) $$files; \
	fi

## emulators: Firebase Emulator Suite only (Firestore, Auth, Pub/Sub, Storage). $0, local dev/test.
emulators:
	$(EMULATOR_TMP) $(FIREBASE) emulators:start --project $(EMULATOR_PROJECT) --only firestore,auth,pubsub,storage

## test-int: emulator integration tests, backend/**/*_integration_test.go (//go:build integration), plus
## the combined (unit + integration) 70% coverage gate on internal/<module> that
## `make test`/`make ci` can't honestly enforce alone (repo_firestore.go paths need the emulator to be
## exercised at all — see the `test` target's comment). The coverage/threshold step runs as a normal Make
## recipe line *after* emulators:exec finishes, not inside its quoted script: that script runs through the
## OS default shell (cmd.exe on Windows, per the FIREBASE_PROJECT_ID note below), where the awk/tr pipeline
## below wouldn't parse; every line in this Makefile itself, by contrast, always runs under bash
## (SHELL := bash, top of file) regardless of platform, and cover-internal.out survives on disk once the
## emulators have shut down.
## FIREBASE_PROJECT_ID is exported here (make's own recipe shell, always bash per SHELL:=bash above), not
## inside the quoted script string passed to `emulators:exec` — firebase-tools runs that string via the
## OS default shell (cmd.exe on Windows), which doesn't understand `VAR=val cmd` inline-env syntax. Env
## vars set before a child process always propagate to it regardless of which shell the child itself uses.
export FIREBASE_PROJECT_ID := $(EMULATOR_PROJECT)
test-int:
	$(EMULATOR_TMP) $(FIREBASE) emulators:exec --project $(EMULATOR_PROJECT) --only firestore,auth,pubsub,storage \
		'cd $(BACKEND_DIR) && go test -tags=integration $(RACE_FLAG) -coverprofile=cover-internal.out -coverpkg=./internal/... ./...'
	@echo "==> internal/ coverage gate (combined unit + integration, $(COVERAGE_THRESHOLD)%)"
	@bash scripts/ci/cover.sh gate $(BACKEND_DIR)/cover-internal.out $(COVERAGE_THRESHOLD) internal/
	@echo "==> internal/media/ coverage gate ($(MEDIA_COVERAGE_THRESHOLD)%)"
	@bash scripts/ci/cover.sh gate-pkg $(BACKEND_DIR)/cover-internal.out $(MEDIA_COVERAGE_THRESHOLD) internal/media/

## test-int-shard: one CI shard of test-int, SHARD=<index>/<total> (0-based): the tests scripts/ci/shard.sh puts in that
## shard, against this shard's own emulators, writing backend/cover-internal-shard-<index>-of-<total>.out. No gate here:
## test-int-cover gates the merged profiles of all shards. The script runs as `bash ...`, cmd.exe-safe like dev below.
test-int-shard:
	@[ -n "$(SHARD)" ] || { echo "usage: make test-int-shard SHARD=<index>/<total>"; exit 2; }
	$(EMULATOR_TMP) $(FIREBASE) emulators:exec --project $(EMULATOR_PROJECT) --only firestore,auth,pubsub,storage \
		'bash scripts/ci/test-int-shard.sh $(SHARD) $(RACE_FLAG)'

## test-int-cover: merges every test-int-shard profile of one run (all <total> of them, or it fails) into
## backend/cover-internal.out and applies test-int's internal/ coverage gate to it.
test-int-cover:
	bash scripts/ci/cover.sh merge $(BACKEND_DIR)/cover-internal.out $(BACKEND_DIR)/cover-internal-shard-*-of-*.out
	@echo "==> internal/ coverage gate (combined unit + integration, all shards, $(COVERAGE_THRESHOLD)%)"
	@bash scripts/ci/cover.sh gate $(BACKEND_DIR)/cover-internal.out $(COVERAGE_THRESHOLD) internal/
	@echo "==> internal/media/ coverage gate (all shards, $(MEDIA_COVERAGE_THRESHOLD)%)"
	@bash scripts/ci/cover.sh gate-pkg $(BACKEND_DIR)/cover-internal.out $(MEDIA_COVERAGE_THRESHOLD) internal/media/

## e2ee-smoke: the encrypted-messaging pipeline (two users, three devices) against the real API on the emulators.
e2ee-smoke:
	$(EMULATOR_TMP) $(FIREBASE) emulators:exec --project $(EMULATOR_PROJECT) --only firestore,auth,pubsub,storage \
		'bash scripts/e2ee-smoke.sh'

## dev: emulators + API + Flutter web, all torn down together (Ctrl+C in the flutter run session).
## Same reasoning as test-int for FIREBASE_PROJECT_ID; FIRESTORE_EMULATOR_HOST etc. are read by the
## Firebase/Firestore client libraries themselves without needing to be set at all when they're already in
## this process's environment (emulators:exec sets them on itself before spawning the script), and setting
## them again inline here for `go run` would hit the same Windows cmd.exe problem, so they're dropped.
## PORT is exported at 8081 here (matching config.Config's own local-dev default, config.go) so it never
## collides with the Firestore emulator's fixed port 8080 (firebase.json). loadtest/scenarios/identity_getme.js and
## its README default to this same port; scripts/dev.sh reads it from the environment (see below).
## N8: the actual backend+flutter startup logic lives in scripts/dev.sh, not inlined here. It used to be a
## single-quoted bash script string (`trap ... ; (cmd) & ; cmd`) passed straight to `emulators:exec`, but
## firebase-tools runs that string through the *OS default shell* — cmd.exe on Windows — which doesn't
## understand `trap`, background `&` jobs or subshells, so `make dev` silently failed to start the API on
## Windows. `bash scripts/dev.sh` is itself just a single, cmd.exe-safe command line (Git Bash's bash.exe is
## on PATH on Windows), and the script it runs is always interpreted by a real bash on every platform.
export PORT ?= 8081
dev:
	$(EMULATOR_TMP) $(FIREBASE) emulators:exec --project $(EMULATOR_PROJECT) --only firestore,auth,pubsub,storage \
		'bash scripts/dev.sh'

## cost: if PROJECT_ID is set, print the project-wide Firestore reads, writes and deletes of the last 24h
## (Cloud Monitoring) and the most recent API request lines (rpc, code, latency) from Cloud Logging.
cost:
	@echo "=== Last 24h usage ==="
	@if [ -z "$${PROJECT_ID:-}" ]; then \
		echo "Set PROJECT_ID=<gcp-project> (and run 'gcloud auth login' first) to query live usage, e.g.:"; \
		echo "  make cost PROJECT_ID=dzeroth-dev"; \
	else \
		bash scripts/cost-firestore.sh "$$PROJECT_ID"; \
		echo ""; \
		echo "Most recent API requests:"; \
		gcloud logging read 'resource.type="cloud_run_revision" AND resource.labels.service_name="api" AND jsonPayload.message="request"' \
			--project="$$PROJECT_ID" --freshness=1d --limit=50 \
			--format='table(timestamp, jsonPayload.rpc, jsonPayload.code, jsonPayload.latency_ms)' \
		|| echo "gcloud query failed - check 'gcloud auth login' and PROJECT_ID=$$PROJECT_ID"; \
	fi
	@echo ""
	@echo "=== Cloud Vision units (ADR-0022) ==="
	@bash scripts/cost-vision.sh "$${PROJECT_ID:-}"

## bench: the Go benchmarks (audit Milestone 2), -count=$(COUNT) for benchstat. BENCH=<regexp> narrows them, BENCH_OUT=<file>
## keeps the output. Compare two runs with: go run golang.org/x/perf/cmd/benchstat@latest old.txt new.txt (see
## docs/audits/perf-baseline.md). Run main twice first: a difference smaller than that A/A spread is noise.
BENCH ?= .
COUNT ?= 10
BENCH_PKGS ?= ./internal/timeline/ ./internal/apiserver/ ./internal/webpreview/ ./pkg/platform/cache/ ./pkg/platform/publicid/
bench:
	cd backend && go test -run '^$$' -bench '$(BENCH)' -benchmem -count=$(COUNT) $(BENCH_PKGS) $(if $(BENCH_OUT),| tee $(BENCH_OUT))

## loadtest: k6 against the emulators by default. make loadtest SCENARIO=identity_getme (loadtest/README.md)
loadtest:
	@if [ -z "$${SCENARIO:-}" ]; then echo "usage: make loadtest SCENARIO=<name>  (runs loadtest/scenarios/<name>.js)"; exit 1; fi
	@if [ ! -f "loadtest/scenarios/$(SCENARIO).js" ]; then echo "loadtest/scenarios/$(SCENARIO).js not found"; exit 1; fi
	k6 run "loadtest/scenarios/$(SCENARIO).js"

.PHONY: bench crypto-test crypto-web

## crypto-test: the MLS core (crypto/dzmls): rustfmt check, clippy on the whole workspace (all targets), host tests, cargo deny when installed; then clippy on app/rust (Keys audit). Not part of ci yet.
crypto-test:
	python3 scripts/crypto/check-advisory-policy.py
	cd crypto && cargo fmt --check && cargo clippy --workspace --all-targets --locked -- -D warnings && cargo test -p dzmls --locked
	@echo "==> app/rust (the Android binding): clippy (its generated frb_generated.rs is not rustfmt-clean, so no fmt check)"
	cd app/rust && cargo clippy --all-targets --locked -- -D warnings
	@echo "==> cargo deny"
	@if command -v cargo-deny >/dev/null 2>&1; then \
		(cd crypto && cargo deny check) && (cd app/rust && cargo deny --locked --config ../../crypto/deny.toml check); \
	else \
		echo "cargo-deny not installed locally; skipping (CI runs it)"; \
	fi

## crypto-web: build the MLS wasm binding (crypto/dzmls_web) into app/web/mls/ and print its size. Needs the
## wasm32-unknown-unknown target and wasm-bindgen CLI 0.2.130. The output is gitignored.
crypto-web:
	bash scripts/crypto/build-web.sh

.PHONY: speech-web

## speech-web: build the speech engine (app/rust_asr) into app/web/asr/ and print its size. Builds nothing, and says so,
## while the engine's source is not vendored. The output is gitignored.
speech-web:
	bash scripts/asr/build-web.sh

.PHONY: drift-worker

## drift-worker: rebuild app/web/drift_worker.js (dart2js -O4) from app/tool/drift_worker.dart against the drift and
## sqlite3 in app/pubspec.lock, check app/web/sqlite3.wasm against the hash the locked sqlite3 pins, and write
## app/web/drift_worker.version (checked by app/test/guards/drift_worker_guard_test.dart). Nothing is downloaded.
drift-worker:
	cd $(APP_DIR) && dart run tool/build_drift_worker.dart
