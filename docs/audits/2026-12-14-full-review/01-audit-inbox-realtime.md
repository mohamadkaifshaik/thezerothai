# Inbox, threads and realtime

Phase 1 · Module 8 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Foreground refresh collapses trailing push work at `app/lib/features/messages/presentation/bloc/conversations_cubit.dart:298-307`. Older pages use a separate request key and cold-open on rejected cursors at `app/lib/features/messages/data/messaging_repository.dart:354-388`. Local realtime delivery uses a nonblocking send at `backend/internal/realtime/hub.go:205-221`, so a saturated subscriber can miss events. Reconciliation must use the server snapshot.

## 8.1 · P1 · An unexpected pagination error can strand the footer

`app/lib/features/messages/presentation/bloc/conversations_cubit.dart:528-544` sets loadingMore before reading local and remote data but catches only AppException. A failed local store read at `app/lib/features/messages/data/messaging_repository.dart:354-358` can escape that catch. The next retry returns immediately while loadingMore remains set. The refresh path already handles unexpected errors at `app/lib/features/messages/presentation/bloc/conversations_cubit.dart:341-350`.

**Recommended change** — Reset the busy flag for every live completion. Report unexpected failures with a sanitized operation name and keep existing rows with an actionable footer.

## 8.2 · P2 · Manual pagination bypasses refresh exclusion

`app/lib/features/messages/presentation/bloc/conversations_cubit.dart:514-526` and `app/lib/features/messages/presentation/bloc/thread_cubit.dart:755-772` check refreshing and remaining pages for scroll loads but omit those checks on retry. A stale footer action can initiate an older-page read during refresh.

**Recommended change** — Use one admission check for retry and scroll. Bypass only the prior failure latch. Bind the result to the current cursor and refresh generation.

## Platform and experience checks

On Web scroll rapidly with a wheel then retry while reconnecting. On iOS pull to refresh and swipe back during an older load. On Android background and reopen with a missed event. Confirm unread markers converge and the scroll anchor survives a failed page.

## Ownership and decomposition

Move pagination admission into `app/lib/features/messages/presentation/bloc/page_request_policy.dart`. Extract older-page storage coordination from `app/lib/features/messages/data/messaging_repository.dart:354-388` to `app/lib/features/messages/data/conversation_pager.dart`. Preserve the distinct encrypted history adapter at `app/lib/features/messages/presentation/bloc/thread_cubit.dart:775-787`.

## Regression coverage

`app/test/features/messages/presentation/bloc/conversations_cubit_test.dart:444-484` covers ordinary retry. Add a non-API store exception, retry during refresh, expiry of the cursor and late results after close. Saturate a local subscriber in a fixture and verify snapshot recovery rather than relying on event count.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
