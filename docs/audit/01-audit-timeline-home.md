# Timeline and home

Phase 1 · Module 14 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Relationship changes hide or restore authors immediately at `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:81-99`. Repository refresh uses a per-feed operation and guarded timestamps at `app/lib/features/timeline/data/timeline_repository.dart:267-292`. Older pages have a separate failure latch and explicit retry at `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:368-399`.

## 14.1 · P1 · A follow change can lose its scheduled refresh

The debounce at `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:95-100` calls refresh once. `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:302-311` returns early while refreshing. If a pre-follow response is still pending at timer expiry, no trailing follow refresh is retained by this listener. The visible feed can stay stale even after the relationship changed.

**Recommended change** — Record a dirty generation for Home. After current work settles, issue one trailing refresh if still dirty and active. Reuse the in-flight checks at `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:197-210` and honor rate limits.

## 14.2 · P2 · A temporary label lookup failure can stick for the tab lifetime

`app/lib/features/lists/presentation/bloc/home_tabs_cubit.dart:42-53` and `app/lib/features/lists/presentation/bloc/home_tabs_cubit.dart:69-85` add each missing label to a set before fetching. A caught API failure never removes that key. Rebuilding the same tab can leave a generic label despite restored connectivity.

**Recommended change** — Track pending and successful lookups separately. Allow a bounded retry on reconnect or explicit refresh. Stop retrying removed or inaccessible tabs.

## Platform and experience checks

Throttle a Web tab, background iOS during refresh and switch Android between Wi-Fi and cellular. Follow multiple authors while offline. Check one trailing refresh, restored labels and stable scroll position without a full-screen spinner over cached rows.

## Ownership and decomposition

Move follow scheduling to `app/lib/features/timeline/presentation/bloc/home_refresh_scheduler.dart` and label retry to `app/lib/features/home/presentation/bloc/tab_label_loader.dart`. Keep repository token invalidation and visible selection separate.

## Regression coverage

`app/test/features/timeline/presentation/bloc/timeline_cubit_follow_refresh_test.dart:56-75` finishes the first load before changing follows. Hold it past the debounce, then release. Verify one trailing call for a burst, zero after close and no refresh on a list. Return one transient label error and verify a later successful label replacement.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
