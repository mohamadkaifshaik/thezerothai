import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../data/rankings_repository.dart';
import '../../domain/ranking_models.dart';

@immutable
class CreatorRankState {
  const CreatorRankState({required this.window, this.rank, this.error});

  final RankingWindow window;

  /// The place in [window]; null while it loads or after [error].
  final CreatorRank? rank;
  final AppException? error;
}

/// One person's place, for the week and the month: each asked for once.
///
/// [userId] resolves who the page is about; a link names them by handle only.
class CreatorRankCubit extends Cubit<CreatorRankState> {
  CreatorRankCubit({
    required RankingsRepository repository,
    required Future<String> Function() userId,
    RankingWindow window = RankingWindow.week,
  }) : _repository = repository,
       _resolve = userId,
       super(CreatorRankState(window: window));

  final RankingsRepository _repository;
  final Future<String> Function() _resolve;
  final Map<RankingWindow, CreatorRank> _loaded = {};
  String? _userId;

  Future<void> show(RankingWindow window) {
    if (window == state.window) return Future.value();
    emit(CreatorRankState(window: window, rank: _loaded[window]));
    return _loaded[window] == null ? load() : Future.value();
  }

  Future<void> load() async {
    final window = state.window;
    if (state.error != null) emit(CreatorRankState(window: window));
    try {
      final id = _userId ??= await _resolve();
      final rank = await _repository.getCreatorRank(userId: id, window: window);
      _loaded[window] = rank;
      if (isClosed || state.window != window) return;
      emit(CreatorRankState(window: window, rank: rank));
    } on AppException catch (error) {
      if (isClosed || state.window != window) return;
      // What was on screen stays there.
      emit(
        CreatorRankState(window: window, rank: _loaded[window], error: error),
      );
    }
  }
}
