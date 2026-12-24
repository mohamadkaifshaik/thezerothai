import 'dart:math';

import '../../../core/network/api_client.dart';
import '../../../gen/dzeroth/rankings/v1/rankings.pb.dart' as pb;
import '../domain/ranking_models.dart';

/// Repository talking to `dzeroth.rankings.v1.RankingService`.
abstract class RankingsRepository {
  Future<LeaderboardData> getLeaderboard({
    required RankingScope scope,
    required RankingWindow window,
    required RankingCategory category,
    String geoCode = '',
  });

  /// [userId]'s place in their city and what earned it. Not found for anyone
  /// who does not take part, whom the viewer cannot see, or who is gone.
  Future<CreatorRank> getCreatorRank({
    required String userId,
    required RankingWindow window,
  });

  Future<ViewerRank> setRankingRegion({required String areaId});

  Future<ViewerRank> clearRankingRegion();

  Future<bool> recordContentSignal({
    required String postId,
    required bool isVideoWatch,
  });
}

class ApiRankingsRepository implements RankingsRepository {
  ApiRankingsRepository(this._api);

  final ApiClient _api;
  final Random _rng = Random.secure();

  String _idemKey(String prefix) {
    final buf = StringBuffer(prefix)..write('_');
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    for (var i = 0; i < 20; i++) {
      buf.write(chars[_rng.nextInt(chars.length)]);
    }
    return buf.toString();
  }

  @override
  Future<LeaderboardData> getLeaderboard({
    required RankingScope scope,
    required RankingWindow window,
    required RankingCategory category,
    String geoCode = '',
  }) => guardApiCall(() async {
    final resp = await _api.rankings.getLeaderboard(
      pb.GetLeaderboardRequest(
        scope: _toProtoScope(scope),
        geoCode: geoCode,
        window: _toProtoWindow(window),
        category: _toProtoCategory(category),
      ),
    );
    return LeaderboardData(
      scope: _fromProtoScope(resp.scope),
      geoCode: resp.geoCode,
      regionLabel: resp.regionLabel,
      window: _fromProtoWindow(resp.window),
      category: _fromProtoCategory(resp.category),
      entries: [for (final e in resp.entries) _fromProtoEntry(e)],
      viewerRank: _fromProtoViewerRank(resp.viewerRank),
      isStale: resp.isStale,
      updatedAt: resp.hasComputedAt()
          ? resp.computedAt.toDateTime(toLocal: true)
          : resp.hasUpdatedAt()
          ? resp.updatedAt.toDateTime(toLocal: true)
          : DateTime.now(),
      nextRefreshAt: resp.hasNextRefreshAt()
          ? resp.nextRefreshAt.toDateTime(toLocal: true)
          : null,
      scoredCreators: resp.scoredCreators,
      minCreators: resp.minCreators,
    );
  });

  @override
  Future<CreatorRank> getCreatorRank({
    required String userId,
    required RankingWindow window,
  }) => guardApiCall(() async {
    final resp = await _api.rankings.getCreatorBreakdown(
      pb.GetCreatorBreakdownRequest(
        creatorUserId: userId,
        window: _toProtoWindow(window),
      ),
    );
    final user = resp.user;
    return CreatorRank(
      userId: user.publicId.isNotEmpty ? user.publicId : user.userId,
      handle: user.handle,
      displayName: user.displayName.isNotEmpty ? user.displayName : user.handle,
      avatarUrl: user.avatarUrl,
      regionLabel: resp.regionLabel,
      rank: resp.rank,
      breakdown: _fromProtoBreakdown(resp.breakdown),
      activePlan: _fromProtoPlan(resp),
      weeks: [
        for (final w in resp.weeks)
          if (DateTime.tryParse(w.week) case final monday?)
            (monday: monday, rank: w.rank),
      ],
    );
  });

  @override
  Future<ViewerRank> setRankingRegion({required String areaId}) =>
      guardApiCall(() async {
        final resp = await _api.rankings.setRankingRegion(
          pb.SetRankingRegionRequest(
            areaId: areaId,
            idempotencyKey: _idemKey('rankreg'),
          ),
        );
        return _fromProtoViewerRank(resp.viewerRank);
      });

  @override
  Future<ViewerRank> clearRankingRegion() => guardApiCall(() async {
    final resp = await _api.rankings.clearRankingRegion(
      pb.ClearRankingRegionRequest(idempotencyKey: _idemKey('rankclr')),
    );
    return _fromProtoViewerRank(resp.viewerRank);
  });

  @override
  Future<bool> recordContentSignal({
    required String postId,
    required bool isVideoWatch,
  }) => guardApiCall(() async {
    final resp = await _api.rankings.recordContentSignal(
      pb.RecordContentSignalRequest(
        postId: postId,
        kind: isVideoWatch
            ? pb.ContentSignalKind.CONTENT_SIGNAL_KIND_VIDEO_WATCH_COMPLETE
            : pb.ContentSignalKind.CONTENT_SIGNAL_KIND_ARTICLE_READ_DWELL,
        idempotencyKey: _idemKey('ranksig'),
      ),
    );
    return resp.recorded;
  });

  static pb.RankingScope _toProtoScope(RankingScope s) => switch (s) {
    RankingScope.city => pb.RankingScope.RANKING_SCOPE_CITY,
    RankingScope.state => pb.RankingScope.RANKING_SCOPE_STATE,
    RankingScope.global => pb.RankingScope.RANKING_SCOPE_GLOBAL,
    RankingScope.country => pb.RankingScope.RANKING_SCOPE_COUNTRY,
  };

  static RankingScope _fromProtoScope(pb.RankingScope s) => switch (s) {
    pb.RankingScope.RANKING_SCOPE_STATE => RankingScope.state,
    pb.RankingScope.RANKING_SCOPE_GLOBAL => RankingScope.global,
    pb.RankingScope.RANKING_SCOPE_COUNTRY => RankingScope.country,
    _ => RankingScope.city,
  };

  static pb.RankingWindow _toProtoWindow(RankingWindow w) => switch (w) {
    RankingWindow.week => pb.RankingWindow.RANKING_WINDOW_WEEK,
    RankingWindow.month => pb.RankingWindow.RANKING_WINDOW_MONTH,
  };

  static RankingWindow _fromProtoWindow(pb.RankingWindow w) =>
      w == pb.RankingWindow.RANKING_WINDOW_MONTH
      ? RankingWindow.month
      : RankingWindow.week;

  static pb.RankingCategory _toProtoCategory(RankingCategory c) => switch (c) {
    RankingCategory.all => pb.RankingCategory.RANKING_CATEGORY_ALL,
    RankingCategory.plans => pb.RankingCategory.RANKING_CATEGORY_PLANS,
    RankingCategory.videos => pb.RankingCategory.RANKING_CATEGORY_VIDEOS,
    RankingCategory.articles => pb.RankingCategory.RANKING_CATEGORY_ARTICLES,
    RankingCategory.posts => pb.RankingCategory.RANKING_CATEGORY_POSTS,
  };

  static RankingCategory _fromProtoCategory(pb.RankingCategory c) =>
      switch (c) {
        pb.RankingCategory.RANKING_CATEGORY_PLANS => RankingCategory.plans,
        pb.RankingCategory.RANKING_CATEGORY_VIDEOS => RankingCategory.videos,
        pb.RankingCategory.RANKING_CATEGORY_ARTICLES =>
          RankingCategory.articles,
        pb.RankingCategory.RANKING_CATEGORY_POSTS => RankingCategory.posts,
        _ => RankingCategory.all,
      };

  static ScoreBreakdown _fromProtoBreakdown(pb.ScoreBreakdown b) =>
      ScoreBreakdown(
        plansPoints: b.plansPoints.toInt(),
        videosPoints: b.videosPoints.toInt(),
        articlesPoints: b.articlesPoints.toInt(),
        postsPoints: b.postsPoints.toInt(),
        totalPoints: b.totalPoints.toInt(),
        plansCount: b.plansCount.toInt(),
        videosCount: b.videosCount.toInt(),
        articlesCount: b.articlesCount.toInt(),
        postsCount: b.postsCount.toInt(),
      );

  static LeaderboardEntry _fromProtoEntry(pb.LeaderboardEntry e) =>
      LeaderboardEntry(
        rank: e.rank,
        previousRank: e.previousRank,
        userId: e.user.publicId.isNotEmpty ? e.user.publicId : e.user.userId,
        handle: e.user.handle,
        displayName: e.user.displayName.isNotEmpty
            ? e.user.displayName
            : e.user.handle,
        avatarUrl: e.user.avatarUrl,
        totalPoints: e.totalPoints.toInt(),
      );

  static ActivePlanPreview? _fromProtoPlan(
    pb.GetCreatorBreakdownResponse resp,
  ) {
    final plan = resp.activePlan;
    if (!resp.hasActivePlan() || plan.beaconId.isEmpty) return null;
    return ActivePlanPreview(
      beaconId: plan.beaconId,
      title: plan.title,
      venue: plan.venue,
      startAt: plan.startAt.toDateTime(toLocal: true),
    );
  }

  static ViewerRank _fromProtoViewerRank(pb.ViewerRank v) => ViewerRank(
    optedIn: v.optedIn,
    rank: v.rank,
    totalPoints: v.totalPoints.toInt(),
    pointsToNext: v.pointsToNext.toInt(),
    nextRank: v.nextRank,
    geoCode: v.geoCode,
    regionLabel: v.regionLabel,
    suggestedCityId: v.suggestedCityId,
    suggestedCityName: v.suggestedCityName,
    geoCooldownUntil: v.hasGeoCooldownUntil()
        ? v.geoCooldownUntil.toDateTime(toLocal: true)
        : null,
    graceUntil: v.hasGraceUntil()
        ? v.graceUntil.toDateTime(toLocal: true)
        : null,
  );
}
