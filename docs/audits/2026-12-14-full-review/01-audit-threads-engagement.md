# Posts, threads and engagement

Phase 1 · Module 13 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

The server binds pagination to caller, focal post and sort at `backend/internal/posts/service_thread.go:143-153` and `backend/internal/posts/service_thread.go:175-190`. Optimistic like and repost changes serialize the latest intent and compare generation at `app/lib/features/engagement/presentation/bloc/engagement_cubit.dart:243-274`. Preserve that separation between confirmed counters and local intent.

## 13.1 · P1 · The slowest first-page request can win a sort change

`app/lib/features/posts/presentation/thread/thread_cubit.dart:374-385` requests a new sort without assigning a request generation. `app/lib/features/posts/presentation/thread/thread_cubit.dart:503-542` checks closure but increments generation only after receiving a result. Meanwhile `app/lib/features/posts/presentation/thread/thread_cubit.dart:442-453` can launch a refresh using the prior sort. Old successes can replace newer replies and clear local entries. Old failures at `app/lib/features/posts/presentation/thread/thread_cubit.dart:542-560` can also replace valid content.

**Recommended change** — Assign a first-page request number before dispatch, capture the requested sort and ignore stale successes and errors. Invalidate old pagination at dispatch. Reconcile pending local replies by ID before replacing the list.

## Platform and experience checks

On Web alternate sorts via keyboard during reload. Pull to refresh on iOS during an optimistic reply and return via Android Back with an older page pending. Preserve the chosen sort, visible focal item, reply anchor and latest reaction. Show a nonblocking error for a failed refresh of existing rows.

## Ownership and decomposition

Extract `app/lib/features/posts/presentation/thread/thread_page_coordinator.dart` from `app/lib/features/posts/presentation/thread/thread_cubit.dart:503-561` and `app/lib/features/posts/presentation/thread/thread_cubit.dart:617-673`. Move impression wrapping at `app/lib/shared/widgets/post/card/post_card.dart:1263-1277` to `app/lib/shared/widgets/post/card/post_impression.dart`. Keep engagement confirmation in the existing cubit.

## Regression coverage

Use the thread fixture at `app/test/features/posts/presentation/thread/thread_cubit_test.dart:1-31` with two response completers. Resolve newest success then old failure and reverse that order. Combine with a locally inserted reply, a removed parent and a late like acknowledgement. Assert no duplicate rows or cursor from another sort.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
