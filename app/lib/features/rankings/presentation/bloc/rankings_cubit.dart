import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../shared/format/error_message_mapper.dart';
import '../../data/rankings_board_store.dart';
import '../../data/rankings_repository.dart';
import '../../domain/ranking_models.dart';
import '../rankings_error_messages.dart';
import 'rankings_state.dart';

/// Loads Rankings boards with stale-while-revalidate:
///
/// 1. A board fetched in the last [cacheTtl] is shown with no RPC.
/// 2. Else a board saved on this device (see [RankingsBoardStore]) is shown
///    at once; if the server's next daily refresh is not due yet it is as
///    fresh as the server's copy and no RPC is made, otherwise it stays on
///    screen while a fresh copy loads.
/// 3. A failed refresh keeps the cached board and shows a banner.
class RankingsCubit extends Cubit<RankingsState> {
  RankingsCubit({
    required RankingsRepository repository,
    RankingsBoardStore? store,
    String? Function()? uid,
    DateTime Function()? now,
    Duration cacheTtl = const Duration(seconds: 60),
  }) : _repository = repository,
       _store = store,
       _uid = uid,
       _now = now ?? DateTime.now,
       _cacheTtl = cacheTtl,
       super(const RankingsState());

  final RankingsRepository _repository;
  final RankingsBoardStore? _store;
  final String? Function()? _uid;
  final DateTime Function() _now;
  final Duration _cacheTtl;
  final Map<String, ({LeaderboardData data, DateTime fetchedAt})> _cache = {};
  int _epoch = 0;
  int _regionToken = 0;

  String _key(RankingsState s) =>
      '${s.scope.name}|${s.window.name}|${s.category.name}|${s.browseGeoCode}';

  /// People the viewer blocked during this session. The server leaves them
  /// off every board, but a board cached before the block (memory or device)
  /// would still show them until it is fetched again.
  final Set<String> _hidden = {};

  LeaderboardData _visible(LeaderboardData data) {
    if (_hidden.isEmpty ||
        !data.entries.any((e) => _hidden.contains(e.userId))) {
      return data;
    }
    return data.copyWith(
      entries: [
        for (final e in data.entries)
          if (!_hidden.contains(e.userId)) e,
      ],
    );
  }

  /// A block of [userId] (from anywhere in the app): their row leaves the
  /// board on screen and every cached one at once.
  void hideUser(String userId) {
    if (!_hidden.add(userId) || isClosed) return;
    final data = state.data;
    if (data != null) emit(_withData(data, refreshing: state.refreshing));
  }

  /// An unblock: the next fetched board may show them again (a cached one
  /// stays as it is; the server's next answer decides).
  void showUser(String userId) => _hidden.remove(userId);

  RankingsState _withData(LeaderboardData raw, {bool refreshing = false}) {
    final data = _visible(raw);
    final keep = state.selectedCreatorId;
    final stillThere =
        keep != null && data.entries.any((e) => e.userId == keep);
    return state.copyWith(
      status: RankingsStatus.ready,
      data: data,
      selectedCreatorId: stillThere
          ? keep
          : (data.entries.isNotEmpty ? data.entries.first.userId : null),
      clearError: true,
      refreshing: refreshing,
    );
  }

  Future<void> load({bool forceRefresh = false}) async {
    final scope = state.scope;
    final window = state.window;
    final category = state.category;
    final geo = state.browseGeoCode;
    final k = _key(state);
    final reqEpoch = ++_epoch;
    final now = _now();

    if (!forceRefresh) {
      final mem = _cache[k];
      if (mem != null &&
          !now.isBefore(mem.fetchedAt) &&
          now.difference(mem.fetchedAt) < _cacheTtl &&
          (mem.data.nextRefreshAt == null || mem.data.isFreshAt(now))) {
        emit(_withData(mem.data));
        return;
      }
    }

    // The device copy: painted first, and enough on its own while the
    // server has not refreshed since it was saved.
    var showing = state.data != null && _matches(state.data!, state);
    final uid = _uid?.call();
    if (!showing && uid != null && _store != null) {
      final saved = await _readStore(uid, k);
      if (reqEpoch != _epoch || isClosed) return;
      if (saved != null) {
        final promotedAt = _now();
        final fresh = !forceRefresh && saved.isFreshAt(promotedAt);
        emit(_withData(saved, refreshing: !fresh));
        showing = true;
        if (fresh) {
          _cache[k] = (data: saved, fetchedAt: promotedAt);
          return;
        }
      }
    }

    emit(
      showing
          ? state.copyWith(refreshing: true, clearError: true)
          : state.copyWith(
              status: RankingsStatus.loading,
              clearError: true,
              clearData: true,
              refreshing: false,
            ),
    );
    try {
      final data = await _repository.getLeaderboard(
        scope: scope,
        window: window,
        category: category,
        geoCode: geo,
      );
      if (reqEpoch != _epoch || isClosed) return;
      _cache[k] = (data: data, fetchedAt: _now());
      emit(_withData(data));
      if (uid != null && _store != null) {
        await _writeStore(uid, k, data);
      }
    } on FeatureDisabledException {
      if (reqEpoch != _epoch || isClosed) return;
      emit(
        state.copyWith(
          status: RankingsStatus.failed,
          featureOff: true,
          refreshing: false,
          clearData: true,
        ),
      );
    } on AppException catch (e) {
      if (reqEpoch != _epoch || isClosed) return;
      // Never the server's own text (lower case, technical): the app's copy.
      _fail(
        commonActionErrorMessage(
          e,
          fallback: 'Unable to load rankings right now.',
        ),
      );
    } catch (_) {
      if (reqEpoch != _epoch || isClosed) return;
      _fail('Unable to load rankings right now.');
    }
  }

  /// Keeps a cached board of this key on screen (with a banner); otherwise
  /// the full-page error.
  void _fail(String message) {
    emit(
      state.copyWith(
        status: RankingsStatus.failed,
        featureOff: false,
        errorMessage: message,
        refreshing: false,
      ),
    );
  }

  bool _matches(LeaderboardData d, RankingsState s) =>
      d.scope == s.scope &&
      d.window == s.window &&
      d.category == s.category &&
      (s.browseGeoCode.isEmpty || d.geoCode == s.browseGeoCode);

  Future<LeaderboardData?> _readStore(String uid, String key) async {
    try {
      return await _store!.read(uid, key);
    } catch (_) {
      return null; // A broken cache never blocks the network path.
    }
  }

  Future<void> _writeStore(String uid, String key, LeaderboardData d) async {
    try {
      await _store!.write(uid, key, d);
    } catch (_) {
      // Best effort: the board is already on screen.
    }
  }

  /// Switching boards drops the old board at once, so a slow or failed load
  /// never shows one board under another's heading.
  Future<void> _switch(RankingsState next) async {
    _epoch++;
    emit(
      next.copyWith(
        clearData: true,
        clearError: true,
        refreshing: false,
        status: RankingsStatus.loading,
      ),
    );
    await load();
  }

  Future<void> setScope(RankingScope scope) async {
    if (state.scope == scope) return;
    await _switch(
      state.copyWith(scope: scope, browseGeoCode: '', browseLabel: ''),
    );
  }

  Future<void> setWindow(RankingWindow window) async {
    if (state.window == window) return;
    await _switch(state.copyWith(window: window));
  }

  Future<void> setCategory(RankingCategory category) async {
    if (state.category == category) return;
    await _switch(state.copyWith(category: category));
  }

  /// Browses another region's board for the current tier; an empty
  /// [geoCode] returns to the viewer's own.
  Future<void> browseRegion(String geoCode, {String label = ''}) async {
    if (state.browseGeoCode == geoCode) return;
    await _switch(
      state.copyWith(
        browseGeoCode: geoCode,
        browseLabel: geoCode.isEmpty ? '' : label,
      ),
    );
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
    if (isClosed || state.submittingRegion) return null;
    final token = ++_regionToken;
    final uid = _uid?.call();
    bool current() => !isClosed && token == _regionToken && uid == _uid?.call();
    final initialBoard = _key(state);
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
    if (!current()) return null;
    if (err != null) {
      emit(state.copyWith(submittingRegion: false));
      return err;
    }
    // Invalidate reads of the old viewer rank before clearing saved boards.
    _epoch++;
    _cache.clear();
    if (uid != null && _store != null) {
      try {
        await _store.clear(uid);
      } catch (_) {}
    }
    if (!current()) return null;
    _cache.clear();
    final next = state.copyWith(submittingRegion: false);
    await _switch(
      _key(next) == initialBoard
          ? next.copyWith(browseGeoCode: '', browseLabel: '')
          : next,
    );
    return null;
  }

  /// Sign-out: forget everything in memory. The device copy is wiped with
  /// the account's other settings.
  void reset() {
    _regionToken++;
    _epoch++;
    _cache.clear();
    _hidden.clear();
    if (!isClosed) {
      emit(const RankingsState());
    }
  }
}
