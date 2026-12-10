import 'package:flutter/foundation.dart';

import '../../domain/ranking_models.dart';

enum RankingsStatus { initial, loading, ready, failed }

@immutable
class RankingsState {
  const RankingsState({
    this.status = RankingsStatus.initial,
    this.scope = RankingScope.district,
    this.window = RankingWindow.week,
    this.category = RankingCategory.all,
    this.data,
    this.selectedCreatorId,
    this.errorMessage,
    this.submittingRegion = false,
    this.featureOff = false,
  });

  final RankingsStatus status;
  final RankingScope scope;
  final RankingWindow window;
  final RankingCategory category;
  final LeaderboardData? data;
  final String? selectedCreatorId;
  final String? errorMessage;
  final bool submittingRegion;

  /// The server has rankings switched off for this account: a calm "not
  /// available yet" state, with no Retry (retrying cannot help).
  final bool featureOff;

  LeaderboardEntry? get selectedEntry {
    final entries = data?.entries;
    if (entries == null || entries.isEmpty) return null;
    if (selectedCreatorId != null) {
      for (final e in entries) {
        if (e.userId == selectedCreatorId) return e;
      }
    }
    return entries.first;
  }

  RankingsState copyWith({
    RankingsStatus? status,
    RankingScope? scope,
    RankingWindow? window,
    RankingCategory? category,
    LeaderboardData? data,
    String? selectedCreatorId,
    String? errorMessage,
    bool clearError = false,
    bool? submittingRegion,
    bool? featureOff,
  }) => RankingsState(
    status: status ?? this.status,
    scope: scope ?? this.scope,
    window: window ?? this.window,
    category: category ?? this.category,
    data: data ?? this.data,
    selectedCreatorId: selectedCreatorId ?? this.selectedCreatorId,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    submittingRegion: submittingRegion ?? this.submittingRegion,
    featureOff: featureOff ?? (clearError ? false : this.featureOff),
  );
}
