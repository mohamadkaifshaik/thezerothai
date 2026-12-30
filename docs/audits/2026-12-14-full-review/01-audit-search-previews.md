# Search and web previews

Phase 1 · Module 18 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Autocomplete cancels debounce and rejects stale network results at `app/lib/features/search/presentation/bloc/search_suggestions_cubit.dart:113-163`. Results bind paging to round and token at `app/lib/features/search/presentation/bloc/search_results_cubit.dart:230-249`. The preview handler checks method, feature availability and path shape before fetching at `backend/internal/webpreview/handler.go:139-160`. Successful HTML permits a five-minute shared cache at `backend/internal/webpreview/handler.go:327-335`, which must be included when measuring freshness.

## 18.1 · P1 · A recent-search read can emit after disposal

`app/lib/features/search/presentation/bloc/search_suggestions_cubit.dart:179-186` tests isClosed before awaiting the nested read. Closing the cubit during that read still allows emit to run on a closed stream. The timer cancellation at `app/lib/features/search/presentation/bloc/search_suggestions_cubit.dart:194-197` cannot cancel the read.

**Recommended change** — Await the read into a local, then check closure and request generation immediately before emitting. Handle storage errors without blocking navigation.

## 18.2 · P1 · A late recent-search write can undo Clear

`app/lib/features/search/data/recent_searches_store.dart:45-59` and `app/lib/features/search/data/recent_searches_store.dart:75-90` implement add and remove as read-modify-write but clear directly deletes. An earlier mutation can read old history, finish after Clear and repopulate it. `app/lib/features/search/presentation/bloc/search_suggestions_cubit.dart:107-109` also lets a late initial read replace newer visible history.

**Recommended change** — Serialize changes per account through the same queue including Clear. Invalidate older read results on every user action. Retain the epoch check for account switches.

## Platform and experience checks

Use Web keyboard search then immediate route navigation, iOS swipe dismissal and Android Back during history edits. Verify empty history persists after relaunch. Compare restricted and newly removed links in a fresh browser and through a warm preview cache. Keep unavailable and empty results distinguishable.

## Ownership and decomposition

Extract `app/lib/features/search/data/recent_search_queue.dart` for mutations. Separate preview response policy from `backend/internal/webpreview/handler.go:308-336` into `backend/internal/webpreview/response.go` and explicitly document cache lifetime for each visibility class.

## Regression coverage

Extend the sequential clear test at `app/test/features/search/data/recent_searches_store_test.dart:44-54`. Race two adds, clear while a read is pending and close before final read completion. Require no late emission and no restored cleared query. Test delayed autocomplete results, an expired results page and GET/HEAD consistency for unavailable previews.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
