# Platform packages

Shared building blocks. They know nothing about posts, messages or any other product idea, and none of them imports a
module from `internal/`. Each package comment is the full documentation: `go doc ./pkg/platform/<name>`.

## Errors, requests and logs

| Package | Role |
|---|---|
| `apierr` | The one error type: code, reason, message, metadata. Services return it; the edge converts it. |
| `mw` | Interceptors for every call: the request log line, panic recovery, the deadline, error mapping |
| `logger` | JSON logs, hashed ids, and helpers that remove ids from errors |
| `buildinfo` | Which commit a binary was built from |
| `health` | The answer to `/health`. Depends on nothing. |
| `httpcors` | Browser CORS |

## Who is calling, and may they

| Package | Role |
|---|---|
| `authn` | Firebase ID tokens, App Check, the session cut, account status, `UIDFromContext` |
| `clientinfo` | The `x-dz-client` header, and the lowest app version a feature accepts |
| `ratelimit` | Token buckets, daily caps, the per-IP guard |
| `quota` | Per-person daily counters, stored in Firestore |
| `degraded` | Read-only mode, for a cost spike |
| `pubsubpush` | Checks that a call to `/internal/*` came from Google |
| `riskhash` | Keyed hashes for abuse signals, so raw values are never stored |

## Configuration

| Package | Role |
|---|---|
| `config` | Every environment variable and flag. One file per area; `config.go` has the rest and the final checks. |
| `flags` | `off`, `allowlist`, `percent` or `on`, and flags that need another flag |

## Firestore and other storage

| Package | Role |
|---|---|
| `fsclient` | The one Firestore client |
| `store` | `Batch`: one atomic write that several modules add to. Also retries. |
| `idempotency` | The record that makes a repeated call harmless |
| `outbox` | Follow-up work, written with the change and retried until done |
| `cache` | A small cache in the process, with a time limit |
| `hotcount` | Counters of very popular accounts, communities and lists |
| `shardcount` | A counter spread over several documents |
| `objstore` | Cloud Storage: read, write, signed links |
| `pubsubpublish` | Publishes one Pub/Sub message |

## Ids, names and paging

| Package | Role |
|---|---|
| `ids` | The format of a user id |
| `publicid` | Swaps Firebase uids and public ids at the edge |
| `userref` | Finds the proto fields that hold a user id |
| `snowflake` | Ids that sort by time |
| `handle` | The grammar of a @handle |
| `namekey` | How a name is folded for search |
| `cursor` | Sealed page tokens that expire |
| `pageresume` | Going on with a list that changed between two pages |
| `limits` | Page size and request size |
| `ticks` | The mark beside a verified name |

## How to extend

- **A new setting:** `config.go`, or the file of its area. Check the value at start and fail with a message that names the
  variable. Add it to Terraform for dev and prod.
- **A new feature flag:** see [development.md](../../../docs/guides/development.md#add-a-feature-flag).
- **A new package:** only for something at least two modules need. It must work without importing `internal/`.

## Watch out

- `make test` requires 70% coverage over all of these packages.
- Rate limits and caches live in each process. With several instances the real limit is higher, and another instance can
  serve an older copy until its time limit.
- Never log a user id. Use `logger.HashUID`, and `logger.RedactErr` or `logger.ScrubErr` for errors.
- `ratelimit/cluster.go` is not used by the server yet. It belongs to the account-risk feature, which is off.
