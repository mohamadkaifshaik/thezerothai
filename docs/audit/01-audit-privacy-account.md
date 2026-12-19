# Settings, privacy and account lifecycle

Phase 1 · Module 24 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Review protected-post settings at `app/lib/features/settings/presentation/bloc/protect_posts_cubit.dart:54-96`, account deletion at `app/lib/features/account/presentation/bloc/account_cubit.dart:132-189` and export download freshness at `app/lib/features/account/presentation/bloc/data_export_cubit.dart:410-462` alongside local deletion and device telemetry. Separate server acceptance, local recovery and final cleanup.

## 24.1 · P1 · A local write failure can strand an accepted export

`app/lib/features/account/presentation/bloc/data_export_cubit.dart:222-271` enters requesting and awaits `app/lib/core/storage/app_database.dart:699-718` before recording the job ID in memory or starting a timer. A thrown transaction error exits with requesting still set, which blocks retry while open.

**Recommended change** — Adopt the acknowledged job in the current session first. Handle persistence failure explicitly, keep polling in memory and offer a local save retry with a warning about restart. Do not request a second export.

## 24.2 · P1 · A previous poll can erase a replacement job

`app/lib/features/account/presentation/bloc/data_export_cubit.dart:321-357` captures an ID but only checks closure after the fetch. Its not-found branch can reach `app/lib/features/account/presentation/bloc/data_export_cubit.dart:293-296` even after closure. `app/lib/core/storage/app_database.dart:721-721` deletes every saved export. `app/lib/features/account/presentation/bloc/data_export_cubit.dart:299-319` also takes the current epoch at write time. A delayed result can remove or overwrite a newer resume record.

**Recommended change** — Capture UID, epoch, job ID and request generation at poll start, recheck across awaits and on errors, and make deletion conditional on that same owner and job inside the transaction.

## 24.3 · P2 · Device cleanup has no partial-failure result

`app/lib/core/telemetry/telemetry_controller.dart:191-198` runs several cleanup steps. `app/lib/core/telemetry/telemetry_controller.dart:265-272` consumes each exception. Later steps continue, but the caller cannot tell whether a local identifier or unsent report remained.

**Recommended change** — Preserve best-effort progression and return a per-step outcome. Retry failed cleanup in the correct account scope without recording identifiers or blocking sign-out.

## Platform and experience checks

On Web reload after a storage failure. On iOS and Android background during reauthentication and return after link expiry. Keep the waiting state accessible, require a fresh download gesture where necessary and avoid displaying signed URLs in errors.

## Ownership and decomposition

Extract `export_poll_session.dart` beside the export cubit for timer, revision and backoff. Move `app/lib/core/storage/app_database.dart:699-721` to `account_export_store.dart` beside the database with scoped save and conditional delete. Keep download launch separate.

## Regression coverage

Build on `app/test/features/account/presentation/bloc/data_export_cubit_test.dart:417-435` and `app/test/features/account/presentation/bloc/data_export_cubit_test.dart:514-537`. Fail the first save, then complete a stale not-found after another account saves. Assert the replacement survives and polling stops on disposal. Fail each telemetry adapter separately and verify the remaining steps still run.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
