# API transport and platform middleware

Phase 1 · Module 3 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

`app/lib/core/network/api_client.dart:54-67` assembles session, headers and retry handling. `app/lib/core/network/interceptors.dart:109-139` rechecks ownership after token acquisition. Only reads declared side-effect-free get automatic retries at `app/lib/core/network/interceptors.dart:192-223`. The backend carries retry timing and daily bucket metadata at `backend/pkg/platform/ratelimit/interceptor.go:157-183`. `app/lib/core/network/rate_limit_hold.dart:20-48` preserves a longer hold using elapsed time. Keep mutation deduplication separate from retries, as in `backend/pkg/platform/idempotency/idempotency.go:70-106`.

## 3.1 · P1 · An old health probe can override a newer pause

`app/lib/core/network/interceptors.dart:54-60` reports pause responses. At `app/lib/core/network/service_paused_cubit.dart:22-39` markPaused accepts only running, so a refusal arriving while checking is lost. A previously started probe returning clear can hide the outage screen despite a newer refusal. `app/test/core/network/service_paused_test.dart:124-130` explicitly expects that ordering.

**Recommended change** — Track the latest pause notification number. Only a probe begun after the last refusal should clear the screen. Keep one outstanding probe and distinguish service refusal from ordinary authorization errors.

## 3.2 · P2 · Retry sleep cannot react to cancellation

`app/lib/core/network/interceptors.dart:208-222` awaits an unconditional backoff before handing the same request downstream. With defaults at `app/lib/core/network/interceptors.dart:183-187` the two sleeps total 600–798 ms. A dismissed screen can still wait through the sleep. The transport may independently abort the next attempt.

**Recommended change** — Check the request cancellation signal and remaining deadline before sleeping and before dispatch. Race the delay with cancellation and release any timer. Preserve the read-only classification.

## Platform and experience checks

Compare Web fetch at `app/lib/core/network/http_client_web.dart:5-7` with native HTTP on Android and iOS at `app/lib/core/network/http_client_io.dart:7-9`. Interrupt backoff by leaving a route, background and resume during Retry, and verify one recovery transition. A 401 alone should not be presented as a global pause (`app/test/core/network/service_paused_test.dart:139-145`).

## Ownership and decomposition

Extract `app/lib/core/network/retry_policy.dart` from `app/lib/core/network/interceptors.dart:183-223`. Keep retry eligibility, timing and cancellation injectable. Leave wire metadata and token binding in the existing interceptors.

## Regression coverage

Replace the no-op ordering expectation at `app/test/core/network/service_paused_test.dart:124-130` with separate old-probe and new-probe cases. Use fake time to cancel during each delay. Count transport attempts for a write, a safe read and a quota response.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
