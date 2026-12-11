import 'package:flutter/foundation.dart';

enum RankingScope {
  district('City'),
  state('State'),
  country('Country');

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
}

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
  });

  final RankingScope scope;
  final String geoCode;
  final String regionLabel;
  final RankingWindow window;
  final RankingCategory category;
  final List<LeaderboardEntry> entries;
  final ViewerRank viewerRank;
  final DateTime updatedAt;
}
