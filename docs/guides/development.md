# Development guide

How to make a change here: the steps for common additions, the tests, and the rules. Read
[architecture.md](architecture.md) first; its "Conventions that must not break" apply to everything below.

## Before you start

1. Find the module or feature in [backend/internal/README.md](../../backend/internal/README.md) or
   [app/lib/features/README.md](../../app/lib/features/README.md), and read its README.
2. For an RPC, read the header comment of its `.proto` file. It is the spec.
3. Look for a design note in [docs/design/](../design/): some features have rules the code alone does not explain.

## Add an RPC, end to end

1. Edit `proto/dzeroth/<pkg>/v1/<pkg>.proto`: reads get `NO_SIDE_EFFECTS`, mutations an `idempotency_key`, lists
   `page_size` and `page_token`, every user id a `user_ref`, removed fields reserve both number and name.
2. `make proto` (lint, breaking check against `origin/main`, regenerate Go and Dart). Commit the generated diff.
3. Add the method to the module's `api.go`, the `Repo` interface, `repo_firestore*.go` (with a limit on every query and
   an index if needed) and the in-memory fake used by unit tests.
4. Implement it in `service*.go` (flag, validation, idempotency, logic) and expose it in `server.go`. A `Server` embeds the
   generated `Unimplemented...Handler`, so a method you forget to add compiles and answers "unimplemented".
5. Add a rate limit in `ratelimit_config.go` unless the default bucket fits; add a flag only if the feature must ship dark.
6. If you added a collection, register its eraser or export step. Write unit tests (fakes) and an integration test
   (`*_integration_test.go`, build tag `integration`, emulator).
7. Client side: see "Add a screen or feature" in `app/README.md`.

## Add a feature flag

1. Add the field and its `flags.LoadSpec("NAME", "name", flags.Off)` line in `backend/pkg/platform/config/config.go`.
2. Register it in `featureRegistry` in `backend/internal/apiserver/flags_wiring.go`. If it only makes sense with another flag,
   add a `Require(...)` line there, so it counts as off while its parent is off.
3. Add its ceiling per environment to `scripts/promotion/flag-ceiling.json` (the owner reviews this file).
4. Add the Terraform variable in `infra/terraform/envs/dev` and `envs/prod`, default `off`.
5. Check it in the module's service or server, before any Firestore read, and answer with `flags.DisabledError()`.
6. In the app, add the wire name once, in `app/lib/features/<f>/domain/<f>_feature_flag.dart`.

## Add a Firestore collection

1. Give it one owner module. Only that module's `repo_firestore*.go` reads or writes it.
2. Add its row to `backend/internal/apiserver/lifecycle_collections_guard_test.go`: how account deletion erases it and
   how the data export includes it. The test fails until you do.
3. Add the eraser and export step in the module (`purge*.go`, `export*.go`) and wire it in
   `backend/internal/apiserver/lifecycle/`.
4. If a query needs a composite index, add it to `firebase/firestore.indexes.json` (the owner reviews this file). The
   emulator does not enforce indexes, so a missing one shows only on a real project.

## Add background work

1. Put the work in the module, as a function that can stop and be run again without harm.
2. Register the route in `backend/internal/apiserver/internal_routes_wiring.go`. Most periodic work rides an existing cron tick
   as one more step instead of getting its own.
3. For work that must survive a crash after a write, stage a `backend/pkg/platform/outbox` item in the same transaction.
4. A new Cloud Scheduler job is a change to `infra/terraform/modules/scheduler`, applied by the owner.

## Add a screen or an app feature

The steps are in [app/README.md](../../app/README.md#add-a-screen-or-feature).

## Generated code

| After changing | Run | Commits |
|---|---|---|
| a `.proto` file | `make proto` | `backend/gen`, `app/lib/gen` |
| a freezed or drift class | `cd app && dart run build_runner build -d` | `*.freezed.dart`, `*.g.dart` |
| the Rust bridge in `app/rust` | `flutter_rust_bridge_codegen generate` (see [crypto/README.md](../../crypto/README.md)) | `app/lib/core/crypto/frb_generated` |
| the `drift` version | `make drift-worker` | `app/web/drift_worker.js`, `app/web/drift_worker.version` |

## Tests

- Go unit tests: `cd backend && go test ./internal/posts/...`
- Go integration tests (emulators running): `cd backend && FIREBASE_PROJECT_ID=demo-dzeroth-local go test -tags=integration ./internal/posts/`
- Dart tests: `cd app && flutter test test/features/posts/`
- Repo guards: `cd app && flutter test test/guards` and `bash scripts/promotion/test/run.sh`

On slower Windows machines, a complete Go test package can exceed the default
10-minute limit. Run the validation suites sequentially in Git Bash. On
memory-constrained machines, bound Go's runtime and package parallelism as well
as increasing the package limit for the local invocation:

```bash
GOMAXPROCS=2 GOFLAGS="${GOFLAGS:+$GOFLAGS }-p=2 -timeout=20m" make ci
GOMAXPROCS=2 GOFLAGS="${GOFLAGS:+$GOFLAGS }-p=2 -timeout=20m" make test-int
```

These overrides leave CI's existing limits and sharding unchanged. Prefer the
whole `make test-int` target on native Windows: the repository-wide test-name
filter used by integration shards can exceed Windows' command-line length limit.

What each kind is for:

| Kind | Where | Needs |
|---|---|---|
| Go unit tests | `*_test.go` beside the code, with in-memory fakes | nothing |
| Go integration tests | `*_integration_test.go`, build tag `integration` | the emulators |
| Go smoke tests | `backend/e2e` | the emulators; they boot the real handler |
| Go guard tests | `*_guard_test.go`, most in `backend/internal/apiserver` | nothing; they fail when a rule is broken |
| Flutter unit and widget tests | `app/test`, mirroring `app/lib` | nothing |
| Flutter guard tests | `app/test/guards` | nothing; they scan the source |
| Pictures of screens | `app/test/looks` | Linux; `SCREEN_GOLDENS=1` outside CI |
| Rust tests | `crypto/` | Rust; `make crypto-test` |
| Script fixtures | `scripts/ci/test`, `scripts/promotion/test` | `bash scripts/ci/run-fixture-tests.sh` |

Two coverage gates run on Go: `pkg/platform` in `make test`, and `internal/` (with a higher one for `internal/media`) in
`make test-int`.

## Rules for contributors and AI agents

There is no `CLAUDE.md` or `AGENTS.md` in the repository; the rules are these, `.github/CODEOWNERS`, the pull request
template and the comments at the top of the workflows and promotion scripts.

- **Ask the owner first** for: pushing to `main`, merging, `terraform apply`, dependency bumps (OpenMLS especially),
  `deny.toml`, `osv-scanner.toml`, `.gitleaks.toml` or `.github/zizmor.yml` ignores, raising a flag ceiling or rollback floor, and any change to
  `firebase/firestore.indexes.json`, `firebase/field-overrides.ack`, `.github/workflows/` or `scripts/promotion/flag-ceiling.json`
  (all are in CODEOWNERS).
- **Never put secrets in the repo.** Configuration is environment variables; secret values come from Secret Manager.
- **Do not hand-edit generated files**, and revert unrelated generated diffs a tool produced.
- **Do not weaken a guard test to make a change pass.** `app/test/guards/` and the Go guard tests exist because a past
  change broke the rule they pin. Fix the change, or ask.
- **`docs/` is gitignored except `docs/README.md`, `docs/guides/`, `docs/design/`, `docs/runbooks/` and `docs/audits/`.**
  Anything else you put there stays a local note: do not link to it from a tracked file. A new tracked folder needs a line in
  `.gitignore` first, or git skips its files without a word. Never commit `.superpowers/`.
- **Run the Go and Flutter suites one at a time** on a normal laptop; they are heavy. `make ci` is the bar for "done".
- **A new public RPC ships behind a `FEATURE_<NAME>` flag.** Prod rollout of a flag is, in order: a reviewed PR to the
  flag ceiling, the prod Terraform values and an owner-run `terraform apply`, the Firestore indexes, then the release and
  promote workflows. The pull request template asks you to say which steps need the owner and in what order.
- **Shared paths turn every CI group on:** `scripts/`, `testdata/` and most root files.
- **CI cost of a README.** A change only in `docs/`, the root `README.md` or `releases/` runs no job group. A README inside `app/`,
  `backend/` or another folder counts as a change of that folder.

## Local gotchas (Windows)

- Use Git Bash. The `Makefile` sets `SHELL := bash`; scripts are LF.
- Emulators must be started through `scripts/with-private-tmp.sh` (the make targets do), or two suites on one machine
  corrupt the Storage emulator's shared temp files. The integration shard `-run` regex can exceed Windows' command-line
  limit, so run the whole `make test-int` locally.
- `go test -race` needs cgo; the `Makefile` turns it on only when `CGO_ENABLED=1`.
- Working-tree Dart files are CRLF while git stores LF. Do not let a tool rewrite them; `git ls-files --eol` should show `i/lf w/crlf`.
- `shellcheck` is not installed locally, so CI is its only gate.

## Reference: post videos

The post composer accepts up to 20 photos or one H.264 MP4 clip up to 5 minutes, 96 MiB, and 1920 pixels per side, with optional AAC audio. In a feed the video most on screen plays muted and looped, unless the viewer's autoplay or data saver setting stops it; a tap on the poster plays it otherwise. Before publication the media service checks 4 to 15 sampled frames according to the clip duration and the poster with SafeSearch. The `media-screen` service (or the API itself with `MEDIA_SCREEN_MODE=local`) decodes the private upload using the GPL-licensed [go-ffmpreg embedded FFmpeg build](https://codeberg.org/gruf/go-ffmpreg) in a bounded WebAssembly runtime.
