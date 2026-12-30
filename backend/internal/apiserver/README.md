# apiserver

The composition root: the one place where every module is built, joined to the others and put on the HTTP server. It holds
wiring, not product rules. `cmd/api` and the smoke tests in `backend/e2e` both start the server through `Build`.

The folder is large because it also holds the tests that cross modules (over 200 test files). To find your way, use the name:

| Name | What it is |
|---|---|
| `<module>_wiring.go` | builds one module, and the adapters between it and the others |
| `*_guard_test.go` | a repository-wide rule, checked by reading the source |
| `*_integration_test.go` | a test of the whole server against the emulators |
| other `*_test.go` | a test of the wiring with fakes |

## Key files

| File | Role |
|---|---|
| `apiserver.go` | `Build`: the order in which everything is created |
| `chain.go` | the interceptor chain. The order matters; `chain_test.go` pins it. |
| `routes.go` | the route table, and `publicRoutes`, the short list served without sign-in |
| `interceptors_wiring.go`, `restrictions_interceptor.go`, `revocation_wiring.go` | what the chain needs from the modules |
| `flags_wiring.go` | the flag registry, and which flag needs which |
| `ratelimit_config.go`, `shared_caps.go` | the limit of every RPC |
| `internal_routes_wiring.go` | Pub/Sub and cron routes |
| `daily_maintenance.go`, `account_backstop_hourly.go`, `ciphertext_sweep.go`, `poll_vote_sweep.go`, `media_orphan_sweep.go` | the steps that ride those cron routes |
| `outbox_wiring.go`, `engagement_notice_outbox.go`, `notification_event_outbox.go` | work that must not be lost after a commit |
| `media_delivery.go`, `webpreview_media.go` | turning stored media into short-lived signed links |
| `public_ids_wiring.go` | translation between Firebase uids and public ids, at the edge |
| `lifecycle/` | one file per module: its account-deletion step and export section |
| `moderation/` | one file per kind of thing that can be reported |

## Dependencies

Every module, and nearly every platform package. Nothing imports this package except `cmd/api` and `backend/e2e`.

## How to extend

**Add a module:**

1. Write `<module>_wiring.go`, which builds it from the client, the flags and the other modules.
2. Call it from `build` in `apiserver.go`, after the modules it needs. Register its handler on the route table.
3. Add its flags to `featureRegistry` in `flags_wiring.go` and its limits to `ratelimit_config.go`.
4. Add its collections to `lifecycle_collections_guard_test.go`, and its eraser and export to `lifecycle/`.

**Join two modules:** the one that needs something declares a small interface. Write the adapter here. If the other module is
built later, use a slot that is filled afterwards, as `rankingWriterSlot` in `rankings_wiring.go` does.

**Add a cron step:** add it to an existing tick in `internal_routes_wiring.go`. A new Cloud Scheduler job also needs Terraform.

## Watch out

- A flag that is not in `featureRegistry` is loaded but always off for the app.
- An RPC that is not in `ratelimit_config.go` gets the default limit per user.
- Only `routeTable` may create a mux (`routes_guard_test.go`).
- The guard tests exist because a past change broke the rule. Fix the change, not the test.
