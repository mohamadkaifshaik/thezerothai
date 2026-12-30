# Dzeroth

Dzeroth is a text-first social app: posts, replies, a timeline, end-to-end encrypted messages, communities, lists,
articles, beacons (plans), regional rankings and moderation. This repository is a monorepo with a Go backend, a Flutter
client, a Rust encryption core, protobuf contracts and the Terraform that runs it on Google Cloud.

## Layout

| Path | What it is |
|---|---|
| `proto/dzeroth/<pkg>/v1/*.proto` | API contracts (buf v2). Every RPC shape is defined here. |
| `backend/cmd/api` | The single HTTP server: Connect-RPC handlers, `/health`, internal Pub/Sub push and cron endpoints. |
| `backend/cmd/media-screen` | The private service that builds GIF and video contact sheets for screening, so FFmpeg stays out of the API. |
| `backend/cmd/opsctl` | Operator CLI (backfills, moderation levers, trends, waitlist). Never deployed. |
| `backend/cmd/seedstudio` | Local-only dashboard on `127.0.0.1:4100` that creates starter accounts, communities, lists, posts and articles from Excel files or a composer. Never deployed. |
| `backend/cmd/{seedrankings,locationbackfill}` | One-off tools: demo rankings for the emulators, and the profile location label migration. |
| `backend/internal/<module>` | Domain modules (see "Backend modules" below). Each module owns its Firestore collections; other modules call it only through its `api.go`. |
| `backend/pkg/platform/*` | Shared infrastructure (config, feature flags, auth, errors, cursors, idempotency, rate limits, storage, logging). |
| `backend/gen`, `app/lib/gen` | Generated Go and Dart code. Do not edit by hand; regenerate with `make proto`. |
| `backend/e2e` | Smoke tests against a running API and the emulators. |
| `app/` | Flutter client (web and Android; iOS has no encryption engine yet, so it is not released). See `app/README.md`. |
| `crypto/` | Rust workspace of the end-to-end encryption core (MLS) and its web binding. See `crypto/README.md`. |
| `firebase/` | Firestore and Storage rules, index definitions. |
| `infra/terraform/` | Google Cloud infrastructure for the `dev` and `prod` environments. |
| `scripts/` | Dev helpers, CI helpers and the fail-closed promotion validators (`scripts/promotion/`, see its `README.md`). |
| `loadtest/` | k6 load scenarios (`scenarios/`), log analyzers (`analyzers/`) and shared helpers (`lib/`); emulators only. |
| `releases/` | Per-release readiness records. |
| `testdata/` | Fixtures shared by the Go, Dart and Rust tests. |
| `docs/` | Design notes (`design/`), runbooks (`runbooks/`) and audits (`audits/`, `audit/`). |
| `PRODUCTION_ROADMAP.md` | The client production roadmap: what was found, decided and done. |

## What the product does (use cases)

Dzeroth is a social network where text is the main medium. Each capability below is one backend module (a Go package
under `backend/internal/`), one proto package (`proto/dzeroth/<pkg>/v1`) and, on the client, one folder under
`app/lib/features/`. Start from the capability you are changing; the three names line up.

| Capability | What a user does | Backend module | Client feature |
|---|---|---|---|
| Identity and accounts | Sign in (Google, Apple, email), pick a @handle, edit a profile, export or delete the account | `identity` | `auth`, `onboarding`, `profile`, `account`, `settings` |
| Posts | Write posts, threads, replies, quotes, polls, drafts, scheduled posts; attach up to 20 photos, one GIF or one video | `posts`, `media` | `posts`, `media` |
| Social graph | Follow, request to follow a private account, block, mute | `graph` | `graph` |
| Timeline | Read the home feed, a profile's feed, a list's feed | `timeline` (no storage of its own: feeds are built on read) | `timeline`, `home` |
| Engagement | Like, repost, bookmark, vote, share; view counts | `engagement` | `engagement` |
| Messages | 1:1 conversations and group chats (up to 32 people, 64 with `groups_large`), end-to-end encrypted with MLS; plaintext is refused wherever `e2ee_required` is on. Photos, voice messages, files, video, replies, forwarding, pins, history transfer and encrypted backup each have their own flag. Delivery is by push and polling (the realtime socket is off and no client uses it) | `messaging`, `keys`, `realtime` | `messages`, `keys` |
| Communities and lists | Join interest communities; curate lists and pin them as Home tabs | `communities`, `lists` | `communities`, `lists` |
| Articles | Long-form articles read separately from timeline previews; publishing needs the Plus subscription | `articles` | `articles` |
| Plans (beacons) | Time-boxed invitations with request-to-join, tied to a chosen area | `beacons`, `location` | `beacons`, `location` |
| Search and discovery | People, posts, lists, communities, hashtags, trends, an explore feed, regional rankings | `search`, `rankings` | `search`, `rankings` |
| Notifications | In-app list and push, with preferences | `notifications` | `notifications` |
| Safety | Report content, see your account status and appeal; staff work cases in the app's moderation console or with `opsctl` | `moderation` | `moderation` |
| Creator tools | Creator Studio with an account overview and insights | `identity` (`GetCreatorInsights`) | `creator_studio`, `creator_insights` |
| Premium | Subscription status, authoritative on the server; checkout is not open yet | `billing` | `premium` |
| Full Story | Context added to a post and rated by the community, with contributor recognition. Off in every environment (`full_story`, `story_rewards`) | `stories` | `stories` |
| Public web | Landing page and app waitlist; server-rendered previews and social cards for public pages | `waitlist`, `webpreview` | `app/web/landing.html` |

Encrypted messages are the one area with their own Rust code. `crypto/README.md` explains where it sits in the
system and how a message travels; read it before touching `messaging`, `keys`, `app/lib/core/crypto`,
`app/lib/core/vault` or `app/lib/features/messages/domain/e2ee`.

## How the system fits together

```
 Flutter app (web, Android; iOS not released)           Google Cloud
 --------------------------------------------           ------------------------------------------------
 screens -> cubits/blocs -> repositories                Firebase Hosting (web app, /api/** rewrite) -+
        |                        |                                                                    |
   drift cache (local)      ApiClient (Connect-RPC over HTTPS, protobuf) --------------------------> Cloud Run "api"
   vault (encrypted chats)  interceptors: App Check + Firebase ID token                              (one Go binary)
                                                                                                          |
                                                                                Cloud Run "media-screen" (private, FFmpeg)
 Firebase Auth (identity provider) <- ID token verified by the API              Firestore  <-- the only datastore; the API
 Realtime: WebSocket /ws/messaging (built, off: REALTIME_WS)                    reaches it with the Admin SDK, clients never
                                                                                Cloud Storage (media), Pub/Sub (push + jobs),
 Operators: opsctl, seedstudio (never deployed)                                 Cloud Scheduler (cron), Secret Manager
```

- **One API process.** `backend/cmd/api` builds one HTTP server. Every client call is a Connect-RPC (HTTP + protobuf)
  procedure generated from `proto/`. The other kinds of route are `/internal/*` (Pub/Sub push and cron, protected by an
  OIDC verifier), the signed RevenueCat webhook, and a short allowlist of public routes (`publicRoutes` in
  `backend/internal/apiserver/routes.go`): health, web previews and the waitlist.
- **One helper service.** With `MEDIA_SCREEN_MODE=remote` (the Terraform default) the API asks the private `media-screen`
  service for the still frames of a GIF or video; with `local` it builds them itself.
- **Firestore is private to the server.** `firebase/firestore.rules` denies every client read and write; all access goes
  through the Go API.
- **The contract is the proto.** `proto/dzeroth/<pkg>/v1/*.proto` header comments are the authoritative spec for
  behaviour, limits, errors and feature flags of each service. Read the header of the service you change before the code.
- **Client and server are versioned separately.** The client sends its capability level in the `x-dz-client` header, the
  server can set a minimum, and the client shows a feature only if `GetMe` lists it in `enabled_features`.

### The path of one request (backend)

1. Hosting forwards `/api/**` to Cloud Run. `backend/cmd/api/main.go` loads config, checks App Check settings and calls
   `apiserver.Build` (`backend/internal/apiserver/apiserver.go`), the only composition root. The end-to-end smoke tests in
   `backend/e2e` boot the same handler.
2. Outer layers: CORS, a per-IP flood limit (`/health` exempt), a request size cap, then the route table
   (`routes.go`). Only `routeTable` creates a mux; a guard test forbids any other.
3. Interceptor chain (`apiserver/chain.go`, pinned by `chain_test.go`), outermost first: logging, panic recovery, client
   info, App Check, Firebase ID token, verified identity, session cut, sign-in method, rate limit, token revocation,
   session audit, degraded mode, account status, moderation restrictions, error mapping, public-id translation. Order
   matters: the session cut runs before the rate limiter.
4. The generated handler calls the module's `Server` (`internal/<module>/server.go`). It is thin: read the caller's uid
   from the context (never from the request body), check the feature flag, set a deadline, convert proto to domain types,
   call `Service`.
5. `Service` (`service*.go`) applies, in order: feature flag, validation, idempotency, policy and cross-module reads
   through other modules' `api.go`, then its `Repo`.
6. `Repo` (`repo_firestore*.go`) talks to Firestore in transactions or `store.Batch`. Errors are `*apierr.Error` and are
   mapped once, in `mw.ErrorMapping`; unknown errors become a generic INTERNAL and never leak.

### Backend modules (`backend/internal/`)

| Module | Owns | Depends on |
|---|---|---|
| `identity` | `users/{uid}`, handles, public ids, privacy, session cut, creator insights, account lifecycle and deletion | location (place catalogue only) |
| `graph` | follows, follow requests, blocks, mutes | identity |
| `posts` | posts, scheduled posts, polls | graph, identity |
| `timeline` | nothing stored; feeds computed on read | communities, graph, identity, lists, posts |
| `engagement` | likes, reposts, bookmarks, poll votes, shares | graph, identity, posts |
| `media` | media records, signed upload and delivery URLs, screening | none |
| `notifications` | notifications, devices, push tokens | graph, identity |
| `search` | trends, people, posts and explore search | communities, graph, identity, lists, posts, timeline |
| `moderation` | reports, cases, appeals, account restrictions, the staff audit log | identity, posts |
| `messaging` | conversations, groups, messages, MLS commits and welcomes, message archives and backups | graph, identity, keys, posts |
| `keys` | E2EE device directory and key packages | none |
| `communities`, `lists` | their own collections | graph, identity |
| `articles`, `stories` | their own collections | posts |
| `beacons` | plans and their participants | communities, graph, identity, location |
| `rankings` | leaderboards and opt-ins | identity, location |
| `location`, `billing`, `waitlist` | their own collections | none |
| `realtime` | in-memory WebSocket hub, nothing persisted | none |
| `webpreview` | public server-rendered previews and OG cards; nothing stored | none |
| `firestoreindexes` | a test-only package that checks the queries against `firebase/firestore.indexes.json` | none |
| `apiserver` | wiring only | everything |

Each module owns its collections. Other modules use it only through its `api.go` interfaces (the consumer declares the
interface to avoid import cycles). A few modules read `users` directly (billing, rankings seed, search explore); treat
that as a documented exception to check, not as a pattern to copy. Shared infrastructure is in `backend/pkg/platform/`:

| Package | Role |
|---|---|
| `apierr` | the one error type (`code`, `reason`, `message`, `metadata`) |
| `authn` | ID token and App Check verification, `UIDFromContext`, account status and session-cut interceptors |
| `config` | environment-variable config and feature specs |
| `flags` | `FEATURE_*` registry: off, allowlist, percent, on |
| `idempotency` | `idempotency/{hash}` records, key format check |
| `cursor` | sealed (AES-GCM), bound, expiring page tokens |
| `limits`, `ratelimit` | page-size clamp; token buckets, daily caps, per-IP guard |
| `store`, `fsclient` | Firestore client, `Batch` unit of work, transaction helpers |
| `publicid`, `userref` | uid to public-id translation, driven by the `user_ref` proto option |
| `outbox`, `pubsubpush`, `pubsubpublish` | durable post-commit work, Pub/Sub push verification and publish |
| `logger`, `mw`, `degraded`, `cache`, `objstore`, `ticks`, `quota`, `snowflake` | logging with hashed ids, interceptors, read-only mode, caches, signed URLs, verification marks, counters, ids |
| `clientinfo`, `httpcors`, `health` | the app's capability header, browser CORS, the health probe |
| `handle`, `ids`, `namekey`, `pageresume`, `shardcount`, `riskhash` | the @handle grammar, uid format, name folding for search, resuming a page over a changing list, sharded counters, keyed hashes for risk signals |

### Conventions that must not break

- **The caller is the token, not the body.** Never read a user id from a request field to decide who is calling.
- **Thin handlers, plain domain types.** No Firestore code in `server.go`; no proto types in `api.go` or `service*.go`.
- **Errors:** return `*apierr.Error`; never build a `connect.Error` in a service. Flag-off is `flags.DisabledError()`.
- **Feature flags** are checked inside each service or server (not in a shared interceptor), before any Firestore read. A
  new flag needs a spec and load line in `backend/pkg/platform/config/config.go`, registration in
  `backend/internal/apiserver/flags_wiring.go`, and an entry in `scripts/promotion/flag-ceiling.json` (owner-reviewed).
- **Idempotency:** every mutating RPC takes `idempotency_key` (16 to 64 of `[A-Za-z0-9_-]`) and validates its format.
- **Pagination:** every list clamps with `limits.ClampPageSize` and uses sealed `cursor` tokens, never offsets.
- **Rate limits** live in `backend/internal/apiserver/ratelimit_config.go`; an RPC not listed gets the per-user default bucket.
- **Reads are marked** `option idempotency_level = NO_SIDE_EFFECTS` in the proto, because read-only (degraded) mode blocks every RPC without it.
- **User ids in protos** need the `user_ref` option; `backend/pkg/platform/userref` has a guard test. Modules keep Firebase uids
  internally and never translate ids themselves; the edge swaps them for public ids (`u` + 26 characters) when
  `FEATURE_PUBLIC_IDS` is on.
- **Logs carry no uids, handles, text or tokens.** Use `logger.HashUID` and enums, counts and booleans.
- **A new Firestore collection needs an owner for erasure and export:** `apiserver/lifecycle_collections_guard_test.go`
  fails otherwise. Queries that need a composite index go into `firebase/firestore.indexes.json` (the emulator does not
  enforce indexes).
- **Generated code is never edited** (`backend/gen`, `app/lib/gen`, `*.g.dart`, `*.freezed.dart`, the Rust bridge output).

### Add an RPC, end to end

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

## How a change ships

1. Branch (`feat|fix|chore|docs|test/<slug>`), conventional-commit title, one concern per PR, squash-merge.
2. A pull request runs `.github/workflows/ci.yml`. A `changes` job (`scripts/ci/changed-groups.sh`) decides which job
   groups run from the changed paths, and any shared or unknown path turns every group on. Required checks are
   "make ci", "make test-int", "promotion scripts" and, for `infra/terraform/**`, the Terraform lint and plan. The two
   summary jobs fail on any unexpected skip or failure, so a skipped group is not silently green.
   The groups also cover the Rust core, the browser tests of the encryption, a debug Android build and an encrypted
   messaging smoke test against the real API on the emulators.
3. The slow suites are sharded: Flutter tests (6 shards), Go unit tests (3) and Go integration tests (6). Shards are packed
   by `scripts/ci/shard.sh` from the timing files in `scripts/ci/timings/`; refresh them with
   `scripts/ci/refresh-timings.sh` (modes `flutter`, `go-names`, `go-packages`, `go-costs`), whose header explains how to get
   the logs. Integration shard time is dominated by `internal/apiserver`.
4. Merge to `main` runs `deploy-dev.yml`: build, validate the Cloud Run revision with the promotion scripts, smoke test,
   promote and soak, with automatic rollback. It is a dry run unless the repository variable `DEV_PROMOTE` is `true`.
5. Production: merge `releases/vX.Y.Z-readiness.md` with a line that is exactly `VERDICT: GO`, run `ci.yml` by hand on that
   commit of `main` and wait until it is green (both prod workflows refuse a commit without it), push tag `vX.Y.Z`
   (`release-prod.yml` stages a zero-traffic candidate and builds the mobile artifacts), then a human runs
   `promote-prod.yml` at stage 10 and, 15 minutes to 24 hours later, at stage 100 with the stage-10 run id. Only stage 100
   deploys prod Hosting. The rollback target is the revision that stage 10 recorded as its baseline; a stage that fails,
   is cancelled or times out before its new traffic is verified returns to it by itself. Stage 100 stops first when a
   rollback floor forbids that return (`allow_no_rollback` goes on without one). (In dev it is only ever the `last-good` tag.)
6. Infrastructure is Terraform in `infra/terraform/envs/{dev,prod}` over shared `modules/`. CI only plans; a human applies.

| Workflow | Trigger | Purpose |
|---|---|---|
| `ci.yml` | pull request, manual (`verbose_test_int`) | all checks; never deploys |
| `deploy-dev.yml` | push to `main`, manual | dev build, validate, promote or dry run, then rules and Hosting |
| `release-prod.yml` | tag `v*`, manual on a tag | zero-traffic prod candidate and the signed Android bundle. The iOS job refuses to build while the app has no encryption engine on iOS and prod may require encryption |
| `promote-prod.yml` | manual only | human-approved traffic shift (stage 10, then 100) |
| `terraform.yml` | PRs touching `infra/terraform/**` | fmt, tflint, checkov, validate, read-only plan; never applies |
| `security.yml` | pull request, push to `main`, weekly, manual | CodeQL (Go, JavaScript, Rust, workflows), gitleaks (committed secrets) and zizmor (workflow mistakes). CodeQL findings are in the Security tab |
| `rust-policy.yml` | weekly, manual | advisory policy and `cargo deny` for `crypto/` and `app/rust` |
| `nightly.yml` | every night, manual | Creator Studio journey, repeated tests that catch flakiness, post video on an Android emulator, media coverage report |
| `bench.yml` | manual only | the Go benchmarks twice on one runner, compared with benchstat |

`scripts/` holds: `ci/` (change detection, sharding, coverage gates), `promotion/` (fail-closed validators for flags,
traffic, rollback and Firestore indexes, plus the dev and prod orchestration), `crypto/` (builds the MLS wasm and checks
the Rust advisory policy), `csp/` (checks the Content-Security-Policy hashes in `firebase.json`), `auth/` (Firebase Auth
settings that Terraform cannot manage), dev helpers (`dev.sh`, `e2ee-smoke.sh`, `with-private-tmp.sh`), cost reports
(`cost-*.sh`), message benchmarks (`bench-messages*.sh`) and `prepare-web-landing.sh`, which puts the landing page at `/`
of the built web app.

## Rules for AI agents and new contributors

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
- **`docs/` is gitignored except `docs/design/`, `docs/runbooks/` and `docs/audits/`.** Anything else you put there stays a
  local note: do not link to it from a tracked file. Never commit `.superpowers/`.
- **Run the Go and Flutter suites one at a time** on a normal laptop; they are heavy. `make ci` is the bar for "done".
- **A new public RPC ships behind a `FEATURE_<NAME>` flag.** Prod rollout of a flag is, in order: a reviewed PR to the
  flag ceiling, the prod Terraform values and an owner-run `terraform apply`, the Firestore indexes, then the release and
  promote workflows. The pull request template asks you to say which steps need the owner and in what order.
- **Shared paths turn every CI group on:** `scripts/`, `testdata/` and most root files.

## Local gotchas (Windows)

- Use Git Bash. The `Makefile` sets `SHELL := bash`; scripts are LF.
- Emulators must be started through `scripts/with-private-tmp.sh` (the make targets do), or two suites on one machine
  corrupt the Storage emulator's shared temp files. The integration shard `-run` regex can exceed Windows' command-line
  limit, so run the whole `make test-int` locally.
- `go test -race` needs cgo; the `Makefile` turns it on only when `CGO_ENABLED=1`.
- Working-tree Dart files are CRLF while git stores LF. Do not let a tool rewrite them; `git ls-files --eol` should show `i/lf w/crlf`.
- `shellcheck` is not installed locally, so CI is its only gate.

## Environments

- **local**: Firebase Emulator Suite with project `demo-dzeroth-local` (Firestore 8080, Auth 9099, Pub/Sub 8085,
  Storage 9199, Emulator UI 4000) and the API on port **8081**.
- **dev**: Google Cloud project `dzeroth-dev`. Every merge to `main` runs `deploy-dev.yml`, which is a dry run
  unless the repository variable `DEV_PROMOTE` is `true`.
- **prod**: Google Cloud project `dzeroth-prod`, deployed from version tags.

## Prerequisites

Go (version in `backend/go.mod`), Flutter (version pinned in `.github/workflows/ci.yml`), the Firebase CLI,
`buf`, `make`, and a POSIX shell (Git Bash on Windows). `golangci-lint` and `shellcheck` are optional locally. An Android
build also needs Rust, `cargo-ndk` and the Android NDK, and encrypted messages on the web need `make crypto-web` first: see
`crypto/README.md` for the versions.

## Run it locally

```
make dev
```

starts the emulators, the API on port 8081 and the Flutter web app in Chrome (`scripts/dev.sh`). To run the
pieces separately:

```
make emulators                       # Firebase emulators (firestore, auth, pubsub, storage)

# in a second terminal: the API, pointed at the emulators
cd backend
FIREBASE_PROJECT_ID=demo-dzeroth-local PORT=8081 \
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  PUBSUB_EMULATOR_HOST=127.0.0.1:8085 STORAGE_EMULATOR_HOST=127.0.0.1:9199 \
  go run ./cmd/api

# in a third terminal: the app
cd app && flutter run -d chrome --web-port=7357 \
  --dart-define=USE_EMULATORS=true \
  --dart-define=API_BASE_URL=http://127.0.0.1:8081 \
  --dart-define=AUTH_EMULATOR_HOST=127.0.0.1:9099
```

`make dev` sets the emulator variables for you (it runs the API inside `firebase emulators:exec`). See
`app/README.md` for the Windows PowerShell variant and notes on mobile builds.

## Make targets

| Target | What it does |
|---|---|
| `make ci` | `fmt vet test buf-check lint flutter-analyze flutter-test`: what the pull request check requires. |
| `make fmt` / `make vet` / `make test` | gofmt check, `go vet`, Go unit tests with a coverage gate on `backend/pkg/platform`. |
| `make lint` | `golangci-lint` (skipped if not installed). |
| `make buf-check` | `buf lint` and `buf breaking` against `origin/main`. |
| `make proto` | Lint, check for breaking changes and regenerate Go and Dart code. Commit the generated diff. |
| `make flutter-analyze` / `make flutter-test` | `flutter analyze` (plus the CSP loader-hash check) and `flutter test`. |
| `make emulators` | Start the Firebase emulators. |
| `make test-int` | Go integration tests against the emulators (build tag `integration`). |
| `make e2ee-smoke` | The encrypted-messaging pipeline (two users, three devices) against the real API on the emulators. |
| `make crypto-test` / `make crypto-web` | Check and test the Rust encryption core / build its wasm into `app/web/mls/`. |
| `make drift-worker` | Rebuild the web database worker after a `drift` bump. |
| `make dev` | Emulators, API and Flutter web together. |
| `make loadtest SCENARIO=<name>` | Run `loadtest/scenarios/<name>.js` with k6. |
| `make bench` | Go benchmarks (`BENCH=<regexp>` narrows them). |
| `make cost PROJECT_ID=<project>` | The last day's Firestore usage and this month's Cloud Vision units. |

`make help` lists the most used ones and the CI shard targets.

## Feature flags

New public RPCs sit behind a `FEATURE_<NAME>` setting, with optional `FEATURE_<NAME>_ALLOWLIST` and
`FEATURE_<NAME>_PERCENT`. Flags are declared in `backend/pkg/platform/config/config.go` and capped per
environment in `scripts/promotion/flag-ceiling.json`. The client shows UI only for features the server reports
as enabled.

The ceiling is the most a flag may be set to, not what is live: the live values are Terraform variables, whose committed
defaults are `off` for almost every flag. `jq '.envs.prod.flags' scripts/promotion/flag-ceiling.json` shows what prod may
turn on today.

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

After changing a freezed or drift class run `cd app && dart run build_runner build -d`.

## Release flow

1. Merge to `main`: CI runs and `deploy-dev.yml` deploys to dev (or performs a dry run, see above).
2. Add `releases/vX.Y.Z-readiness.md` containing the line `VERDICT: GO` (see `releases/README.md`).
3. Run the `CI` workflow by hand on that commit of `main` and wait until it is green. CI does not run on `main` by itself, and the release workflows refuse a commit without this run.
4. Tag `vX.Y.Z` to stage a zero-traffic production candidate. Mobile builds require `PROD_API_BASE_URL` to match that service's canonical URL. Both use version `X.Y.Z` and the release workflow run number as their build number. The Android job verifies the bundle's version before the production signing job signs and verifies it. The iOS job stops while the app has no encryption engine on iOS and prod may require encryption; otherwise it produces an unsigned app for signing. See the [release workflow](.github/workflows/release-prod.yml).
5. A human runs the `promote-prod` workflow to move traffic, first at stage 10 and later at stage 100. The promotion
   scripts in `scripts/promotion/` validate flags, traffic shape and the rollback target, and fail closed.

Infrastructure changes go through `infra/terraform/`: plans run in CI and are applied by a human.

## Contributing

Branch as `feat/<slug>`, `fix/<slug>`, `chore/<slug>`, `docs/<slug>` or `test/<slug>`; use conventional commit
titles such as `feat(posts): ...`; one concern per pull request, squash-merged. Never put secrets in the repo:
configuration is environment variables and secret-backed values come from Secret Manager.

### Post videos

The post composer accepts up to 20 photos or one H.264 MP4 clip up to 5 minutes, 96 MiB, and 1920 pixels per side, with optional AAC audio. In a feed the video most on screen plays muted and looped, unless the viewer's autoplay or data saver setting stops it; a tap on the poster plays it otherwise. Before publication the media service checks 4 to 15 sampled frames according to the clip duration and the poster with SafeSearch. The `media-screen` service (or the API itself with `MEDIA_SCREEN_MODE=local`) decodes the private upload using the GPL-licensed [go-ffmpreg embedded FFmpeg build](https://codeberg.org/gruf/go-ffmpreg) in a bounded WebAssembly runtime.
