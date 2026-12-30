# Group membership

Phase 1 · Module 7 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Creation validates the request and initial group state at `backend/internal/messaging/groups_service.go:151-171`. The client locks additions and removals by group at `app/lib/features/messages/groups/domain/group_crypto.dart:296-320` and `app/lib/features/messages/groups/domain/group_crypto.dart:511-534`. Removal intersects known devices with the current tree. Welcome handling persists device and group state in the same write at `app/lib/features/messages/groups/domain/group_crypto.dart:1542-1570`.

## 7.1 · P1 · A failed acknowledgement delays synchronization of a joined group

`app/lib/features/messages/groups/domain/group_crypto.dart:1571-1592` acknowledges batches after committing joins. A batch failure escapes to `app/lib/features/messages/groups/domain/group_chats.dart:836-847`, where the caught API error skips the following sync. Even an unrelated acknowledgement failure can suppress refresh for the pushed group. Repeated welcomes already have a local-group guard.

**Recommended change** — Separate durable join status from acknowledgement results. Schedule bounded acknowledgement retries and independently sync the requested group if its own join committed. Preserve permanent versus temporary failure handling.

## 7.2 · P2 · Unexpected push errors can escape the listener

`app/lib/app/groups_wiring.dart:118-125` launches an unawaited callback. `app/lib/features/messages/groups/domain/group_chats.dart:836-847` handles only group and app exceptions. A storage failure outside those types can become an unhandled asynchronous error.

**Recommended change** — Attach an error boundary like the startup handler at `app/lib/app/groups_wiring.dart:108-115`. Record a sanitized operation label and request reconciliation on the next live session.

## Platform and experience checks

Drop connectivity after committing a welcome on Android and reload the Web worker between batches. Return to a group after another device leaves. Show joining or pending sync until fresh membership is available. On unsupported iOS builds do not offer a join that cannot finish.

## Ownership and decomposition

Extract `app/lib/features/messages/groups/domain/welcome_inbox.dart` for `app/lib/features/messages/groups/domain/group_crypto.dart:1536-1592` and `app/lib/features/messages/groups/domain/group_membership_changes.dart` for locked additions and removals. Keep the same device store, locks and transaction boundaries.

## Regression coverage

Extend `app/test/features/messages/groups/group_crypto_test.dart:1136-1145` with a failure on the second batch of 51 welcomes. Redeliver them and check one join per group, no duplicate device state, eventual acknowledgement and independent refresh. Repeat with membership revoked while offline.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
