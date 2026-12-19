# Composition and publishing

Phase 1 · Module 12 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

The composer gates route exit on submission and handoff at `app/lib/features/posts/presentation/composer/composer_screen.dart:1253-1278`. The sender restores by account and checks generation at `app/lib/features/posts/presentation/composer/post_sender.dart:571-597`. It stores media, draft ownership, key and ambiguity together at `app/lib/features/posts/presentation/composer/post_sender.dart:1378-1409`.

## 12.1 · P0 · A failed write-ahead update can be mistaken for success

For an already saved retry, `app/lib/features/posts/presentation/composer/post_sender.dart:883-912` awaits the update marking a key used and the outcome ambiguous before CreatePost. `app/lib/features/posts/presentation/composer/post_sender.dart:1276-1289` catches storage exceptions and completes the returned future normally. A call can therefore leave the device while disk still describes the earlier attempt. Process death after server acceptance can leave recovery unable to tell whether to verify or reissue. Actual duplication depends on key reuse and server deduplication.

**Recommended change** — Keep a recovered future for queue continuity and return the original failing future to mandatory callers. Require a confirmed write for a durable retry, keep the same operation key and surface a storage failure without sending until the state can be reconciled.

## 12.2 · P1 · Full persistence failure lacks the partial-save warning

`app/lib/features/posts/presentation/composer/post_sender.dart:1400-1417` flags photos omitted by a successful text-only save. If save throws, the finally block clears saving and `app/lib/features/posts/presentation/composer/post_sender.dart:1276-1289` only reports the error. A user may assume a failed post survives restart.

**Recommended change** — Expose an explicit memory-only state with retry and copy-text actions. Distinguish unavailable storage from intentional text-only retention.

## Platform and experience checks

Disconnect after upload, use Undo and try scheduling again. Reload Web with photo retention unavailable, interrupt Android after server acceptance and use iOS swipe-back while the draft dialog is open. Check that one draft or one published post remains and that validation errors retain input.

## Ownership and decomposition

Split `app/lib/features/posts/presentation/composer/post_send_journal.dart` from `app/lib/features/posts/presentation/composer/post_sender.dart:1276-1417` and `app/lib/features/posts/presentation/composer/composer_exit_guard.dart` from `app/lib/features/posts/presentation/composer/composer_screen.dart:1253-1278`. Keep one owner of operation keys and do not release attachment memory until persistence succeeds.

## Regression coverage

Extend `app/test/features/posts/presentation/composer/post_sender_offline_test.dart:732-757` with write failure before dispatch and a kill after dispatch. Repeat the Web text-only case at `app/test/features/posts/presentation/composer/post_sender_offline_test.dart:1175-1192`. Assert no second operation key and an explicit unsaved indicator on rejected writes.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
