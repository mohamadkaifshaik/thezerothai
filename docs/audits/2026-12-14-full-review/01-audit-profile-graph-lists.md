# Profile, graph and lists

Phase 1 · Module 15 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

The graph block operation updates relationships, resets followed-by and removes the stored follow at `app/lib/features/graph/data/graph_repository.dart:346-365`. List headers clear on epoch changes at `app/lib/features/lists/data/lists_repository.dart:120-140`. These guards protect account boundaries but do not order two changes within one account.

## 15.1 · P1 · Profile refresh can undo a newer graph change

`app/lib/features/profile/presentation/bloc/profile_cubit.dart:82-118` starts relationship and profile reads together and replaces the ready state. A later confirmed block or follow processed at `app/lib/features/profile/presentation/bloc/profile_cubit.dart:250-272` can be overwritten by the original response. `app/lib/features/graph/data/graph_repository.dart:249-276` uses the cache epoch, which can remain unchanged through the mutation. The header can show stale follow status or totals.

**Recommended change** — Record a per-user relationship revision when starting the read. At completion merge only fields still current and preserve the latest confirmed block. Reconcile counts without applying a follow delta twice.

## 15.2 · P2 · Failed list follow rolls back unrelated header updates

`app/lib/features/lists/presentation/bloc/list_detail_cubit.dart:63-72` accepts live headers while `app/lib/features/lists/presentation/bloc/list_detail_cubit.dart:148-178` restores the entire pre-tap header on failure. A concurrent rename or member change can disappear.

**Recommended change** — Store only the pending follow intent and apply it over the latest authoritative header. Drop the intent on failure without replacing newer metadata.

## Platform and experience checks

Use public IDs on and off. On Web edit in another tab, on iOS return via swipe after blocking and on Android resume after list membership changes. Confirm correct account identity, disabled actions while uncertain and no flash of the prior header.

## Ownership and decomposition

Extract `app/lib/features/profile/presentation/widgets/profile_counts.dart` from `app/lib/features/profile/presentation/widgets/profile_header.dart:671-782` and `app/lib/features/profile/presentation/widgets/profile_metadata.dart` from `app/lib/features/profile/presentation/widgets/profile_header.dart:1100-1128`. Keep data merging in ProfileCubit and list intent changes in ListDetailCubit.

## Regression coverage

Extend `app/test/features/profile/presentation/bloc/profile_cubit_test.dart:372-391` with a pending refresh completed after a confirmed block. Repeat with a new profile ID. Deliver a list rename between optimistic follow and refusal. Require the new name and previous confirmed follow state.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
