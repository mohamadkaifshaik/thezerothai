import 'dart:convert';

import '../../../core/storage/app_database.dart';
import '../domain/ranking_models.dart';

/// Boards kept per account on this device.
const kRankingsBoardsMax = 12;

/// The last boards an account opened, kept on this device so the Rankings
/// screen paints at once (stale-while-revalidate) and works offline. Boards
/// change once a day, so most opens need no network round trip at all.
abstract interface class RankingsBoardStore {
  /// The cached board of [uid] under [key], or null.
  Future<LeaderboardData?> read(String uid, String key);

  /// Stores [data] under [key] as the newest board of [uid], dropping the
  /// oldest past [kRankingsBoardsMax].
  Future<void> write(String uid, String key, LeaderboardData data);

  /// Forgets every board of [uid] (after a region change, the viewer's own
  /// rank on each one is out of date).
  Future<void> clear(String uid);
}

/// Keeps the boards as one JSON object in `AppSettingEntries` under a per-uid
/// key that starts with [kAccountSettingPrefix]: sign-out wipes it, so the
/// next user on a shared device sees nothing of the last one. Writes are
/// guarded by the session epoch, so a load that finishes just after sign-out
/// cannot land after the wipe. The boards hold only public board data and
/// the viewer's own rank: never a location beyond the city name.
class DatabaseRankingsBoardStore implements RankingsBoardStore {
  DatabaseRankingsBoardStore(this._database);

  final AppDatabase _database;

  /// The `AppSettingEntries` key of [uid].
  static String settingKey(String uid) =>
      '${kAccountSettingPrefix}rankings_boards:$uid';

  @override
  Future<LeaderboardData?> read(String uid, String key) async {
    final raw = (await _load(uid))[key];
    return raw is Map ? LeaderboardData.fromJson(raw.cast()) : null;
  }

  @override
  Future<void> write(String uid, String key, LeaderboardData data) async {
    final epoch = _database.sessionEpoch.value;
    final boards = await _load(uid);
    // Re-insert so iteration order is oldest first, newest last.
    boards
      ..remove(key)
      ..[key] = data.toJson();
    while (boards.length > kRankingsBoardsMax) {
      boards.remove(boards.keys.first);
    }
    if (!_database.sessionEpoch.allows(epoch)) return;
    await _database.writeAccountSetting(
      settingKey(uid),
      jsonEncode(boards),
      epoch: epoch,
    );
  }

  @override
  Future<void> clear(String uid) => _database.deleteSetting(settingKey(uid));

  Future<Map<String, Object?>> _load(String uid) async {
    final raw = await _database.readSetting(settingKey(uid));
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, Object?>.of(decoded.cast()) : {};
    } on FormatException {
      return {};
    }
  }
}

/// An in-memory [RankingsBoardStore], for tests and for builds with no
/// database.
class MemoryRankingsBoardStore implements RankingsBoardStore {
  final Map<String, Map<String, LeaderboardData>> _boards = {};

  @override
  Future<LeaderboardData?> read(String uid, String key) async =>
      _boards[uid]?[key];

  @override
  Future<void> write(String uid, String key, LeaderboardData data) async {
    final m = _boards.putIfAbsent(uid, () => {});
    m
      ..remove(key)
      ..[key] = data;
    while (m.length > kRankingsBoardsMax) {
      m.remove(m.keys.first);
    }
  }

  @override
  Future<void> clear(String uid) async => _boards.remove(uid);
}
