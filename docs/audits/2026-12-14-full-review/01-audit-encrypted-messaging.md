# Encrypted send and receive

Phase 1 · Module 6 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Before sending, `app/lib/features/messages/domain/e2ee/sender/encrypted_sender_send.dart:18-55` verifies durable storage and reuses the stored key, generation, epoch and ciphertext. Acceptance checks the current vault and cleared boundary before transaction at `app/lib/features/messages/domain/e2ee/sender/encrypted_sender_send.dart:101-123`. Deferred receive retries reload records under session ownership at `app/lib/features/messages/domain/e2ee/receiver/message_receiver_failures.dart:811-832`. Receiver rate-limit waits are bounded at `app/lib/features/messages/domain/e2ee/receiver/message_receiver_walks.dart:1351-1356`.

## 6.1 · P1 · Restart can shorten a server-directed retry delay

`app/lib/features/messages/domain/e2ee/sender/encrypted_sender_send.dart:64-82` stores uncertain outcomes and earliest resend time in memory. `app/lib/features/messages/domain/e2ee/sender/encrypted_sender.dart:168-198` clears both. `app/lib/core/vault/vault_models.dart:164-207` persists the encrypted operation but has no corresponding deadline. A fresh sender draining the same row can send early even though a retry delay was returned, subject to other active rate limits.

**Recommended change** — Persist a bounded next-attempt timestamp with the encrypted row before releasing the drain. Restore it using a clock-skew policy, keep the same key and bytes, and clear the hold transactionally on resolution. Never infer rejection from a lost response.

## Platform and experience checks

On Web reload while waiting. On Android kill and relaunch after the server accepts but before local commit. The user should see one pending row, a meaningful retry time and one eventual delivery. On iOS verify the unsupported state described in Module 5. Resume and pause scheduling are distinct at `app/lib/features/messages/domain/e2ee/pipeline/e2ee_pipeline.dart:851-876` and `app/lib/features/messages/domain/e2ee/pipeline/e2ee_pipeline.dart:944-953`.

## Ownership and decomposition

Move sender scheduling to `app/lib/features/messages/domain/e2ee/sender/resend_policy.dart`. Split durable retry evaluation from `app/lib/features/messages/domain/e2ee/receiver/message_receiver_failures.dart:811-932` into `app/lib/features/messages/domain/e2ee/receiver/deferred_retry.dart`, keep page application in message_receiver_walks.dart and move lifecycle timers at `app/lib/features/messages/domain/e2ee/pipeline/e2ee_pipeline.dart:889-953` to `app/lib/features/messages/domain/e2ee/pipeline/thread_clocks.dart`.

## Regression coverage

`app/test/features/messages/domain/e2ee/sender/encrypted_sender_test.dart:840-871` separates retry timing from restart. Combine them using a fake clock, restart twice before expiry and reconcile a replayed server row. Require zero calls before expiry, one encryption and no duplicate unread increment.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
