# Notifications

Phase 1 · Module 17 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Push setup installs listeners and consumes the launch message at `app/lib/features/notifications/presentation/bloc/push_cubit.dart:171-192`. Tap routing passes locations through `app/lib/features/notifications/presentation/bloc/push_cubit.dart:263-266`. Token availability differs for Web service workers and iOS APNs at `app/lib/features/notifications/data/push_messaging.dart:181-200`. Module 1 S5–S6 covers shutdown. This review focuses on enable and seen state.

## 17.1 · P1 · Permission completion can update a replacement session

`app/lib/features/notifications/presentation/bloc/push_cubit.dart:196-213` checks closure after the system prompt but never compares the session captured before it. A stop or restart changes the generation at `app/lib/features/notifications/presentation/bloc/push_cubit.dart:334-350`. The subsequent register at `app/lib/features/notifications/presentation/bloc/push_cubit.dart:268-281` captures the newer generation. The user can see a stale prompt result applied after account changes.

**Recommended change** — Capture session and requesting identity before the prompt. Ignore stale results and re-read device permission for the active account under its own opt-in. Guard both success and error paths, including the feature-disabled callbacks at `app/lib/features/notifications/presentation/bloc/notification_prefs_cubit.dart:135-154`.

## 17.2 · P1 · Mark-seen can clear a newer badge

`app/lib/features/notifications/presentation/bloc/notifications_cubit.dart:395-409` drops overlapping requests and clears the badge unconditionally on success. `backend/internal/notifications/service.go:489-509` can return the previous timestamp within its minimum interval. A notification newer than that timestamp can lose its badge until the next refresh.

**Recommended change** — Compare the returned watermark with the newest observed activity. Clear only covered counts and queue one bounded follow-up when new activity arrives during the call.

## Platform and experience checks

On Web deny then grant permission, delay APNs availability on iOS and rotate the Android token during account change. Open a cold notification and check one navigation. Verify no duplicate badge or persistent spinner if the adapter returns null.

## Ownership and decomposition

Keep `app/lib/features/notifications/presentation/bloc/push_registration.dart` responsible for token generation and lifecycle. Extract `app/lib/features/notifications/presentation/bloc/seen_watermark.dart` for monotonic reconciliation. Navigation remains a detachable UI callback.

## Regression coverage

Extend `app/test/features/notifications/presentation/notifications_cubit_test.dart:45-85` with a push between request and response and a repeated old watermark. Hold a permission prompt over sign-out and feature disable. Assert no stale registration or preference failure appears in the next session.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
