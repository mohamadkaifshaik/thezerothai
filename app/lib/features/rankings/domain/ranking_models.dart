import 'package:flutter/foundation.dart';

enum RankingScope {
  district('City'),
  state('State'),
  country('Country'),
  global('Global');

  const RankingScope(this.label);
  final String label;
}

enum RankingWindow {
  week('Week'),
  month('Month');

  const RankingWindow(this.label);
  final String label;
}

enum RankingCategory {
  all('All'),
  plans('Plans'),
  videos('Videos'),
  articles('Articles'),
  posts('Posts');

  const RankingCategory(this.label);
  final String label;
}

@immutable
class ScoreBreakdown {
  const ScoreBreakdown({
    this.plansPoints = 0,
    this.videosPoints = 0,
    this.articlesPoints = 0,
    this.postsPoints = 0,
    this.totalPoints = 0,
  });

  final int plansPoints;
  final int videosPoints;
  final int articlesPoints;
  final int postsPoints;
  final int totalPoints;

  Map<String, Object?> toJson() => {
    'plans': plansPoints,
    'videos': videosPoints,
    'articles': articlesPoints,
    'posts': postsPoints,
    'total': totalPoints,
  };

  static ScoreBreakdown fromJson(Map<String, Object?> j) => ScoreBreakdown(
    plansPoints: _int(j['plans']),
    videosPoints: _int(j['videos']),
    articlesPoints: _int(j['articles']),
    postsPoints: _int(j['posts']),
    totalPoints: _int(j['total']),
  );
}

@immutable
class ActivePlanPreview {
  const ActivePlanPreview({
    required this.beaconId,
    required this.title,
    required this.venue,
    required this.startAt,
  });

  final String beaconId;
  final String title;
  final String venue;
  final DateTime startAt;

  Map<String, Object?> toJson() => {
    'id': beaconId,
    'title': title,
    'venue': venue,
    'start': startAt.millisecondsSinceEpoch,
  };

  static ActivePlanPreview fromJson(Map<String, Object?> j) =>
      ActivePlanPreview(
        beaconId: _str(j['id']),
        title: _str(j['title']),
        venue: _str(j['venue']),
        startAt: _date(j['start']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
}

enum RankTrend { up, down, flat }

@immutable
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.previousRank,
    required this.userId,
    required this.handle,
    required this.displayName,
    required this.avatarUrl,
    required this.verified,
    required this.subscriptionVerified,
    required this.primaryStrength,
    required this.totalPoints,
    required this.breakdown,
    this.activePlan,
  });

  final int rank;
  final int previousRank;
  final String userId;
  final String handle;
  final String displayName;
  final String avatarUrl;
  final bool verified;
  final bool subscriptionVerified;
  final String primaryStrength;
  final int totalPoints;
  final ScoreBreakdown breakdown;
  final ActivePlanPreview? activePlan;

  RankTrend get trend {
    if (previousRank <= 0 || previousRank == rank) return RankTrend.flat;
    return rank < previousRank ? RankTrend.up : RankTrend.down;
  }

  /// Places moved since the last refresh: positive is up, negative is down,
  /// 0 for no change or a new entry (no previous rank).
  int get movement => previousRank <= 0 ? 0 : previousRank - rank;

  /// Whether this entry was not on the board at the last refresh.
  bool get isNew => previousRank <= 0;

  Map<String, Object?> toJson() => {
    'rank': rank,
    'prev': previousRank,
    'uid': userId,
    'handle': handle,
    'name': displayName,
    'avatar': avatarUrl,
    'verified': verified,
    'subVerified': subscriptionVerified,
    'strength': primaryStrength,
    'points': totalPoints,
    'breakdown': breakdown.toJson(),
    if (activePlan != null) 'plan': activePlan!.toJson(),
  };

  static LeaderboardEntry fromJson(Map<String, Object?> j) => LeaderboardEntry(
    rank: _int(j['rank']),
    previousRank: _int(j['prev']),
    userId: _str(j['uid']),
    handle: _str(j['handle']),
    displayName: _str(j['name']),
    avatarUrl: _str(j['avatar']),
    verified: j['verified'] == true,
    subscriptionVerified: j['subVerified'] == true,
    primaryStrength: _str(j['strength']),
    totalPoints: _int(j['points']),
    breakdown: ScoreBreakdown.fromJson(_map(j['breakdown'])),
    activePlan: j['plan'] is Map
        ? ActivePlanPreview.fromJson(_map(j['plan']))
        : null,
  );
}

/// Whether [entry] shares its rank with another entry of [entries]
/// (competition ranking: two creators level on points and tie-breaks share
/// a place, and the next place is skipped).
bool isTiedIn(List<LeaderboardEntry> entries, LeaderboardEntry entry) {
  var n = 0;
  for (final e in entries) {
    if (e.rank == entry.rank && ++n > 1) return true;
  }
  return false;
}

int _int(Object? v) => v is int ? v : (v is num ? v.toInt() : 0);
String _str(Object? v) => v is String ? v : '';
Map<String, Object?> _map(Object? v) =>
    v is Map ? v.cast<String, Object?>() : const {};
DateTime? _date(Object? v) =>
    v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;

@immutable
class ViewerRank {
  const ViewerRank({
    this.optedIn = false,
    this.rank = 0,
    this.totalPoints = 0,
    this.pointsToTop10 = 0,
    this.geoCode = '',
    this.regionLabel = '',
    this.suggestedCityId = '',
    this.suggestedCityName = '',
    this.geoCooldownUntil,
    this.graceUntil,
    this.breakdown = const ScoreBreakdown(),
  });

  final bool optedIn;
  final int rank;
  final int totalPoints;
  final int pointsToTop10;
  final String geoCode;
  final String regionLabel;
  final String suggestedCityId;
  final String suggestedCityName;

  /// End of the 30-day region cooldown, also kept after leaving.
  final DateTime? geoCooldownUntil;

  /// End of the 24-hour window for one free city correction after a change.
  final DateTime? graceUntil;
  final ScoreBreakdown breakdown;

  /// Whether a different city can be picked now.
  bool canChangeCity(DateTime now) =>
      (graceUntil != null && graceUntil!.isAfter(now)) ||
      geoCooldownUntil == null ||
      !geoCooldownUntil!.isAfter(now);

  Map<String, Object?> toJson() => {
    'optedIn': optedIn,
    'rank': rank,
    'points': totalPoints,
    'toTop10': pointsToTop10,
    'geo': geoCode,
    'region': regionLabel,
    'sugId': suggestedCityId,
    'sugName': suggestedCityName,
    if (geoCooldownUntil != null)
      'cooldown': geoCooldownUntil!.millisecondsSinceEpoch,
    if (graceUntil != null) 'grace': graceUntil!.millisecondsSinceEpoch,
    'breakdown': breakdown.toJson(),
  };

  static ViewerRank fromJson(Map<String, Object?> j) => ViewerRank(
    optedIn: j['optedIn'] == true,
    rank: _int(j['rank']),
    totalPoints: _int(j['points']),
    pointsToTop10: _int(j['toTop10']),
    geoCode: _str(j['geo']),
    regionLabel: _str(j['region']),
    suggestedCityId: _str(j['sugId']),
    suggestedCityName: _str(j['sugName']),
    geoCooldownUntil: _date(j['cooldown']),
    graceUntil: _date(j['grace']),
    breakdown: ScoreBreakdown.fromJson(_map(j['breakdown'])),
  );
}

@immutable
class LeaderboardData {
  const LeaderboardData({
    required this.scope,
    required this.geoCode,
    required this.regionLabel,
    required this.window,
    required this.category,
    required this.entries,
    required this.viewerRank,
    required this.updatedAt,
    this.snapshotId = '',
    this.scorePolicyVersion = 0,
    this.isStale = false,
    this.nextRefreshAt,
    this.scoredCreators = 0,
    this.minCreators = 0,
  });

  final RankingScope scope;
  final String geoCode;
  final String regionLabel;
  final RankingWindow window;
  final RankingCategory category;
  final List<LeaderboardEntry> entries;
  final ViewerRank viewerRank;
  final DateTime updatedAt;

  /// When the server expects the next daily refresh to be visible. Before
  /// then a cached board is as fresh as the server's.
  final String snapshotId;
  final int scorePolicyVersion;
  final bool isStale;
  final DateTime? nextRefreshAt;

  /// Creators of the region with points on this board, and how many it needs
  /// before it is published. Entries stay empty while [isSparse].
  final int scoredCreators;
  final int minCreators;

  /// The board exists but has too few creators to be shown yet.
  bool get isSparse =>
      entries.isEmpty && minCreators > 0 && scoredCreators < minCreators;

  /// Whether the board is still current at [now] (no newer refresh is due),
  /// so a cached copy does not need a network round trip.
  bool isFreshAt(DateTime now) =>
      !isStale &&
      !now.isBefore(updatedAt) &&
      nextRefreshAt != null &&
      now.isBefore(nextRefreshAt!);

  LeaderboardData copyWith({
    ViewerRank? viewerRank,
    List<LeaderboardEntry>? entries,
  }) => LeaderboardData(
    scope: scope,
    geoCode: geoCode,
    regionLabel: regionLabel,
    window: window,
    category: category,
    entries: entries ?? this.entries,
    viewerRank: viewerRank ?? this.viewerRank,
    updatedAt: updatedAt,
    nextRefreshAt: nextRefreshAt,
    scoredCreators: scoredCreators,
    minCreators: minCreators,
  );

  Map<String, Object?> toJson() => {
    'scope': scope.name,
    'geo': geoCode,
    'region': regionLabel,
    'window': window.name,
    'category': category.name,
    'entries': [for (final e in entries) e.toJson()],
    'viewer': viewerRank.toJson(),
    'updated': updatedAt.millisecondsSinceEpoch,
    if (nextRefreshAt != null) 'next': nextRefreshAt!.millisecondsSinceEpoch,
    'scored': scoredCreators,
    'min': minCreators,
  };

  /// Null when [j] is not a board this version can read.
  static LeaderboardData? fromJson(Map<String, Object?> j) {
    final scope = _byName(RankingScope.values, j['scope']);
    final window = _byName(RankingWindow.values, j['window']);
    final category = _byName(RankingCategory.values, j['category']);
    final updated = _date(j['updated']);
    final rawEntries = j['entries'];
    if (scope == null ||
        window == null ||
        category == null ||
        updated == null ||
        rawEntries is! List) {
      return null;
    }
    return LeaderboardData(
      scope: scope,
      geoCode: _str(j['geo']),
      regionLabel: _str(j['region']),
      window: window,
      category: category,
      entries: [
        for (final e in rawEntries)
          if (e is Map) LeaderboardEntry.fromJson(e.cast<String, Object?>()),
      ],
      viewerRank: ViewerRank.fromJson(_map(j['viewer'])),
      updatedAt: updated,
      nextRefreshAt: _date(j['next']),
      scoredCreators: _int(j['scored']),
      minCreators: _int(j['min']),
    );
  }
}

T? _byName<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}
