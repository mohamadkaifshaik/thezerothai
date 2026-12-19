# Rankings and creator surfaces

Phase 1 · Module 21 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Leaderboard reads and region changes share one cubit. Compare server caching at `backend/internal/rankings/service.go:590-623` with creator window selection at `app/lib/features/creator_insights/presentation/bloc/creator_insights_cubit.dart:70-89` and rendering at `app/lib/features/creator_studio/presentation/creator_studio_screen.dart:164-172` and `app/lib/features/creator_studio/presentation/creator_studio_screen.dart:226-244`.

## 21.1 · P1 · Refreshing during a region update can strand the submit control

`app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:233-258` sets submittingRegion and exits before cleanup and invalidation if the read epoch changes. Even a cache hit advances it at `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:59-73`. `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:44-57` and `app/lib/features/rankings/presentation/bloc/rankings_state.dart:71-86` preserve that flag. A successful save can leave stale ranks and a busy form.

**Recommended change** — Give writes an independent account-scoped token. Release the matching busy flag in finally and invalidate that account’s snapshots after success. Reload the current selection without undoing a later filter change.

## 21.2 · P2 · Cache promotion extends snapshot freshness

`app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:80-90` timestamps a fresh disk hit at read time. `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:68-74` compares only elapsed memory time, so a snapshot about to expire can last another cache interval. Here and at `app/lib/features/creator_insights/presentation/bloc/creator_insights_cubit.dart:70-89` a backward wall-clock jump also satisfies the freshness comparison.

**Recommended change** — Keep the original expiry across tiers, reject negative ages and refresh at the earlier of the snapshot boundary and local TTL. Continue showing dated data while refreshing.

## Platform and experience checks

On Web switch scope by keyboard while saving. On iOS and Android resume across a window boundary with the creator panel open. Check the selected creator, visible interval and last-updated text at large font sizes.

## Ownership and decomposition

Move lease acquisition and release at `backend/internal/rankings/repo_firestore.go:663-701` into `backend/internal/rankings/rollup_lease.go`. Separate score work at `backend/internal/rankings/repo_firestore.go:491-523` into `rollup_scores.go` in that package. Keep publication conditional on lease ownership.

## Regression coverage

Extend `app/test/features/creator_insights/presentation/bloc/creator_insights_cubit_test.dart:370-425` with a clock rollback and window switch. Seed a disk hit just before expiry, advance past it and assert a refresh. Interleave a cached read and a failed or successful region write and assert the busy flag clears.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
