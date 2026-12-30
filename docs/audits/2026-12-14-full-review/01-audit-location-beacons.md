# Location and beacons

Phase 1 · Module 20 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

The reviewed setting is an area with versioned consent at `app/lib/features/location/presentation/bloc/location_settings_cubit.dart:87-135` and `app/lib/features/location/data/location_repository.dart:89-110`. Server paths include `backend/internal/location/service.go:246-282` and `backend/internal/beacons/service.go:496-523`. Check revocation through area clearing and consent state. This path alone does not establish GPS permission use.

## 20.1 · P1 · An older read can repopulate a cleared area

`app/lib/features/location/data/location_repository.dart:68-85` returns an outstanding future even when subsequent work replaces the memo. `app/lib/features/location/presentation/bloc/location_settings_cubit.dart:53-59` and `app/lib/features/location/presentation/bloc/location_settings_cubit.dart:139-159` accept updated settings, but `app/lib/features/location/presentation/bloc/location_settings_cubit.dart:67-83` still accepts the earlier result while open. The screen can contradict the successful clear. This does not prove server consent was restored.

**Recommended change** — Advance a revision on every repository change and completed write. Ignore older reads and errors, including those in a second open settings holder.

## 20.2 · P1 · Beacon actions unlock before reconciliation

`app/lib/features/beacons/presentation/bloc/beacon_detail_cubit.dart:98-126` relies on a refreshed view for request, withdraw and leave. `app/lib/features/beacons/presentation/bloc/beacon_detail_cubit.dart:136-162` clears keys and busy state before awaiting load. During a slow read a second call can reuse the old view with a fresh key.

**Recommended change** — Project the acknowledged membership immediately or keep the affected action disabled until refreshed. If refresh fails, offer a read retry and preserve the acknowledged outcome.

## Platform and experience checks

Exercise a second Web panel and keyboard activation, iOS background/resume and Android back during consent. Verify that the cleared label, nearby results and action availability agree. Retain the member display guard at `app/lib/features/beacons/presentation/bloc/beacon_detail_cubit.dart:66-82`.

## Ownership and decomposition

Put revision management in `location_settings_snapshot.dart` beside the repository. Extract `beacon_action_state.dart` beside the detail cubit for normalized payload, key and reconciliation status. Compare `app/lib/features/beacons/presentation/bloc/create_beacon_cubit.dart:41-60` before sharing key logic.

## Regression coverage

Extend `app/test/features/location/presentation/bloc/location_settings_cubit_test.dart:115-143` with a blocked refresh completing after clear across two subscribers. Hold `app/lib/features/beacons/presentation/bloc/beacon_detail_cubit.dart:43-59` open after each write, repeat the gesture, fail the read and assert one write plus a usable refresh.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
