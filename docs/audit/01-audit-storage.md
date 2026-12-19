# Storage and offline recovery

Phase 1 · Module 4 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Drift migration 17 handles earlier unsent-media schemas at `app/lib/core/storage/app_database.dart:639-658`. Disk, SQLite memory and the Dart fallback are tried in sequence at `app/lib/core/storage/cache_database_open.dart:72-100`. See Module 1 S1–S2 for account ownership. This review isolates behavior when no SQLite engine is usable.

## 4.1 · P1 · Release fallback can report success for an unsupported write

`app/lib/core/storage/session_memory_executor.dart:88-100` converts an unsupported statement to null when assertions are disabled. `app/lib/core/storage/session_memory_executor.dart:60-86` translates that to empty results, zero or completion and continues batches. A future Drift query outside the supported subset can look like an empty cache or successful save. No currently emitted unsupported production query was demonstrated.

**Recommended change** — Fail mutating operations with a typed storage error and roll back their batch. Distinguish unavailable storage from no rows. Preserve the user's input and offer retry or a clear session-only warning.

## 4.2 · P1 · A rejected statement can already have changed rows

`app/lib/core/storage/session_memory_executor.dart:197-201` executes before checking for trailing tokens at `app/lib/core/storage/session_memory_executor.dart:496-499`. The delete path at `app/lib/core/storage/session_memory_executor.dart:839-849` removes matched keys before that check. An unrecognized trailing clause can therefore lead to mutations even when the parser subsequently rejects the statement.

**Recommended change** — Validate the entire statement before applying operations or stage changes and commit only after full consumption. Compare row snapshots on errors, including outside explicit transactions.

## Platform and experience checks

Web without sqlite3.wasm exercises the fallback most directly. On Android and iOS simulate a failed disk open before the memory path. Check cold restart with queued photos, no network and storage restored. Show persistence status before users leave the editor. Measure memory use for nested savepoints because `app/lib/core/storage/session_memory_executor.dart:212-215` copies table maps.

## Ownership and decomposition

Split `app/lib/core/storage/session_memory_executor.dart:187-215` into `app/lib/core/storage/memory/engine.dart`, move grammar from `app/lib/core/storage/session_memory_executor.dart:441-519` to `app/lib/core/storage/memory/parser.dart` and keep Drift adaptation in session_memory_executor.dart. Keep migration fixtures for versions 14, 15 and 16.

## Regression coverage

`app/test/core/storage/session_memory_executor_test.dart:145-198` exercises rollback, owner changes and a debug rejection. Add release-mode parity tests for rejected trailing syntax, partial batches and zero-row results. Assert the same retained rows against SQLite and Dart after each operation.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
