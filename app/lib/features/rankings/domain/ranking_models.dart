import 'package:flutter/foundation.dart';

enum RankingScope {
  city('City'),
  state('State'),
  country('India'),
  global('World');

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
    this.plansCount = 0,
    this.videosCount = 0,
    this.articlesCount = 0,
    this.postsCount = 0,
  });

  final int plansPoints;
  final int videosPoints;
  final int articlesPoints;
  final int postsPoints;
  final int totalPoints;

  /// How many check-ins or responses earned the points of each part; 0 with
  /// points while the server does not know them all.
  final int plansCount;
  final int videosCount;
  final int articlesCount;
  final int postsCount;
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
}

@immutable
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.previousRank,
    required this.userId,
    required this.handle,
    required this.displayName,
    required this.avatarUrl,
    required this.totalPoints,
  });

  final int rank;
  final int previousRank;
  final String userId;
  final String handle;
  final String displayName;
  final String avatarUrl;
  final int totalPoints;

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
    'points': totalPoints,
  };

  static LeaderboardEntry fromJson(Map<String, Object?> j) => LeaderboardEntry(
    rank: _int(j['rank']),
    previousRank: _int(j['prev']),
    userId: _str(j['uid']),
    handle: _str(j['handle']),
    displayName: _str(j['name']),
    avatarUrl: _str(j['avatar']),
    totalPoints: _int(j['points']),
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
    this.pointsToNext = 0,
    this.nextRank = 0,
    this.geoCode = '',
    this.regionLabel = '',
    this.suggestedCityId = '',
    this.suggestedCityName = '',
    this.geoCooldownUntil,
    this.graceUntil,
  });

  final bool optedIn;
  final int rank;
  final int totalPoints;

  /// How many points reach [nextRank], the place above; both 0 at the top.
  final int pointsToNext;
  final int nextRank;
  final String geoCode;
  final String regionLabel;
  final String suggestedCityId;
  final String suggestedCityName;

  /// End of the 30-day region cooldown, also kept after leaving.
  final DateTime? geoCooldownUntil;

  /// End of the 24-hour window for one free city correction after a change.
  final DateTime? graceUntil;

  /// Whether a different city can be picked now.
  bool canChangeCity(DateTime now) =>
      (graceUntil != null && graceUntil!.isAfter(now)) ||
      geoCooldownUntil == null ||
      !geoCooldownUntil!.isAfter(now);

  Map<String, Object?> toJson() => {
    'optedIn': optedIn,
    'rank': rank,
    'points': totalPoints,
    'toNext': pointsToNext,
    'next': nextRank,
    'geo': geoCode,
    'region': regionLabel,
    'sugId': suggestedCityId,
    'sugName': suggestedCityName,
    if (geoCooldownUntil != null)
      'cooldown': geoCooldownUntil!.millisecondsSinceEpoch,
    if (graceUntil != null) 'grace': graceUntil!.millisecondsSinceEpoch,
  };

  static ViewerRank fromJson(Map<String, Object?> j) => ViewerRank(
    optedIn: j['optedIn'] == true,
    rank: _int(j['rank']),
    totalPoints: _int(j['points']),
    pointsToNext: _int(j['toNext']),
    nextRank: _int(j['next']),
    geoCode: _str(j['geo']),
    regionLabel: _str(j['region']),
    suggestedCityId: _str(j['sugId']),
    suggestedCityName: _str(j['sugName']),
    geoCooldownUntil: _date(j['cooldown']),
    graceUntil: _date(j['grace']),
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

  final bool isStale;

  /// When the server expects the next daily refresh to be visible. Before
  /// then a cached board is as fresh as the server's.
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

/// One person's place: in their city, what earned it, and the weeks before.
@immutable
class CreatorRank {
  const CreatorRank({
    required this.userId,
    required this.handle,
    required this.displayName,
    required this.avatarUrl,
    required this.regionLabel,
    required this.rank,
    required this.breakdown,
    this.activePlan,
    this.weeks = const [],
  });

  final String userId;
  final String handle;
  final String displayName;
  final String avatarUrl;

  /// Their city; empty when they do not take part.
  final String regionLabel;

  /// 0 without a place yet.
  final int rank;
  final ScoreBreakdown breakdown;
  final ActivePlanPreview? activePlan;

  /// Oldest first; only for [RankingWindow.month].
  final List<WeekPlace> weeks;
}

/// The place on the board of a week, as noted on [monday].
typedef WeekPlace = ({DateTime monday, int rank});

/// The board a shared link names (`AppRouter.rankingsBoardPath`).
@immutable
class RankingsBoardLink {
  const RankingsBoardLink({
    required this.scope,
    required this.geoCode,
    required this.window,
    required this.category,
  });

  final RankingScope scope;
  final String geoCode;
  final RankingWindow window;
  final RankingCategory category;

  /// Null when a part is not one this app knows.
  static RankingsBoardLink? parse(Map<String, String> path) {
    final scope = _byName(RankingScope.values, path['scope']);
    final window = _byName(RankingWindow.values, path['window']);
    final category = _byName(RankingCategory.values, path['category']);
    final geo = path['geo'] ?? '';
    if (scope == null || window == null || category == null || geo.isEmpty) {
      return null;
    }
    return RankingsBoardLink(
      scope: scope,
      geoCode: geo,
      window: window,
      category: category,
    );
  }
}

/// The period a link names; the week for anything else.
RankingWindow rankingWindowOf(String? name) =>
    _byName(RankingWindow.values, name) ?? RankingWindow.week;
