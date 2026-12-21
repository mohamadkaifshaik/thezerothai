import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/storage/session_memory_executor.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pure-Dart session cache behind `AppDatabase.keepingNothing`: the SQL
/// drift generates for the app's tables behaves as on sqlite. The stores'
/// own suites cover the merge rules; this pins the engine's edge cases.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(sessionMemoryExecutor()));
  tearDown(() => db.close());

  Future<List<String>> itemKeys(String feed) async => [
    for (final row
        in await (db.select(db.timelineItemEntries)
              ..where((t) => t.feedKey.equals(feed))
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get())
      row.itemKey,
  ];

  TimelineItemEntriesCompanion item(String feed, String key) =>
      TimelineItemEntriesCompanion.insert(
        feedKey: feed,
        itemKey: key,
        sortKey: key,
        payload: Value(Uint8List.fromList([1, 2, 3])),
      );

  group('statement atomicity against SQLite', () {
    late AppDatabase sqlite;

    Future<List<Map<String, dynamic>>> rows(AppDatabase store) async => [
      for (final row
          in await store.customSelect('SELECT * FROM drafts ORDER BY id').get())
        row.data,
    ];

    setUp(() async {
      // These instances use independent executors and share no storage.
      final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous,
      );
      sqlite = AppDatabase.forTesting(NativeDatabase.memory());
      for (final store in [sqlite, db]) {
        await store.customStatement(
          'CREATE TABLE drafts (id TEXT NOT NULL PRIMARY KEY, body TEXT NOT NULL)',
        );
        await store.customStatement(
          "INSERT INTO drafts VALUES ('a', 'first'), ('b', 'second')",
        );
      }
    });
    tearDown(() => sqlite.close());

    Future<void> unchangedAfter(
      Future<void> Function(AppDatabase) write,
    ) async {
      final before = await rows(sqlite);
      expect(await rows(db), before);
      for (final store in [sqlite, db]) {
        await expectLater(write(store), throwsA(anything));
        expect(await rows(store), before);
      }
    }

    for (final sql in [
      "DELETE FROM drafts WHERE id = 'b' TRAILING",
      "UPDATE drafts SET body = 'lost' TRAILING",
      "INSERT INTO drafts VALUES ('c', 'new') TRAILING",
      "REPLACE INTO drafts VALUES ('a', 'lost') TRAILING",
      "INSERT INTO drafts VALUES ('a', 'lost') ON CONFLICT(id) DO UPDATE SET body = excluded.body TRAILING",
      'DROP TABLE drafts TRAILING',
      "INSERT INTO drafts VALUES ('c', 'new'), ('b', 'duplicate')",
      "REPLACE INTO drafts VALUES ('a', 'lost'), ('c', NULL)",
      "UPDATE drafts SET id = 'same'",
      "INSERT INTO drafts VALUES ('a', 'lost'), ('b', 'other') ON CONFLICT(id) DO UPDATE SET id = 'same'",
    ]) {
      test('rejection preserves rows for $sql', () async {
        await unchangedAfter((store) => store.customStatement(sql));
      });
    }

    test('failed inserts do not consume implicit row IDs', () async {
      for (final store in [sqlite, db]) {
        await store.customStatement('CREATE TABLE notes (body TEXT NOT NULL)');
        final first = await store.customInsert(
          "INSERT INTO notes VALUES ('a')",
        );
        for (final sql in [
          "INSERT INTO notes VALUES ('b') TRAILING",
          "INSERT INTO notes VALUES ('b'), (NULL)",
        ]) {
          await expectLater(store.customInsert(sql), throwsA(anything));
        }
        final next = await store.customInsert("INSERT INTO notes VALUES ('c')");
        expect(next, first + 1);
      }
    });

    test('a rejected CREATE leaves the name available', () async {
      for (final store in [sqlite, db]) {
        await expectLater(
          store.customStatement('CREATE TABLE pending (id TEXT) TRAILING'),
          throwsA(anything),
        );
        await store.customStatement('CREATE TABLE pending (id TEXT)');
      }
    });

    test(
      'a rejected write preserves earlier work inside a savepoint',
      () async {
        for (final store in [sqlite, db]) {
          await store.transaction(() async {
            await store.customStatement(
              "UPDATE drafts SET body = 'outer' WHERE id = 'a'",
            );
            final outer = await rows(store);
            await expectLater(
              store.transaction(() async {
                await store.customStatement(
                  "UPDATE drafts SET body = 'inner' WHERE id = 'b'",
                );
                final inner = await rows(store);
                await expectLater(
                  store.customStatement('DELETE FROM drafts TRAILING'),
                  throwsA(anything),
                );
                expect(await rows(store), inner);
                throw StateError('roll back inner');
              }),
              throwsStateError,
            );
            expect(await rows(store), outer);
            await store.customStatement(
              "INSERT INTO drafts VALUES ('c', 'after')",
            );
          });
        }
        expect(await rows(db), await rows(sqlite));
      },
    );

    test('malformed transaction control leaves rollback available', () async {
      for (final store in [sqlite, db]) {
        final original = await rows(store);
        await store.customStatement('BEGIN');
        await store.customStatement("DELETE FROM drafts WHERE id = 'a'");
        await store.customStatement('SAVEPOINT nested');
        await store.customStatement('DELETE FROM drafts');
        for (final sql in [
          'ROLLBACK TO nested TRAILING',
          'RELEASE nested TRAILING',
          'COMMIT TRAILING',
        ]) {
          await expectLater(store.customStatement(sql), throwsA(anything));
          expect(await rows(store), isEmpty);
        }
        await store.customStatement('ROLLBACK TO nested');
        expect(await rows(store), hasLength(1));
        await store.customStatement('ROLLBACK');
        expect(await rows(store), original);
      }
    });

    test(
      'unsupported writes differ from a successful zero-row update',
      () async {
        final before = await rows(db);
        expect(
          await db.customUpdate(
            "UPDATE drafts SET body = 'x' WHERE id = 'missing'",
          ),
          0,
        );
        for (final write in [
          () => db.customUpdate(
            "UPDATE drafts SET body = 'private' RETURNING id",
          ),
          () => db.customInsert(
            "INSERT INTO drafts VALUES ('c', 'private') RETURNING id",
          ),
          () => db.customStatement(
            'DELETE FROM drafts WHERE body = ? RETURNING id',
            ['private'],
          ),
          () => db.customInsert(
            "INSERT OR FAIL INTO drafts VALUES ('c', 'private')",
          ),
        ]) {
          await expectLater(
            write(),
            throwsA(
              isA<UnsupportedCacheStatement>().having(
                (error) => error.toString(),
                'safe message',
                isNot(contains('private')),
              ),
            ),
          );
          expect(await rows(db), before);
        }
      },
    );

    test(
      'a caught batch failure leaves outer work and row IDs intact',
      () async {
        await db.transaction(() async {
          final id = await db.customInsert(
            "INSERT INTO drafts VALUES ('c', 'outside')",
          );
          final before = await rows(db);
          await expectLater(
            db.batch((batch) {
              batch.customStatement(
                "INSERT INTO drafts VALUES ('d', 'discard')",
              );
              batch.customStatement("UPDATE drafts SET body = 'discard'");
              batch.customStatement('CREATE TABLE scratch (id TEXT)');
              batch.customStatement('DELETE FROM drafts RETURNING id');
              batch.customStatement('DELETE FROM drafts');
            }),
            throwsA(isA<UnsupportedCacheStatement>()),
          );
          expect(await rows(db), before);
          await db.customStatement('CREATE TABLE scratch (id TEXT)');
          expect(
            await db.customInsert("INSERT INTO drafts VALUES ('d', 'after')"),
            id + 1,
          );
        });
        expect((await rows(db)).map((row) => row['body']), [
          'first',
          'second',
          'outside',
          'after',
        ]);
      },
    );

    test('a batch cannot commit its enclosing transaction', () async {
      final before = await rows(db);
      await expectLater(
        db.transaction(() async {
          await db.customStatement("DELETE FROM drafts WHERE id = 'a'");
          await expectLater(
            db.batch((batch) {
              batch.customStatement('DELETE FROM drafts');
              batch.customStatement('COMMIT');
            }),
            throwsA(isA<UnsupportedCacheStatement>()),
          );
          expect(await rows(db), hasLength(1));
          throw StateError('roll back outer');
        }),
        throwsStateError,
      );
      expect(await rows(db), before);
    });

    test('a rejected Drift batch rolls back the earlier statements', () async {
      await unchangedAfter(
        (store) => store.batch((batch) {
          batch.customStatement("UPDATE drafts SET body = 'lost'");
          batch.customStatement("DELETE FROM drafts WHERE id = 'a' TRAILING");
          batch.customStatement("INSERT INTO drafts VALUES ('c', 'later')");
        }),
      );
    });

    test('repeated keys see prior staged writes and key moves', () async {
      for (final store in [sqlite, db]) {
        await store.customStatement(
          "INSERT INTO drafts VALUES ('a', 'x'), ('a', 'y') ON CONFLICT(id) DO UPDATE SET id = 'c'",
        );
      }
      expect(await rows(db), await rows(sqlite));
    });
  });

  test('the tables are created with their defaults', () async {
    // drift stores a DateTime as whole seconds.
    final now = DateTime.now();
    final at = now.subtract(
      Duration(microseconds: now.microsecond, milliseconds: now.millisecond),
    );
    await db.upsertProfile(
      ProfileCacheEntriesCompanion.insert(
        userId: 'u1',
        handle: 'h1',
        displayName: 'N',
        cachedAt: at,
      ),
      epoch: db.sessionEpoch.value,
    );

    final row = (await db.profileByUserId('u1'))!;
    expect(row.bio, '');
    expect(row.isPrivate, isFalse);
    expect(row.followersCount, 0);
    expect(row.cachedAt, at);
  });

  test('an upsert changes only the columns it names', () async {
    await db.into(db.timelineItemEntries).insert(item('home', '2'));
    await (db.update(db.timelineItemEntries)
          ..where((t) => t.itemKey.equals('2')))
        .write(const TimelineItemEntriesCompanion(pageToken: Value('p1')));

    await db
        .into(db.timelineItemEntries)
        .insertOnConflictUpdate(item('home', '2'));

    final row = await (db.select(
      db.timelineItemEntries,
    )..where((t) => t.itemKey.equals('2'))).getSingle();
    expect(row.pageToken, 'p1');
    expect(row.payload, [1, 2, 3]);
  });

  test('a plain insert of an existing key fails, as on sqlite', () async {
    await db.into(db.timelineItemEntries).insert(item('home', '1'));
    await expectLater(
      db.into(db.timelineItemEntries).insert(item('home', '1')),
      throwsA(anything),
    );
  });

  test('where, order by, limit, in, like and count', () async {
    for (final key in ['1', '3', '2']) {
      await db.into(db.timelineItemEntries).insert(item('home', key));
    }
    await db.into(db.timelineItemEntries).insert(item('other', '9'));
    await db
        .into(db.timelineItemEntries)
        .insert(
          TimelineItemEntriesCompanion.insert(
            feedKey: 'home',
            itemKey: 'gap:0',
            sortKey: '0',
            gapToken: const Value('g'),
          ),
        );

    expect(await itemKeys('home'), ['3', '2', '1', 'gap:0']);
    final newest =
        await (db.select(db.timelineItemEntries)
              ..where((t) => t.payload.isNotNull() & t.feedKey.equals('home'))
              ..orderBy([(t) => OrderingTerm.asc(t.sortKey)])
              ..limit(1))
            .getSingle();
    expect(newest.itemKey, '1');

    await (db.delete(db.timelineItemEntries)
          ..where((t) => t.feedKey.equals('home') & t.itemKey.isIn(['1', '3'])))
        .go();
    expect(await itemKeys('home'), ['2', 'gap:0']);

    final count = db.timelineItemEntries.itemKey.count();
    final total =
        await (db.selectOnly(db.timelineItemEntries)
              ..addColumns([count])
              ..where(db.timelineItemEntries.sortKey.isSmallerThanValue('3')))
            .map((r) => r.read(count))
            .getSingle();
    expect(total, 2);

    await db.writeSetting('account:x', '1');
    await db.writeSetting('device', '1');
    await (db.delete(
      db.appSettingEntries,
    )..where((t) => t.settingKey.like('account:%'))).go();
    expect(await db.readSetting('account:x'), isNull);
    expect(await db.readSetting('device'), '1');
  });

  test('update and delete report the rows they changed', () async {
    await db.into(db.timelineItemEntries).insert(item('home', '1'));
    await db.into(db.timelineItemEntries).insert(item('home', '2'));

    final updated =
        await (db.update(db.timelineItemEntries)
              ..where((t) => t.itemKey.equals('1')))
            .write(const TimelineItemEntriesCompanion(pageToken: Value('p')));
    final none =
        await (db.update(db.timelineItemEntries)
              ..where((t) => t.itemKey.equals('nope')))
            .write(const TimelineItemEntriesCompanion(pageToken: Value('p')));
    final deleted = await db.delete(db.timelineItemEntries).go();

    expect([updated, none, deleted], [1, 0, 2]);
  });

  test('a failed transaction is rolled back', () async {
    await db.into(db.timelineItemEntries).insert(item('home', '1'));

    await expectLater(
      db.transaction(() async {
        await db.delete(db.timelineItemEntries).go();
        await db.into(db.timelineItemEntries).insert(item('home', '2'));
        throw StateError('boom');
      }),
      throwsStateError,
    );

    expect(await itemKeys('home'), ['1']);
  });

  test('a failed nested transaction rolls back only its own work', () async {
    await db.transaction(() async {
      await db.into(db.timelineItemEntries).insert(item('home', '1'));
      try {
        await db.transaction(() async {
          await db.into(db.timelineItemEntries).insert(item('home', '2'));
          throw StateError('inner');
        });
      } on StateError {
        // The outer transaction goes on.
      }
      await db.into(db.timelineItemEntries).insert(item('home', '3'));
    });

    expect(await itemKeys('home'), ['3', '1']);
  });

  test('an account switch empties every account table', () async {
    await db.claimCacheFor('a');
    await db.into(db.timelineItemEntries).insert(item('home', '1'));
    await db.writeSetting('appearance', 'dark');

    expect(await db.claimCacheFor('b'), isTrue);

    expect(await itemKeys('home'), isEmpty);
    expect(await db.readSetting(kCacheOwnerKey), 'b');
    expect(await db.readSetting('appearance'), 'dark', reason: 'device');
  });

  test('an unsupported query cannot be mistaken for an empty result', () async {
    await expectLater(
      db
          .customSelect(
            'SELECT * FROM timeline_item_entries a '
            'JOIN timeline_state_entries b ON a.feed_key = b.feed_key',
          )
          .get(),
      throwsA(isA<UnsupportedCacheStatement>()),
    );
  });
}
