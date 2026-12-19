import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import '../../data/creator_insights_repository.dart';
import '../../domain/creator_insights_feature_flag.dart';
import 'creator_insights_state.dart';

/// How long a window's answer is shown again without a fetch when the
/// creator switches back to it. Pull-to-refresh and a resume after this long
/// always fetch; pull-to-refresh and Retry also ask the server for an answer
/// newer than the one it may keep for a minute.
const kInsightsCacheTtl = Duration(minutes: 5);

/// Loads `GetCreatorInsights` for the selected window. Each window's last
/// answer is kept for [kInsightsCacheTtl], so toggling 7 and 28 days does not
/// refetch (up to about 225 doc reads a call). A generation counter drops a
/// stale answer. The cubit belongs to one account: the panel keys it by uid.
///
/// A refresh that fails while numbers are on screen keeps them: the state
/// stays ready and the failure goes to [refreshErrors] (the panel shows a
/// snackbar). Only a load with nothing to show turns into the error state.
class CreatorInsightsCubit extends Cubit<CreatorInsightsState> {
  CreatorInsightsCubit({
    required CreatorInsightsRepository repository,
    DateTime Function()? clock,
  }) : _repository = repository,
       _clock = clock ?? DateTime.now,
       super(
         const CreatorInsightsState.loading(windowDays: kInsightsDefaultWindow),
       );

  final CreatorInsightsRepository _repository;
  final DateTime Function() _clock;
  final _cache = <int, ({DateTime at, pb.GetCreatorInsightsResponse data})>{};
  final _refreshErrors = StreamController<AppException>.broadcast();
  int _generation = 0;
  bool _fetching = false;

  /// Failures of a quiet refresh, while the last numbers stay on screen.
  Stream<AppException> get refreshErrors => _refreshErrors.stream;

  int get windowDays => state.windowDays;

  /// When [days]' answer on screen was fetched; null before the first one.
  DateTime? fetchedAt(int days) => _cache[days]?.at;

  /// Loads the shown window, from the cache while it is fresh.
  Future<void> load() => _show(state.windowDays);

  /// Fetches the shown window again. The numbers stay on screen while it
  /// runs (no skeleton) and after a failure, which goes to [refreshErrors].
  /// With nothing on screen a failure shows the error with a retry.
  Future<void> refresh() => _fetch(
    state.windowDays,
    quiet: state is CreatorInsightsReady,
    serverRefresh: true,
  );

  /// The error view's Retry: always asks the server again, even when the
  /// window has a fresh cached answer.
  Future<void> retry() => _fetch(state.windowDays, serverRefresh: true);

  bool _fresh(DateTime at) {
    final age = _clock().difference(at);
    return !age.isNegative && age < kInsightsCacheTtl;
  }

  /// The app came back to the foreground: refetches the shown window when its
  /// answer is older than [kInsightsCacheTtl] by this cubit's clock, or when
  /// there is none and no fetch is running (a resume during the first load
  /// sends no second call).
  Future<void> refreshIfStale() async {
    if (_fetching) return;
    final at = fetchedAt(state.windowDays);
    if (at != null && _fresh(at)) return;
    await _fetch(state.windowDays, quiet: state is CreatorInsightsReady);
  }

  /// Shows [days] (7 or 28); a no-op for the window already shown.
  Future<void> selectWindow(int days) async {
    if (days == state.windowDays && state is! CreatorInsightsError) return;
    await _show(days);
  }

  Future<void> _show(int days) async {
    final hit = _cache[days];
    if (hit != null && _fresh(hit.at)) {
      ++_generation; // an older fetch must not replace this answer
      _fetching = false;
      emit(_stateOf(days, hit.data, hit.at));
      return;
    }
    await _fetch(days);
  }

  Future<void> _fetch(
    int days, {
    bool quiet = false,
    bool serverRefresh = false,
  }) async {
    final generation = ++_generation;
    _fetching = true;
    if (!quiet) emit(CreatorInsightsState.loading(windowDays: days));
    AppException failure;
    try {
      final data = await _repository.load(
        windowDays: days,
        refresh: serverRefresh,
      );
      if (generation == _generation) _fetching = false;
      if (isClosed || generation != _generation) return;
      final at = _clock();
      _cache[days] = (at: at, data: data);
      emit(_stateOf(days, data, at));
      return;
    } on AppException catch (error) {
      failure = error;
    } catch (error) {
      // Anything else (a decoding bug, a StateError) must not leave the
      // skeleton up forever.
      failure = UnknownApiException('$error');
    }
    if (generation == _generation) _fetching = false;
    if (isClosed || generation != _generation) return;
    if (quiet && state is CreatorInsightsReady) {
      if (!_refreshErrors.isClosed) _refreshErrors.add(failure);
      return;
    }
    emit(CreatorInsightsState.error(windowDays: days, error: failure));
  }

  @override
  Future<void> close() async {
    await super.close();
    await _refreshErrors.close();
  }

  static CreatorInsightsState _stateOf(
    int days,
    pb.GetCreatorInsightsResponse data,
    DateTime at,
  ) => _isEmpty(data)
      ? CreatorInsightsState.empty(windowDays: days)
      : CreatorInsightsState.ready(windowDays: days, data: data, fetchedAt: at);

  static bool _isEmpty(pb.GetCreatorInsightsResponse r) =>
      r.topPosts.isEmpty && _zero(r.current) && _zero(r.previous);

  static bool _zero(pb.CreatorInsightsTotals t) =>
      t.impressions == 0 &&
      t.engagements == 0 &&
      t.followersGained == 0 &&
      t.followersLost == 0;
}
