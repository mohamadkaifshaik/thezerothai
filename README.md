# Dzeroth

Dzeroth is a text-first social app: posts, replies, a timeline, end-to-end encrypted messages, communities, lists,
articles, beacons (plans), regional rankings and moderation. This repository is a monorepo with a Go backend, a Flutter
client, a Rust encryption core, protobuf contracts and the Terraform that runs it on Google Cloud.

**New here?** Do these in order:

1. [Run it locally](#run-it-locally).
2. Read [Architecture](docs/guides/architecture.md): how a request travels, and which module owns what.
3. Open the README in the folder you are changing. Every backend module and every app feature has one.
4. When something does not work, start with the [debugging guide](docs/guides/debugging.md).

## Repository map

| Path | What it is | Start with |
|---|---|---|
| `proto/` | The API contract (buf v2). Every RPC shape is defined here. | [proto/README.md](proto/README.md) |
| `backend/` | The Go API, its operator tools and its shared packages | [backend/README.md](backend/README.md) |
| `backend/internal/<module>` | One domain module per capability (posts, graph, messaging, ...) | [backend/internal/README.md](backend/internal/README.md) |
| `backend/pkg/platform` | Shared infrastructure: config, flags, auth, errors, cursors, rate limits | [backend/pkg/platform/README.md](backend/pkg/platform/README.md) |
| `backend/cmd` | `api`, `media-screen` (deployed); `opsctl`, `seedstudio` and one-off tools (never deployed) | [backend/cmd/README.md](backend/cmd/README.md) |
| `backend/e2e` | Smoke tests that boot the real handler against the emulators | [backend/README.md](backend/README.md#tests) |
| `app/` | The Flutter client (web and Android; iOS has no encryption engine yet, so it is not released) | [app/README.md](app/README.md) |
| `app/lib/features/<feature>` | One folder per capability; the names line up with the backend modules | [app/lib/features/README.md](app/lib/features/README.md) |
| `app/lib/core`, `app/lib/shared` | App-wide services; widgets and helpers several features use | [core](app/lib/core/README.md), [shared](app/lib/shared/README.md) |
| `crypto/` | The Rust workspace of the end-to-end encryption core (MLS) and its web binding | [crypto/README.md](crypto/README.md) |
| `app/rust_asr/` | The Rust crate that turns speech into text on the device. It shares nothing with `crypto/`. | [app/rust_asr/README.md](app/rust_asr/README.md) |
| `firebase/` | Firestore and Storage rules, index definitions | [firebase/README.md](firebase/README.md) |
| `infra/terraform/` | Google Cloud infrastructure: shared `modules/`, and `envs/dev` and `envs/prod` | [infra/README.md](infra/README.md) |
| `scripts/` | Dev helpers, CI helpers and the fail-closed promotion validators | [scripts/README.md](scripts/README.md) |
| `loadtest/` | k6 load scenarios, log analyzers and shared helpers; emulators only | [loadtest/README.md](loadtest/README.md) |
| `testdata/` | Fixtures shared by the Go, Dart and Rust tests | [testdata/README.md](testdata/README.md) |
| `releases/` | One readiness record per release | [releases/README.md](releases/README.md) |
| `docs/` | Guides, design notes, runbooks and dated audits | [docs/README.md](docs/README.md) |
| `backend/gen`, `app/lib/gen` | Generated Go and Dart code. Never edit by hand; run `make proto`. | [proto/README.md](proto/README.md) |

These root files have to stay at the root, because the tools that read them look there: `Makefile`, `firebase.json`,
`firebase.graph-loadtest.json` (a second emulator port set, see `loadtest/README.md`), `.firebaserc`, `osv-scanner.toml`
and `.gitleaks.toml`.

## Architecture at a glance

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

- **One capability, one name.** A capability is one backend module, one proto package and, usually, one app feature
  folder. Start from the capability you are changing.
- **The contract is the proto.** The header comment of `proto/dzeroth/<pkg>/v1/*.proto` is the authoritative spec for
  behaviour, limits, errors and flags of that service.
- **Firestore is private to the server.** `firebase/firestore.rules` denies every client read and write.
- **Almost everything is behind a feature flag.** With no settings, a local API has only `graph` and `posts` on. The app
  hides a feature that is off. See [Feature flags](#feature-flags).

The full picture (capabilities, the path of one request, module ownership, the conventions that must not break) is in
[docs/guides/architecture.md](docs/guides/architecture.md).

## Prerequisites

| Tool | Version | Needed for |
|---|---|---|
| Go | the `go` line of `backend/go.mod`; CI pins the exact patch in `.github/workflows/ci.yml` | the backend |
| Flutter | `FLUTTER_VERSION` in `.github/workflows/ci.yml` | the app |
| Java | 21 or later | the Firebase emulators |
| Node.js with `npx`, or the Firebase CLI | the `firebase-tools` version in the `Makefile` | the Firebase emulators |
| `make` and a POSIX shell | Git Bash on Windows | every make target |
| `buf` | the version CI installs | `make proto`, `make buf-check`, `make ci` |
| `golangci-lint`, `shellcheck` | optional | linting before CI does |
| Rust, `cargo-ndk`, the Android NDK | see [crypto/README.md](crypto/README.md) | an Android build, or work on the encryption core |
| `k6` | optional | `make loadtest` |

No cloud account or secret is needed for local work: everything runs on the emulators with the project
`demo-dzeroth-local`.

## Run it locally

```bash
make dev
```

This starts the emulators, the API on port 8081 and the Flutter web app in Chrome (`scripts/dev.sh`).

Most features are off by default. Turn on what you need by setting its flag in the same shell first:

```bash
FEATURE_ENGAGEMENT=on FEATURE_REPLIES=on FEATURE_COMMUNITIES=on make dev
```

Encrypted messages on the web also need `make crypto-web` once.

To run the pieces separately, start the emulators:

```bash
make emulators
```

then the API, pointed at them, in a second terminal:

```bash
cd backend && \
FIREBASE_PROJECT_ID=demo-dzeroth-local PORT=8081 \
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  PUBSUB_EMULATOR_HOST=127.0.0.1:8085 STORAGE_EMULATOR_HOST=127.0.0.1:9199 \
  go run ./cmd/api
```

then the app, in a third:

```bash
cd app && flutter run -d chrome --web-port=7357 \
  --dart-define=USE_EMULATORS=true \
  --dart-define=API_BASE_URL=http://127.0.0.1:8081 \
  --dart-define=AUTH_EMULATOR_HOST=127.0.0.1:9099
```

Sign up with any made-up email address; the verification link appears in the emulator terminal.
[app/README.md](app/README.md) has the Windows PowerShell variant and notes on phone builds.

| Local service | Address |
|---|---|
| API | `127.0.0.1:8081` (`/health` answers when it is up) |
| Emulator UI | `127.0.0.1:4000` |
| Firestore, Auth, Pub/Sub, Storage | `8080`, `9099`, `8085`, `9199` |

## Commands

| Target | What it does |
|---|---|
| `make ci` | `fmt vet test buf-check lint flutter-analyze flutter-test`: what the pull request check requires. |
| `make fmt` / `make vet` / `make test` | gofmt check, `go vet`, Go unit tests with a coverage gate on `backend/pkg/platform`. |
| `make lint` | `golangci-lint` (skipped if not installed). |
| `make buf-check` | `buf lint`, and `buf breaking` against `origin/main` and the newest release tag. |
| `make proto` | Lint, check for breaking changes and regenerate Go and Dart code. Commit the generated diff. |
| `make flutter-analyze` / `make flutter-test` | `flutter analyze` (plus the CSP loader-hash check) and `flutter test`. |
| `make emulators` | Start the Firebase emulators. |
| `make test-int` | Go integration tests against the emulators (build tag `integration`). |
| `make e2ee-smoke` | The encrypted-messaging pipeline (two users, three devices) against the real API on the emulators. |
| `make crypto-test` / `make crypto-web` | Check and test the Rust encryption core / build its wasm into `app/web/mls/`. |
| `make speech-web` | Build the speech engine for the browser into `app/web/asr/`. |
| `make drift-worker` | Rebuild the web database worker after a `drift` bump. |
| `make dev` | Emulators, API and Flutter web together. |
| `make loadtest SCENARIO=<name>` | Run `loadtest/scenarios/<name>.js` with k6. |
| `make bench` | Go benchmarks (`BENCH=<regexp>` narrows them). |
| `make cost PROJECT_ID=<project>` | The last day's Firestore usage and this month's Cloud Vision units. |

`make help` lists the most used ones and the CI shard targets.

To test one thing:

```bash
cd backend && go test ./internal/posts/...
```

```bash
cd app && flutter test test/features/posts/
```

Integration tests, repository guards, coverage gates and what to do on a small machine are in
[docs/guides/development.md](docs/guides/development.md#tests).

## Feature flags

New public RPCs sit behind a `FEATURE_<NAME>` setting (`off`, `allowlist`, `percent` or `on`), with optional
`FEATURE_<NAME>_ALLOWLIST` and `FEATURE_<NAME>_PERCENT`. Flags are declared in `backend/pkg/platform/config/config.go` and
capped per environment in `scripts/promotion/flag-ceiling.json`. The server decides, and tells the app what is on in
`GetMe.enabled_features`.

The ceiling is the most a flag may be set to, not what is live: the live values are Terraform variables, whose committed
defaults are `off` for almost every flag. `jq '.envs.prod.flags' scripts/promotion/flag-ceiling.json` shows what prod may
turn on today.

## Environments

| Environment | Project | Deployed by |
|---|---|---|
| local | `demo-dzeroth-local` (emulators only) | `make dev` |
| dev | `dzeroth-dev` | every merge to `main` runs `deploy-dev.yml`; a dry run unless the repository variable `DEV_PROMOTE` is `true` |
| prod | `dzeroth-prod` | version tags, then a human runs `promote-prod.yml` |

See [docs/guides/releasing.md](docs/guides/releasing.md).

## Contributing

Branch as `feat/<slug>`, `fix/<slug>`, `chore/<slug>`, `docs/<slug>` or `test/<slug>`; use conventional commit titles such
as `feat(posts): ...`; one concern per pull request, squash-merged. `make ci` is the bar for "done".

Never put secrets in the repository. Configuration is environment variables, and secret values come from Secret Manager.
Some changes need the owner first (dependency bumps, workflows, flag ceilings, Firestore indexes and others):
the list, and the rules for AI agents, are in [docs/guides/development.md](docs/guides/development.md#rules-for-contributors-and-ai-agents).

When you add, move or remove a key file, update the README of its folder in the same pull request.
