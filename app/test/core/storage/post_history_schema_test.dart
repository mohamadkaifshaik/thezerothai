import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/engagement/data/post_history_repository.dart';
import 'package:dzeroth/features/engagement/domain/bookmark_history_feature_flag.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/legacy_profile_cache.dart';

void main() {
  test('migrates a v13 database forward, keeping rows and adding post '
      'history', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''
          CREATE TABLE app_setting_entries (
            setting_key TEXT NOT NULL, setting_value TEXT NOT NULL,
            PRIMARY KEY (setting_key)
          )''');
        raw.execute("INSERT INTO app_setting_entries VALUES ('theme', 'dark')");
        raw.execute(kLegacyDraftsTableSql);
        raw.execute('PRAGMA user_version = 13');
      },
    );
    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    expect(await db.readSetting('theme'), 'dark');
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 18);

    final repo = PostHistoryRepository(db);
    await repo.recordOpen(uid: 'u1', postId: 'p1');
    expect(
      [for (final row in await repo.recentOpens('u1')) row.postId],
      ['p1'],
    );
  });

  group('PostHistoryRepository', () {
    late AppDatabase db;
    late int tick;
    late PostHistoryRepository repo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      tick = 0;
      repo = PostHistoryRepository(
        db,
        clock: () => DateTime.utc(2026, 11, 1).add(Duration(seconds: tick++)),
      );
    });

    tearDown(() async => db.close());

    test('newest first, and a re-open moves the post to the top', () async {
      await repo.recordOpen(uid: 'u1', postId: 'a');
      await repo.recordOpen(uid: 'u1', postId: 'b');
      await repo.recordOpen(uid: 'u1', postId: 'a');
      expect(
        [for (final row in await repo.recentOpens('u1')) row.postId],
        ['a', 'b'],
      );
    });

    test(
      'keeps at most kBookmarkHistoryCap rows, dropping the oldest',
      () async {
        for (var i = 0; i <= kBookmarkHistoryCap; i++) {
          await repo.recordOpen(uid: 'u1', postId: 'p$i');
        }
        final ids = [
          for (final row in await repo.recentOpens('u1')) row.postId,
        ];
        expect(ids.length, kBookmarkHistoryCap);
        expect(ids.first, 'p$kBookmarkHistoryCap');
        expect(ids, isNot(contains('p0')));
      },
    );

    test('each uid sees only its own rows', () async {
      await repo.recordOpen(uid: 'u1', postId: 'a');
      await repo.recordOpen(uid: 'u2', postId: 'b');
      expect(
        [for (final row in await repo.recentOpens('u1')) row.postId],
        ['a'],
      );
      expect(
        [for (final row in await repo.recentOpens('u2')) row.postId],
        ['b'],
      );
    });

    test('an open from an ended session writes nothing', () async {
      final stale = db.sessionEpoch.value;
      db.sessionEpoch.end();
      await repo.recordOpen(uid: 'u1', postId: 'a', epoch: stale);
      expect([
        for (final row in await repo.recentOpens('u1')) row.postId,
      ], isEmpty);
    });

    test(
      'remove drops one post; clear drops one uid; clearSession drops all',
      () async {
        await repo.recordOpen(uid: 'u1', postId: 'a');
        await repo.recordOpen(uid: 'u1', postId: 'b');
        await repo.recordOpen(uid: 'u2', postId: 'c');

        await repo.remove(uid: 'u1', postId: 'a');
        expect(
          [for (final row in await repo.recentOpens('u1')) row.postId],
          ['b'],
        );

        await repo.clear('u1');
        expect([
          for (final row in await repo.recentOpens('u1')) row.postId,
        ], isEmpty);
        expect(
          [for (final row in await repo.recentOpens('u2')) row.postId],
          ['c'],
        );

        await repo.clearSession();
        expect([
          for (final row in await repo.recentOpens('u2')) row.postId,
        ], isEmpty);
      },
    );

    test('AppDatabase.clearAll wipes the history', () async {
      await repo.recordOpen(uid: 'u1', postId: 'a');
      await db.clearAll();
      expect([
        for (final row in await repo.recentOpens('u1')) row.postId,
      ], isEmpty);
    });
  });

  test('the in-memory web fallback keeps the history rules too', () async {
    final db = AppDatabase.keepingNothing();
    addTearDown(db.close);
    var tick = 0;
    final repo = PostHistoryRepository(
      db,
      clock: () => DateTime.utc(2026, 11, 1).add(Duration(seconds: tick++)),
    );
    await repo.recordOpen(uid: 'u1', postId: 'a');
    await repo.recordOpen(uid: 'u1', postId: 'b');
    await repo.recordOpen(uid: 'u1', postId: 'a');
    expect(
      [for (final row in await repo.recentOpens('u1')) row.postId],
      ['a', 'b'],
    );
    await repo.clear('u1');
    expect([
      for (final row in await repo.recentOpens('u1')) row.postId,
    ], isEmpty);
  });
}
