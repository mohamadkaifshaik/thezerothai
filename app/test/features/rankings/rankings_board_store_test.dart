import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/rankings/data/rankings_board_store.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _ms(DateTime d) =>
    DateTime.fromMillisecondsSinceEpoch(d.millisecondsSinceEpoch);

LeaderboardData board({String geo = 'in.hyd', int scored = 4}) {
  final now = _ms(DateTime.now());
  return LeaderboardData(
    scope: RankingScope.district,
    geoCode: geo,
    regionLabel: 'Hyderabad',
    window: RankingWindow.week,
    category: RankingCategory.all,
    updatedAt: now,
    nextRefreshAt: now.add(const Duration(hours: 5)),
    scoredCreators: scored,
    minCreators: 3,
    entries: [
      LeaderboardEntry(
        rank: 1,
        previousRank: 3,
        userId: 'u1',
        handle: 'a',
        displayName: 'A',
        avatarUrl: 'https://x/a.png',
        verified: true,
        subscriptionVerified: true,
        primaryStrength: 'Video Creator',
        totalPoints: 120,
        breakdown: const ScoreBreakdown(videosPoints: 100, totalPoints: 120),
        activePlan: ActivePlanPreview(
          beaconId: 'b1',
          title: 'Run',
          venue: 'Park',
          startAt: now.add(const Duration(hours: 2)),
        ),
      ),
    ],
    viewerRank: ViewerRank(
      optedIn: true,
      rank: 1,
      totalPoints: 120,
      geoCode: geo,
      regionLabel: 'Hyderabad',
      geoCooldownUntil: now.add(const Duration(days: 30)),
      graceUntil: now.add(const Duration(hours: 24)),
    ),
  );
}

void main() {
  late AppDatabase db;
  late DatabaseRankingsBoardStore store;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = DatabaseRankingsBoardStore(db);
  });
  tearDown(() => db.close());

  test('a board round-trips through JSON with every field', () async {
    final b = board();
    await store.write('u1', 'k', b);
    final got = (await store.read('u1', 'k'))!;
    expect(got.toJson(), b.toJson());
    expect(got.entries.single.activePlan?.title, 'Run');
    expect(got.viewerRank.graceUntil, b.viewerRank.graceUntil);
    expect(got.nextRefreshAt, b.nextRefreshAt);
    expect(got.scoredCreators, 4);
  });

  test('keeps the newest boards only', () async {
    for (var i = 0; i <= kRankingsBoardsMax; i++) {
      await store.write('u1', 'k$i', board());
    }
    expect(await store.read('u1', 'k0'), isNull);
    expect(await store.read('u1', 'k1'), isNotNull);
    // Re-writing an old key makes it the newest.
    await store.write('u1', 'k1', board());
    await store.write('u1', 'kx', board());
    expect(await store.read('u1', 'k1'), isNotNull);
    expect(await store.read('u1', 'k2'), isNull);
  });

  test('accounts do not share boards', () async {
    await store.write('u1', 'k', board());
    expect(await store.read('u2', 'k'), isNull);
  });

  test('sign-out (clearAll) wipes the boards', () async {
    await store.write('u1', 'k', board());
    await db.clearAll();
    expect(await store.read('u1', 'k'), isNull);
  });

  test('a write that started before sign-out is dropped', () async {
    final late = store.write('u1', 'k', board());
    db.sessionEpoch.end();
    await db.clearAll();
    await late;
    expect(await store.read('u1', 'k'), isNull);
  });

  test('a corrupt or foreign value reads as empty', () async {
    await db.writeSetting(DatabaseRankingsBoardStore.settingKey('u1'), 'nope');
    expect(await store.read('u1', 'k'), isNull);
    await db.writeSetting(
      DatabaseRankingsBoardStore.settingKey('u1'),
      '{"k":{"scope":"galaxy"}}',
    );
    expect(await store.read('u1', 'k'), isNull);
    await store.write('u1', 'k', board());
    expect(await store.read('u1', 'k'), isNotNull);
  });

  test('clear forgets every board of the account', () async {
    await store.write('u1', 'k', board());
    await store.clear('u1');
    expect(await store.read('u1', 'k'), isNull);
  });

  test('sparse and freshness helpers', () {
    final now = DateTime.now();
    final sparse = LeaderboardData(
      scope: RankingScope.district,
      geoCode: 'in.hyd',
      regionLabel: 'Hyderabad',
      window: RankingWindow.week,
      category: RankingCategory.all,
      entries: const [],
      viewerRank: const ViewerRank(),
      updatedAt: now,
      nextRefreshAt: now.add(const Duration(minutes: 1)),
      scoredCreators: 2,
      minCreators: 3,
    );
    expect(sparse.isSparse, isTrue);
    expect(sparse.isFreshAt(now), isTrue);
    expect(sparse.isFreshAt(now.subtract(const Duration(seconds: 1))), isFalse);
    expect(sparse.isFreshAt(sparse.nextRefreshAt!), isFalse);
    expect(sparse.isFreshAt(now.add(const Duration(minutes: 2))), isFalse);
    expect(board().isSparse, isFalse);
  });
}
