# Communities

Phase 1 · Module 16 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Server detail derives caller role after resolving visibility at `backend/internal/communities/service.go:553-569`. The client preserves the previous header on transient failure at `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:69-101`. Request moderation keeps a key per action and member at `app/lib/features/communities/presentation/bloc/community_requests_cubit.dart:169-202`.

## 16.1 · P1 · An older detail request can restore obsolete membership

Only load advances the generation at `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:69-89`. Marking unavailable at `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:128-130` and completing leave at `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:183-213` do not invalidate an outstanding load. A late pre-leave response can restore ready status and prior controls. This is a client state issue and does not establish server access.

**Recommended change** — Advance a shared detail revision on membership changes and invalidation. After a successful leave clear member-only presentation state. Re-fetch role before showing privileged controls again.

## 16.2 · P2 · Member previews can arrive after access changes

`app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:106-124` checks availability before starting but only closure after the await. A prior member list can populate state even after the detail becomes unavailable.

**Recommended change** — Bind preview requests to role and generation. Clear previews on access loss and discard stale completions. Retain the neutral placeholder while permission is uncertain.

## Platform and experience checks

In a private community, revoke a role while the Web detail is open. Background Android and return after leave. Swipe back on iOS while a join request is pending. Check details, member previews and moderation actions agree after reconnect.

## Ownership and decomposition

Extract `app/lib/features/communities/presentation/bloc/community_access_state.dart` for load and membership revisions. Keep request decisions separately keyed by member. Preserve the prior visible header only on transient errors with unchanged access.

## Regression coverage

`app/test/features/communities/presentation/bloc/community_detail_cubit_refresh_test.dart:38-65` covers failed first load versus failed refresh. Delay a successful load, complete leave or mark unavailable, then return old details and faces. Assert no role resurrection. Repeat approve and decline with an intervening list reload.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
