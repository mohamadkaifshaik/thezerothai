# Backend

The Go server of Dzeroth. One module (`github.com/dzeroth/dzeroth/backend`), one API binary, Firestore as the only database.

| Folder | What is in it |
|---|---|
| [cmd/](cmd/README.md) | The programs: the API, a helper service and the operator tools |
| [internal/](internal/README.md) | The domain modules, and `apiserver`, which joins them |
| [pkg/platform/](pkg/platform/README.md) | Shared infrastructure that knows nothing about the product |
| `gen/` | Generated from [proto/](../proto/README.md). Never edit. |
| `e2e/` | Smoke tests that boot the real handler |

`.golangci.yml` configures the linter. `.ko.yaml` says how the two deployed programs become container images.

How a request travels: [architecture.md](../docs/guides/architecture.md#the-path-of-one-request-backend). How to add an RPC, a
flag or a collection: [development.md](../docs/guides/development.md).

## Run

The command is in the [root README](../README.md#run-it-locally). `ENV` is `local` unless you set it. Local mode is relaxed:
`/internal/*` needs no token, image screening allows everything, and notifications are delivered in the same process. The
server refuses to run in local mode on Cloud Run.

All settings are environment variables, read in [pkg/platform/config](pkg/platform/config). An invalid one stops the start,
with a message that names it.

## Tests

| Command | Runs |
|---|---|
| `go test ./internal/<module>/` | the unit tests of one module |
| `FIREBASE_PROJECT_ID=demo-dzeroth-local go test -tags=integration ./internal/<module>/` | its integration tests too; needs `make emulators` |
| `make test` (from the root) | all unit tests, and the coverage gate on `pkg/platform` |
| `make test-int` (from the root) | everything against the emulators, `e2e/` included, and the coverage gate on `internal/` |
| `make bench` (from the root) | the benchmarks |
