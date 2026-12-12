import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../shared/format/error_message_mapper.dart';
import '../../data/rankings_repository.dart';
import '../../domain/ranking_models.dart';
import '../rankings_error_messages.dart';
import 'rankings_state.dart';

class RankingsCubit extends Cubit<RankingsState> {
  RankingsCubit({
    required RankingsRepository repository,
    Duration cacheTtl = const Duration(seconds: 60),
  }) : _repository = repository,
       _cacheTtl = cacheTtl,
       super(const RankingsState());

  final RankingsRepository _repository;
  final Duration _cacheTtl;
  final Map<String, ({LeaderboardData data, DateTime fetchedAt})> _cache = {};
  int _epoch = 0;

  String _key(RankingScope s, RankingWindow w, RankingCategory c) =>
      '${s.name}|${w.name}|${c.name}';

  Future<void> load({bool forceRefresh = false}) async {
    final scope = state.scope;
    final window = state.window;
    final category = state.category;
    final k = _key(scope, window, category);

    if (!forceRefresh) {
      final cached = _cache[k];
      if (cached != null &&
          DateTime.now().difference(cached.fetchedAt) < _cacheTtl) {
        emit(
          state.copyWith(
            status: RankingsStatus.ready,
            data: cached.data,
            selectedCreatorId: cached.data.entries.isNotEmpty
                ? cached.data.entries.first.userId
                : null,
            clearError: true,
          ),
        );
        return;
      }
    }

    final reqEpoch = ++_epoch;
    emit(state.copyWith(status: RankingsStatus.loading, clearError: true));
    try {
      final data = await _repository.getLeaderboard(
        scope: scope,
        window: window,
        category: category,
      );
      if (reqEpoch != _epoch || isClosed) return;
      _cache[k] = (data: data, fetchedAt: DateTime.now());
      emit(
        state.copyWith(
          status: RankingsStatus.ready,
          data: data,
          selectedCreatorId: data.entries.isNotEmpty
              ? data.entries.first.userId
              : null,
          clearError: true,
        ),
      );
    } on FeatureDisabledException {
      if (reqEpoch != _epoch || isClosed) return;
      emit(state.copyWith(status: RankingsStatus.failed, featureOff: true));
    } on AppException catch (e) {
      if (reqEpoch != _epoch || isClosed) return;
      // Never the server's own text (lower case, technical): the app's copy.
      emit(
        state.copyWith(
          status: RankingsStatus.failed,
          featureOff: false,
          errorMessage: commonActionErrorMessage(
            e,
            fallback: 'Unable to load rankings right now.',
          ),
        ),
      );
    } catch (e) {
      if (reqEpoch != _epoch || isClosed) return;
      emit(
        state.copyWith(
          status: RankingsStatus.failed,
          errorMessage: 'Unable to load rankings right now.',
        ),
      );
    }
  }

  Future<void> setScope(RankingScope scope) async {
    if (state.scope == scope) return;
    emit(state.copyWith(scope: scope));
    await load();
  }

  Future<void> setWindow(RankingWindow window) async {
    if (state.window == window) return;
    emit(state.copyWith(window: window));
    await load();
  }

  Future<void> setCategory(RankingCategory category) async {
    if (state.category == category) return;
    emit(state.copyWith(category: category));
    await load();
  }

  void selectCreator(String userId) {
    if (state.selectedCreatorId == userId) return;
    emit(state.copyWith(selectedCreatorId: userId));
  }

  Future<String?> optInRegion(String areaId) =>
      _regionWrite(() => _repository.setRankingRegion(areaId: areaId));

  Future<String?> clearRegion() => _regionWrite(_repository.clearRankingRegion);

  /// Runs a region write, then reloads. Returns friendly error text, or null
  /// on success.
  Future<String?> _regionWrite(Future<void> Function() write) async {
    final reqEpoch = _epoch;
    final cooldownUntil = state.data?.viewerRank.geoCooldownUntil;
    emit(state.copyWith(submittingRegion: true, clearError: true));
    String? err;
    try {
      await write();
    } on AppException catch (e) {
      err = rankingsRegionErrorMessage(e, cooldownUntil: cooldownUntil);
    } catch (_) {
      err = 'Unable to update your ranking region. Try again.';
    }
    if (reqEpoch != _epoch || isClosed) return err;
    emit(state.copyWith(submittingRegion: false));
    if (err != null) return err;
    _cache.clear();
    await load(forceRefresh: true);
    return null;
  }

  void reset() {
    _epoch++;
    _cache.clear();
    if (!isClosed) {
      emit(const RankingsState());
    }
  }
}
