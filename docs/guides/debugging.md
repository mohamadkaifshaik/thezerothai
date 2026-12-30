# Debugging guide

Start with the table. The sections after it explain how to look closer on each side.

## Symptoms and where to look first

| What you see | Usual cause | Do this |
|---|---|---|
| A feature is missing in the app, or an RPC answers `FEATURE_DISABLED` | Its flag is off. Locally only `graph` and `posts` are on by default. | Start the API with `FEATURE_<NAME>=on`. `metadata.feature` in the answer names the flag. See [Which flags are on](#which-flags-are-on). |
| The flag is on, but the feature still does not show | The flag depends on another one, or the app has an old answer | Check the `Require(...)` lines in `backend/internal/apiserver/flags_wiring.go`. Then restart the app: it reads flags from `GetMe`. |
| Every call answers `PROFILE_REQUIRED` or `EMAIL_NOT_VERIFIED` | The account is not set up yet. These checks run before the flag check. | Open the verification link from the emulator terminal, then create the profile. |
| `unauthenticated`, "missing bearer token" | No Firebase ID token was sent, or it is from another project | Check that the app runs with `USE_EMULATORS=true` when the API uses the emulators. |
| "No connection" in the app, but the API is up | Wrong `API_BASE_URL`, or the browser blocked the call (CORS) | Locally any `localhost` or `127.0.0.1` port is allowed. For other origins set `CORS_ALLOWED_ORIGINS` on the API. |
| `RATE_LIMITED` while testing | A per-user or per-IP limit | Read `limit_name` in the log line. Limits are in `backend/internal/apiserver/ratelimit_config.go`. |
| `IDEMPOTENCY_KEY_REUSED` | The same key was sent with a different request | One key per user intent. Make a new key when the content changes. |
| Works locally, fails on dev with an index error | A composite index is missing. The emulator does not enforce indexes. | Add it to `firebase/firestore.indexes.json`. |
| "internal error" in the app | An unexpected error in the API. The cause is never sent to the client. | Find the `ERROR` line in the API log. See [Follow one request](#follow-one-request). |
| Notifications, counters or scheduled posts do not move | Background work has no scheduler locally | [Call the cron route by hand](#background-work-does-not-run-locally). |
| A guard test fails | The change broke a repository rule | Read the test's comment. Change the code, not the guard. |
| The API stops at startup with `config: ...` | A setting is invalid. Startup is strict on purpose. | The message names the variable. |
| Emulator tests fail with `ENOENT` under `storage/blobs` | Two emulator suites share one temp folder | Start emulators through `make`, or `scripts/with-private-tmp.sh`. |

## Backend

### Reading the log

The API writes one JSON object per line. Each RPC writes exactly one line whose `message` is `request`:

| Field | Meaning |
|---|---|
| `rpc` | the procedure, for example `/dzeroth.posts.v1.PostService/CreatePost` |
| `code` | `ok`, or the Connect code |
| `error_reason` | the `ErrorReason` the client was given, without its prefix |
| `client_request_id` | the app's `X-Request-Id` for this call |
| `uid_hash` | the caller, hashed. Raw user ids are never logged. |
| `limit_name` | which limit refused the call |
| `gate` | which check stopped the call early, for example `email_unverified` |
| `latency_ms` | how long it took |

An unexpected error writes a second line with severity `ERROR`, the full cause and a stack trace.

If the API's output goes to a file, this lists the calls that failed:

```bash
grep -h '^{' api.log | jq -c 'select(.message=="request" and .code!="ok") | {rpc,code,error_reason,client_request_id}'
```

### Which flags are on

The API logs every flag once at startup, in a line whose `message` is `feature_flags`:

```bash
grep -h '^{' api.log | jq -r 'select(.message=="feature_flags").flags | to_entries[] | select(.value!="off") | "\(.key) \(.value)"'
```

What one user gets is in `enabled_features` of `GetMe`. It can differ from the startup line, because a flag can be on for
some people only.

### Follow one request

1. In the app or the browser's network tab, take the `x-request-id` request header.
2. Find the `request` line with that `client_request_id`. Its `code` and `error_reason` say what the client was told.
3. `error_reason` present: a check refused the call. Search the reason in the module, for example
   `ErrorReason_ERROR_REASON_LIMIT_REACHED` under `backend/internal/<module>`.
4. Code `internal`: read the `ERROR` line beside it. It carries the cause.
5. No line at all: the call never reached the chain. Look at the per-IP limit, CORS and the address.

The checks run in a fixed order, in `backend/internal/apiserver/chain.go`. A refusal early in the list hides one later in it.

### Call the API without the app

This makes a verified user on the Auth emulator and calls an RPC. Run it in one shell, with the emulators and the API up.

```bash
AUTH=http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1
EMAIL=dev@example.com; PASSWORD=a-long-dev-password
post() { curl -s -H 'Content-Type: application/json' "$@"; }

USER_ID=$(post -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" "$AUTH/accounts:signUp?key=fake" | jq -r .localId)
post -H 'Authorization: Bearer owner' -d "{\"localId\":\"$USER_ID\",\"emailVerified\":true}" \
  "$AUTH/projects/demo-dzeroth-local/accounts:update" > /dev/null
TOKEN=$(post -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\",\"returnSecureToken\":true}" \
  "$AUTH/accounts:signInWithPassword?key=fake" | jq -r .idToken)

rpc() { post -H "Authorization: Bearer $TOKEN" -d "$2" "http://127.0.0.1:8081/$1"; echo; }

rpc dzeroth.identity.v1.IdentityService/CreateProfile \
  '{"idempotencyKey":"local-create-profile-0001","handle":"dev_one","displayName":"Dev One"}'
rpc dzeroth.identity.v1.IdentityService/GetMe '{}'
```

The path is `<proto package>.<Service>/<Method>`, and the body is the request message as JSON. `Bearer owner` works on the
emulator only.

### Look at the data

Open the emulator UI at `http://127.0.0.1:4000/firestore`. To find which module owns a collection, read
`backend/internal/apiserver/lifecycle_collections_guard_test.go`, which lists every collection with its owner.

Emulator data is gone when the emulators stop.

### Background work does not run locally

There is no Cloud Scheduler on your machine. Call the route yourself; locally `/internal/*` needs no token. The method is
`POST`, and the answer is `204` with no body:

```bash
curl -i -X POST http://127.0.0.1:8081/internal/cron/trends-refresh
```

The routes are in `backend/internal/apiserver/internal_routes_wiring.go`. The log says what each step did.

### Slow code

Build the API with the profiler. It starts only with `ENV=local` and listens on localhost:

```bash
cd backend && ENV=local PPROF_ADDR=localhost:6060 go run -tags=pprof ./cmd/api
```

Then, while a load runs (`make loadtest SCENARIO=<name>`):

```bash
go tool pprof -http=: 'http://localhost:6060/debug/pprof/profile?seconds=30'
```

`make bench` runs the Go benchmarks.

## App

### Where an error comes from

`app/lib/core/network/connect_error_mapper.dart` turns every server answer into one `AppException` type
(`app/lib/core/network/app_exception.dart`). Set a breakpoint in the mapper to see the raw answer. From there:

| Type | Means |
|---|---|
| `FeatureDisabledException` | The flag is off. Often thrown by the client's own gate, with no request sent. |
| `ServicePausedException` | The front end answered 403 before the API did |
| `NetworkException` | No answer at all |
| `SessionEndedException` | The session was ended from another device, or by the server |
| `RequestSessionChangedException` | The account changed while the call waited, so it was dropped on purpose |
| `UnknownApiException` | The server sent something the mapper does not know: check that `make proto` was run on both sides |

The text a person sees comes from the feature's `*_error_messages.dart`.

### Logs

Debug builds print records from `package:logging` to the console, with the logger's name first, for example
`network.interceptors`. Release builds print nothing.

### The screen shows old data

The app shows its local cache first, then refreshes. The cache is `app/lib/core/storage/app_database.dart` (drift).

- After you change a table, raise `schemaVersion`, add the migration and run `dart run build_runner build -d`.
- A write that started before a sign-out is dropped by `SessionEpoch`. That is intended.
- On the web, if sqlite is not available the cache is in memory and is empty after a reload.

### Encrypted messages

Read [crypto/README.md](../../crypto/README.md) first. Three things to know before you start:

- The server cannot read these messages, so its log only says which step failed.
- On the web, run `make crypto-web` once, or the engine cannot start.
- For group chats, [group-encryption.md](../runbooks/group-encryption.md) explains each log line.

`make e2ee-smoke` runs two users and three devices against the real API. Use it to see if a problem is in the pipeline or on
one device.

### Startup configuration

Values from `--dart-define` are fixed when the app starts. After changing one, stop the app and run it again; a hot reload is
not enough. All of them are read in `app/lib/app/app_config.dart`.

## Tests

| Problem | Try |
|---|---|
| A Go test fails only in CI | CI uses the race detector and a random order: `cd backend && go test -race -shuffle=on ./internal/<module>/` |
| Many integration tests fail at once | The emulators are not running, or `FIREBASE_PROJECT_ID` is not `demo-dzeroth-local` |
| A picture test fails | Open the `failures/` folder beside the test. If the new look is right, on Linux: `SCREEN_GOLDENS=1 flutter test --update-goldens <file>` |
| `flutter analyze` passes but `make flutter-analyze` fails | The CSP hash check. Run `bash scripts/csp/check-firebase-loader-hashes.sh firebase.json app` |
| `lifecycle_collections_guard_test.go` fails | A collection has no erasure row. See [Add a Firestore collection](development.md#add-a-firestore-collection) |
| A CI job was skipped | `scripts/ci/changed-groups.sh` decided that your paths do not need it |

## On dev and prod

Use Cloud Logging with the same field names (`jsonPayload.rpc`, `jsonPayload.error_reason`,
`jsonPayload.client_request_id`). For an alert, open its runbook: the alert text links to it, and
[docs/README.md](../README.md#runbooks) lists them all.

To look at or repair real data, use `opsctl` ([backend/cmd/opsctl/README.md](../../backend/cmd/opsctl/README.md)). It asks for
the project by name, and most commands that write have a `--dry-run`.
