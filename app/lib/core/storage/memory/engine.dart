part of '../session_memory_executor.dart';

/// A statement or expression this engine does not understand.
class _Unsupported implements Exception {
  _Unsupported(this.what);

  final String what;

  @override
  String toString() => 'unsupported $what';
}

class _Result {
  _Result({
    this.columns = const [],
    this.rows = const [],
    this.changes = 0,
    this.lastInsertId = 0,
  });

  final List<String> columns;
  final List<List<Object?>> rows;
  final int changes;
  final int lastInsertId;
}

// --- storage ---------------------------------------------------------------

class _Table {
  _Table(this.name, this.columns, this.defaults, this.notNull, this.key);

  final String name;
  final List<String> columns;
  final List<Object?> defaults;
  final List<bool> notNull;

  /// Column indexes of the primary key; empty = keyed by an implicit rowid.
  final List<int> key;

  /// Rows by primary key, in insertion order. A row list is never changed in
  /// place (an update stores a new list), so a snapshot can share them.
  LinkedHashMap<Object, List<Object?>> rows = LinkedHashMap();

  int column(String name) {
    final index = columns.indexOf(name);
    if (index < 0) throw StateError('no such column: $name in ${this.name}');
    return index;
  }

  Object keyOf(List<Object?> row, int rowId) {
    if (key.isEmpty) return rowId;
    return key.map((i) => _keyPart(row[i])).join('\u0001');
  }
}

String _keyPart(Object? value) => switch (value) {
  null => 'n',
  final int v => 'i$v',
  final double v => 'd$v',
  final String v => 's$v',
  final Uint8List v => 'b${v.join(',')}',
  _ => 'o$value',
};

/// One statement's changes. Later rows in a multi-row write see earlier
/// ones, but a failed constraint or parse discards the entire set. Keep
/// single-row writes proportional to the change, even in a large table.
class _PendingRows {
  _PendingRows(this.table);

  final _Table table;
  final _removed = <Object>{};
  final _writes = <Object, List<Object?>>{};

  List<Object?>? operator [](Object key) =>
      _writes[key] ?? (_removed.contains(key) ? null : table.rows[key]);

  void operator []=(Object key, List<Object?> row) => _writes[key] = row;

  void remove(Object key) {
    _writes.remove(key);
    _removed.add(key);
  }

  void apply() {
    _removed.forEach(table.rows.remove);
    table.rows.addAll(_writes);
  }
}

class _Savepoint {
  _Savepoint(this.name, this.tables);

  final String? name;
  final Map<String, LinkedHashMap<Object, List<Object?>>> tables;
}

class _Engine {
  _Engine([this._parent]);

  // Drift can run a batch inside an existing transaction whose caller
  // catches the error. Stage the batch independently of that transaction.
  final _Engine? _parent;
  final Map<String, _Table> _tables = {};
  final List<_Savepoint> _savepoints = [];
  int _rowId = 0;

  void clear() {
    _tables.clear();
    _savepoints.clear();
  }

  _Result execute(String sql, List<Object?> args) {
    try {
      final parser = _Parser(_tokenize(sql), args.map(_bind).toList());
      final result = parser.statement(this);
      parser.end();
      parser.apply?.call();
      return result;
    } on _Unsupported {
      throw const UnsupportedCacheStatement();
    }
  }

  void executeBatch(BatchedStatements batch) {
    final staged = _Engine(this)
      .._tables.addAll(_tables)
      .._rowId = _rowId;
    for (final application in batch.arguments) {
      staged.execute(
        batch.statements[application.statementIndex],
        application.arguments,
      );
    }
    _tables
      ..clear()
      ..addAll(staged._tables);
    _rowId = staged._rowId;
  }

  _Table table(String name) {
    final table = _tables[name];
    if (table == null) throw StateError('no such table: $name');
    // Copy only tables touched by the batch. Rows are immutable once stored.
    if (identical(table, _parent?._tables[name])) {
      return _tables[name] = _Table(
        name,
        table.columns,
        table.defaults,
        table.notNull,
        table.key,
      )..rows = LinkedHashMap.of(table.rows);
    }
    return table;
  }

  // Transactions: a snapshot of every table's rows per open level.

  void begin(String? name) {
    _savepoints.add(
      _Savepoint(name, {
        for (final t in _tables.values) t.name: LinkedHashMap.of(t.rows),
      }),
    );
  }

  void commit() => _savepoints.clear();

  /// Drops the savepoint [name] (null = the whole transaction) and every one
  /// opened after it; with [restore] its snapshot is put back first.
  void release(String? name, {required bool restore}) {
    final index = name == null
        ? 0
        : _savepoints.lastIndexWhere((s) => s.name == name);
    if (index < 0 || index >= _savepoints.length) {
      if (name == null) return; // no transaction open: nothing to undo
      throw StateError('no such savepoint: $name');
    }
    if (restore) {
      final snapshot = _savepoints[index].tables;
      for (final t in _tables.values) {
        t.rows = LinkedHashMap.of(snapshot[t.name] ?? const {});
      }
    }
    _savepoints.removeRange(index, _savepoints.length);
  }
}

void _checkNotNull(_Table table, List<Object?> row) {
  for (var i = 0; i < row.length; i++) {
    if (row[i] == null && table.notNull[i]) {
      throw StateError(
        'NOT NULL constraint failed: ${table.name}.${table.columns[i]}',
      );
    }
  }
}

/// Puts [row] back after an update; a changed key moves the row.
void _store(_PendingRows pending, Object oldKey, List<Object?> row, int rowId) {
  final table = pending.table;
  _checkNotNull(table, row);
  final key = table.key.isEmpty ? oldKey : table.keyOf(row, rowId);
  if (key == oldKey) {
    pending[key] = row;
    return;
  }
  if (pending[key] != null) {
    throw StateError('UNIQUE constraint failed: ${table.name}');
  }
  pending.remove(oldKey);
  pending[key] = row;
}

/// No mutations reach the tables until the parser accepts the entire statement.
typedef _RowMutation = ({void Function() commit, _Result result});

_RowMutation _insertRows(
  _Engine engine,
  _Table table,
  List<List<Object?>> valueRows,
  List<int> targets,
  String onConflict,
  List<(int, _Eval)> sets,
  _Eval? upsertWhere,
) {
  final pending = _PendingRows(table);
  var rowId = engine._rowId;
  var changes = 0;
  var lastId = 0;
  for (final values in valueRows) {
    final row = List<Object?>.of(table.defaults);
    for (var i = 0; i < targets.length; i++) {
      row[targets[i]] = values[i];
    }
    _checkNotNull(table, row);
    rowId++;
    final key = table.keyOf(row, rowId);
    final existing = pending[key];
    if (existing == null) {
      pending[key] = row;
      changes++;
      lastId = rowId;
      continue;
    }
    switch (onConflict) {
      case 'IGNORE':
        continue;
      case 'REPLACE':
        pending[key] = row;
        changes++;
        lastId = rowId;
      case 'UPDATE':
        final context = _Row(existing, row);
        if (upsertWhere != null && _truth(upsertWhere(context)) != true) {
          continue;
        }
        final updated = List<Object?>.of(existing);
        for (final (column, eval) in sets) {
          updated[column] = eval(context);
        }
        _store(pending, key, updated, rowId);
        changes++;
        lastId = rowId;
      default:
        throw StateError('UNIQUE constraint failed: ${table.name}');
    }
  }
  void commit() {
    pending.apply();
    engine._rowId = rowId;
  }

  return (
    commit: commit,
    result: _Result(changes: changes, lastInsertId: lastId),
  );
}

_RowMutation _updateRows(_Table table, List<(int, _Eval)> sets, _Eval? where) {
  final matched = [
    for (final entry in table.rows.entries)
      if (where == null || _truth(where(_Row(entry.value))) == true) entry,
  ];
  final pending = _PendingRows(table);
  for (final entry in matched) {
    final context = _Row(entry.value);
    final updated = List<Object?>.of(entry.value);
    for (final (column, eval) in sets) {
      updated[column] = eval(context);
    }
    _store(pending, entry.key, updated, 0);
  }
  final commit = pending.apply;
  return (commit: commit, result: _Result(changes: matched.length));
}

_RowMutation _deleteRows(_Table table, _Eval? where) {
  final keys = [
    for (final entry in table.rows.entries)
      if (where == null || _truth(where(_Row(entry.value))) == true) entry.key,
  ];
  void commit() => keys.forEach(table.rows.remove);
  return (commit: commit, result: _Result(changes: keys.length));
}
