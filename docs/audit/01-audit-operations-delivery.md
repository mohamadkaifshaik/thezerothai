# Operations and delivery

Phase 1 · Module 25 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

`backend/pkg/platform/config/config.go:562-576` rejects local defaults on Cloud Run. `backend/cmd/opsctl/main.go:319-343` routes specialist commands ahead of shared flag parsing. Compare Firebase rules and emulator configuration at `firebase.json:2-8` and `firebase.json:162-180` with `.github/workflows/ci.yml:701-718`. Production scheduling at `infra/terraform/envs/prod/main.tf:605-638` shares a tick across the handlers at `backend/internal/apiserver/internal_routes_wiring.go:80-85`.

## 25.1 · P3 · A successful scheduler response can conceal a deferred batch

`backend/pkg/platform/outbox/sweep.go:97-120` reports context exhaustion in Deferred with a nil error. `backend/internal/apiserver/outbox_wiring.go:104-122` logs ok for a nil error and preserves the publish response. A repeated cutoff can delay work before it reaches the stuck-item threshold monitored at `infra/terraform/modules/monitoring/main.tf:574-585`. Counters exist, but HTTP success alone cannot establish progress.

**Recommended change** — Preserve the publish response. Distinguish partial, skipped, empty and complete batches in metrics. Track oldest due age and alert on sustained deferral, separately from exhausted retries. Verify budget starvation with a controlled clock.

## 25.2 · P3 · A green widget shard can include invalid interactions

`.github/workflows/ci.yml:276-292` and `Makefile:150-159` rely on test exit status. The same-tree run produced 13 caught-exception banners and 11 missed gestures. `app/test/core/router/routes/app_router_drafts_test.dart:423-441` drains exceptions while `app/test/features/notifications/presentation/notifications_screen_test.dart:902-910` taps an offscreen tab. A route or selection assertion may miss the intended behavior.

**Recommended change** — Provide the destination dependencies, replace broad exception draining with specific expectations and reveal the target before tapping. After fixing the fixtures in the [baseline](00-repo-map.md), enforce hit-test warnings as failures and track unexpected exceptions by fixture.

## 25.3 · P3 · First-page performance can pass on unusable content

`loadtest/scenarios/timeline_read.js:76-95` checks latency, volume and errors. `loadtest/scenarios/timeline_read.js:152-166` checks the first page only for HTTP 200. A fast empty or malformed response on a known populated fixture can satisfy these checks while the feed is unusable.

**Recommended change** — Seed a deterministic visible item for a dedicated reader. Assert response shape and expected inclusion with a threshold on semantic failures. Keep an intentionally empty reader separate.

## Platform and experience checks

`.github/workflows/ci.yml:490-499` and `.github/workflows/ci.yml:552-559` describe a conditional Android debug build, skipped in the reviewed run. Browser crypto checks at `.github/workflows/ci.yml:294-312` cover a narrower path than Web navigation. Retain platform-specific evidence for Web reload, iOS background return and Android back on a populated feed. Measure user-visible readiness separately from RPC latency.

## Ownership and decomposition

Move environment validation to `backend/pkg/platform/config/environment.go` and command dispatch to `backend/cmd/opsctl/dispatch.go`. Preserve injectable clock and opener, exit status and help output. Keep claim, retry and conditional removal together at `backend/pkg/platform/outbox/sweep.go:154-194`. Extract batch outcome classification into `backend/pkg/platform/outbox/outcome.go`.

## Regression coverage

Test deadline expiry before and during a batch, successful processing followed by a failed removal, and safe replay. Exercise invalid environment and help paths with a fake opener. Run emulator fixtures and both malformed and valid synthetic timeline responses in isolation. No operations command against live data, deployment, Terraform apply or load run was performed.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
