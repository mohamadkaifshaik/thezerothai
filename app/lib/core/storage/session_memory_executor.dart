import 'dart:collection';
import 'dart:typed_data';

import 'package:drift/backends.dart';
part 'memory/parser.dart';
part 'memory/engine.dart';

/// The session cache cannot execute this SQL. Keep SQL text, literal values
/// and bound arguments out of error reports.
final class UnsupportedCacheStatement implements Exception {
  const UnsupportedCacheStatement();

  @override
  String toString() => 'Unsupported statement in the session cache';
}

/// A drift executor that keeps the cache's rows in Dart memory for as long as
/// the app runs, with no sqlite behind it. Pure Dart, so it needs neither
/// sqlite3 (native) nor `sqlite3.wasm` (web).
///
/// Start-up's last resort (see `openCacheDatabase`): when neither the on-disk
/// nor the in-memory sqlite database can be used, the app runs on this one, so
/// a feed, the notifications and the messages show what the server returned.
/// Nothing outlives the page or process. Memory is bounded by the same
/// retention rules as the normal cache, since the same stores run on it
/// (`kTimelineRetention`, `kMessagesPerConversation`, the notification prune),
/// and an account switch empties it the same way (`AppDatabase.claimCacheFor`
/// and `clearAll` delete every account row).
///
/// It understands the subset of SQL drift generates for this app's tables:
/// `CREATE TABLE`, `SELECT` (`*` or `COUNT`) with `WHERE`, `ORDER BY` and
/// `LIMIT`, `INSERT` with `ON CONFLICT ... DO UPDATE`, `UPDATE`, `DELETE`, and
/// transactions with savepoints (rolled back from snapshots). `WHERE` takes
/// `AND`, `OR`, `NOT`, comparisons, `LIKE`, `IN` and `IS [NOT] NULL`. A
/// statement outside that subset throws [UnsupportedCacheStatement] in every
/// build. Only a successful statement can return an empty result or zero.
QueryExecutor sessionMemoryExecutor() => DelegatedDatabase(_SessionMemory());

class _SessionMemory extends DatabaseDelegate {
  final _Engine _engine = _Engine();
  final _MemoryVersion _version = _MemoryVersion();
  bool _open = false;

  // A version kept in memory: 0 on the first open, so drift runs `onCreate`
  // and the tables are created.
  @override
  DbVersionDelegate get versionDelegate => _version;

  @override
  TransactionDelegate get transactionDelegate => const NoTransactionDelegate();

  @override
  bool get isOpen => _open;

  @override
  Future<void> open(QueryExecutorUser db) async {
    _open = true;
  }

  @override
  Future<void> close() async {
    _open = false;
    _engine.clear();
    _version.reset();
  }

  @override
  Future<QueryResult> runSelect(String statement, List<Object?> args) async {
    final result = _engine.execute(statement, args);
    return QueryResult(result.columns, result.rows);
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) async =>
      _engine.execute(statement, args).lastInsertId;

  @override
  Future<int> runUpdate(String statement, List<Object?> args) async =>
      _engine.execute(statement, args).changes;

  @override
  Future<void> runCustom(String statement, List<Object?> args) async {
    _engine.execute(statement, args);
  }

  @override
  Future<void> runBatched(BatchedStatements statements) async {
    _engine.executeBatch(statements);
  }
}

class _MemoryVersion extends DynamicVersionDelegate {
  int _version = 0;

  void reset() => _version = 0;

  @override
  Future<int> get schemaVersion async => _version;

  @override
  Future<void> setSchemaVersion(int version) async {
    _version = version;
  }
}
