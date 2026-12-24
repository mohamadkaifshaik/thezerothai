import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:dzeroth/features/rankings/domain/ranking_models.dart';

/// A place on a board; someone without [prev] is new there.
LeaderboardEntry rankEntry(
  int rank,
  String handle, {
  int prev = 0,
  int points = 100,
  String? name,
}) => LeaderboardEntry(
  rank: rank,
  previousRank: prev,
  userId: 'u-$handle',
  handle: handle,
  displayName: name ?? 'Creator $handle',
  avatarUrl: '',
  totalPoints: points,
);

/// A scriptable [RankingsRepository]: [error] fails every read.
class FakeRankingsRepository implements RankingsRepository {
  final List<String> geoCodes = [];
  final List<RankingScope> scopes = [];
  final List<RankingWindow> windows = [];
  final List<RankingCategory> categories = [];

  /// The person and period of every [getCreatorRank].
  final List<(String, RankingWindow)> ranksAsked = [];
  Completer<ViewerRank>? save;
  AppException? error;
  DateTime? nextRefreshAt;

  /// When the board was made; now when null.
  DateTime? updatedAt;
  int scored = 5;
  String? joined;
  ViewerRank viewer = const ViewerRank(
    optedIn: true,
    rank: 2,
    geoCode: 'in.hyd',
    regionLabel: 'Hyderabad',
  );
  List<LeaderboardEntry> entries = [
    rankEntry(1, 'a', prev: 4, points: 300),
    rankEntry(2, 'b', prev: 2, points: 200),
    rankEntry(2, 'c', prev: 1, points: 200),
    rankEntry(4, 'd', points: 50),
  ];

  CreatorRank Function(String userId, RankingWindow window)? creator;

  @override
  Future<LeaderboardData> getLeaderboard({
    required RankingScope scope,
    required RankingWindow window,
    required RankingCategory category,
    String geoCode = '',
  }) async {
    geoCodes.add(geoCode);
    scopes.add(scope);
    windows.add(window);
    categories.add(category);
    if (error != null) throw error!;
    final geo = geoCode.isNotEmpty
        ? geoCode
        : switch (scope) {
            RankingScope.city => 'in.hyd',
            RankingScope.state => 'IN-TG',
            RankingScope.country => 'IN',
            RankingScope.global => 'GLOBAL',
          };
    return LeaderboardData(
      scope: scope,
      geoCode: geo,
      regionLabel: switch (geo) {
        'in.blr' => 'Bengaluru',
        'IN-KA' => 'Karnataka',
        _ => 'Hyderabad',
      },
      window: window,
      category: category,
      entries: scored < 3 ? const [] : entries,
      viewerRank: viewer,
      updatedAt: updatedAt ?? DateTime.now(),
      nextRefreshAt: nextRefreshAt,
      scoredCreators: scored,
      minCreators: 3,
    );
  }

  @override
  Future<CreatorRank> getCreatorRank({
    required String userId,
    required RankingWindow window,
  }) async {
    ranksAsked.add((userId, window));
    if (error != null) throw error!;
    return creator!(userId, window);
  }

  @override
  Future<ViewerRank> setRankingRegion({required String areaId}) async {
    joined = areaId;
    if (save case final save?) return save.future;
    return viewer = ViewerRank(
      optedIn: true,
      geoCode: areaId,
      regionLabel: 'Hyderabad',
    );
  }

  @override
  Future<ViewerRank> clearRankingRegion() async => viewer = const ViewerRank();

  @override
  Future<bool> recordContentSignal({
    required String postId,
    required bool isVideoWatch,
  }) async => true;
}
