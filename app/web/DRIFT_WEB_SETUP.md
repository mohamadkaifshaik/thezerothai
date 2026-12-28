# Drift on Flutter Web: the two checked-in files

`app/lib/core/storage/app_database.dart` opens the local cache with `driftDatabase()`. On web, drift loads two static
files from `app/web/`, and both are **checked in** because `pubspec.lock` does not update them:

- `drift_worker.js`: drift's web worker, **built from source** for the drift in `app/pubspec.lock` (now 2.36.0) with
  `make drift-worker`. Entry point: `app/tool/drift_worker.dart` (`WasmDatabase.workerMainForOpen()`), compiled by
  `dart compile js -O4 --no-source-maps` in the `app` package, so it uses the locked `drift` and `sqlite3` sources
  from the pub cache. Nothing is downloaded. Last built with Dart 3.14.0 (bundled with Flutter 3.50.0). Use the `dart` that ships with the pinned Flutter (first on `PATH`): another
  SDK builds a different file, and the version file records which one built it (Linux and Windows build the same one).
  The entry point only filters what the worker prints ("The `opfsLocks` file channel" below).
- `sqlite3.wasm`: the `sqlite3.wasm` release asset of sqlite3 3.9.4 (matches `sqlite3` in `app/pubspec.lock`). Its
  SHA-256 equals the hash the locked package pins for that release in `lib/src/hook/asset_hashes.dart`;
  `make drift-worker` checks this and fails on a mismatch.
- `drift_worker.version`: written by `make drift-worker`: the drift and sqlite3 versions built against, the Dart
  version, and the SHA-256 of both files (the worker's hashed with CRLF read as LF, since git may check it out with
  CRLF on Windows). It is copied into `build/web` and served publicly, which is harmless.

`app/test/guards/drift_worker_guard_test.dart` (part of `flutter test`) fails when the version file does not match
`pubspec.lock`, when either file's hash does not match the version file, or when the worker lacks the drift 2.35.1+
protocol field `client_lock`. Android and iOS do not use these files.

Why it matters: a worker older than the app's drift once ran in production (a 2.35.0 worker under drift 2.35.4).
With `sharedIndexedDb`, the storage Chrome uses on this site (it sends no cross-origin isolation headers), that
worker flushed writes made inside a transaction to IndexedDB only at the next write outside a transaction or a clean
close, so a reload, tab close or crash lost them (drift #3864, fixed in 2.35.1).

`firebase.json` lets browsers keep `sqlite3.wasm` for a day but not `drift_worker.js`, so after a release that changes both,
a returning browser can run the new worker with the old `sqlite3.wasm`. For 3.5.2 to 3.9.4 this was run in Chrome on
`sharedIndexedDb` and `opfsLocks`: that mix, the full upgrade and a rollback all opened the same database and kept its rows.
Check it again for the next change.

## Refresh when `drift` or `sqlite3` changes in `pubspec.lock`

Dependabot does not propose `sqlite3`: it is not in `pubspec.yaml`. Bump it by hand, with the packages it needs, for
example `flutter pub upgrade sqlite3 hooks record_use` (`flutter pub add sqlite3:<version> --dry-run` lists them).

1. `cd app && flutter pub get`, then from the repo root `make drift-worker`. Commit `app/web/drift_worker.js` and
   `app/web/drift_worker.version`.
2. If `sqlite3` changed, `make drift-worker` stops because `sqlite3.wasm` no longer matches the hash the new sqlite3
   pins. Replace it with the `sqlite3.wasm` asset of the release named by `releaseTag` in the locked package's
   `lib/src/hook/asset_hashes.dart` (`https://github.com/simolus3/sqlite3.dart/releases/download/<releaseTag>/sqlite3.wasm`),
   confirm its SHA-256 equals the pinned one, and run `make drift-worker` again.
3. Run the persistence test in Chrome, in both build modes, with a ChromeDriver of Chrome's major version listening on
   a free port (see `crypto/README.md`; pick your own `MLS_VECTORS_PORT`, the driver serves the MLS vectors there):

   ```
   cd app && MLS_VECTORS_PORT=8391 flutter drive --driver=test_driver/integration_test.dart \
     --target=integration_test/drift_persistence_test.dart -d web-server --browser-name=chrome \
     --driver-port=<chromedriver port> --headless --dart-define=MLS_VECTORS_PORT=8391
   # and the same with --wasm
   ```

   It writes a row inside a transaction and, with the database still open, reads drift's IndexedDB database
   directly to check the row is there. It forces `sharedIndexedDb`, and also reports which storage the production
   options pick (`build/integration_response_data.json`): `sharedIndexedDb` in the JS build; `opfsLocks` in the wasm
   build, because Flutter's web server sends cross-origin isolation headers there and the production site does not.

   `drift_worker_channel_test.dart` runs the same way, with `--wasm` only.

A missing or mismatched file fails when the database is first opened, not at build time; check the browser console
for a worker or wasm error after sign-in.

## The `opfsLocks` file channel

With `opfsLocks`, sqlite runs in one worker and its files in a second one (both are `drift_worker.js`), which hand each
other requests through a `SharedArrayBuffer`. Only a cross-origin isolated page gets this storage: the `--wasm` test runs
and `flutter run --wasm`, not the production site (`firebase.json` sends no `Cross-Origin-*` headers, so Chrome uses
`sharedIndexedDb` there).

**The failure (CI run 52138848891, 2026-12-27).** `vault_session_test` (wasm) failed at the first statement of its cache
with `SqliteException(1): SQL logic error` and passed on a re-run. The storage was `opfsLocks`, and no browser exception
was behind it. sqlite3 3.5.2 (`lib/src/wasm/vfs/async_opfs/sync_channel.dart`) called `Atomics.wait` once and took any
return for a value. A thread preempted between its store and its notify wakes the other side late, when that already waits
for the next value: the file worker then answers a request nobody made with code 1, or sqlite reads a missing response. The
CI log cannot say which of the two it was (the error was not printed then); looping the test under load gave the same
kinds of failure, with `RangeError ... -1` and a null check in `xUnlock` as the hidden errors.

**The fix.** sqlite3 3.9.2 re-checks the value after every wake-up (#1612 did the same in our worker until the bump to
3.9.4). `integration_test/drift_worker_channel_test.dart` sends such wake-ups on purpose, to both sides.

**Seeing the next one.** The worker is built with `sqlite3.wasm.worker.debug`, so an exception the file worker turns into a
bare code is printed to the browser console as `[drift worker] Caught <exception> while handling <operation>`, and
`flutter drive` prints those lines after the run (`test_driver/integration_test.dart`). They hold no database name, SQL,
key or row. `drift_worker_channel_test` causes one on purpose, so one such line (`xUnlock`) in its output is expected.
Not covered: `opfsShared` (not used by Chrome), where sqlite3's `_runVfs` drops the exception inside the package. With
`sharedIndexedDb` the file is in memory and a failed IndexedDB write already reaches the app as its own error.

**Decision: the app does not reopen the database when a statement fails like this.** The cause is fixed, production never
uses this channel, and the lasting damage was drift remembering a failed *open*, which the app already handles:
`openCacheDatabase` moves on to the in-memory cache when the first use fails and tries the disk again at the next launch
(`cache_database_open_test`), and the vault session stays `unavailable` until its retry on app resume. The integration
test uses `AppDatabase` without that chain, so all its later tests failed. A false error after the open fails that one
statement only. Swapping the database under a running session would need every holder of it, and the vault's markers, to
move at once, for a failure with no known cause left. Revisit if a `[drift worker]` line or a report from
`CacheDatabaseUnavailable` names a real storage exception in production.
