import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../graph/data/graph_repository.dart' show RelationshipChange;
import '../../../location/domain/location_models.dart';
import '../../data/beacons_repository.dart';
import '../../domain/page_merge.dart';

part 'nearby_plans_cubit.freezed.dart';

/// The server's `metadata["reason"]` of ListNearbyBeacons when the caller has
/// no stored area.
const kAreaNotSetReason = 'area_not_set';

/// [loading] first page on its way, [ready] items (or the empty state),
/// [noArea] the caller has no area (the prompt), [error] the first page
/// failed, [disabled] the server says Nearby is off (the tab goes away).
enum NearbyLoad { loading, ready, noArea, error, disabled }

@freezed
abstract class NearbyPlansState with _$NearbyPlansState {
  const factory NearbyPlansState({
    @Default(NearbyLoad.loading) NearbyLoad load,
    @Default(<pb.NearbyBeacon>[]) List<pb.NearbyBeacon> items,
    @Default('') String nextPageToken,
    @Default(false) bool loadingMore,
    AreaRef? area,
    pb.NearbyCount? count,
    @Default(pb.NearbyScope.NEARBY_SCOPE_AREA) pb.NearbyScope scope,
    AppException? error,
  }) = _NearbyPlansState;

  const NearbyPlansState._();

  bool get hasMore => nextPageToken.isNotEmpty;

  /// The scope switch shows for a neighbourhood only: a city area always
  /// reads at city scope on the server.
  bool get canSwitchScope => area != null && area!.type != AreaType.city;
}

/// Explore's Nearby tab: public plans in the caller's stored area (area_id
/// empty), 20 per page with the cursor, an Area / City scope, and the count
/// of the first page. A generation counter drops a stale answer (a load that
/// finished after a scope switch).
///
/// [areaChanges] (the location repository's `changes`) reloads from scratch
/// whenever the saved area is set or cleared anywhere in the app (Settings,
/// onboarding, another tab), so the tab never shows the old area's plans
/// under the old label.
class NearbyPlansCubit extends Cubit<NearbyPlansState> {
  NearbyPlansCubit({
    required BeaconsRepository repository,
    Stream<Object?>? areaChanges,
    Stream<RelationshipChange>? relationshipChanges,
  }) : _repository = repository,
       super(const NearbyPlansState()) {
    _areaSub = areaChanges?.listen((_) => unawaited(_areaChanged()));
    _relationshipSub = relationshipChanges?.listen((change) {
      final r = change.relationship;
      if (r.blocking || r.muting) hideOrganiser(change.userId);
    });
  }

  StreamSubscription<RelationshipChange>? _relationshipSub;

  /// The viewer blocked or muted [userId]: their plans leave the list at once
  /// (the server leaves them out of every later page). The count stays the
  /// server's until the next load.
  void hideOrganiser(String userId) {
    if (isClosed) return;
    final kept = [
      for (final n in state.items)
        if (n.view.beacon.organiser.userId != userId) n,
    ];
    if (kept.length != state.items.length) emit(state.copyWith(items: kept));
  }

  StreamSubscription<Object?>? _areaSub;

  static const pageSize = 20;

  final BeaconsRepository _repository;
  int _generation = 0;
  int? _refreshing;

  bool _stale(int generation) => isClosed || generation != _generation;

  /// First page of the current scope. Keeps the rows on screen while a
  /// refresh runs, and when it fails ([keepsRows]).
  Future<void> load() async {
    final generation = ++_generation;
    if (state.items.isEmpty || state.load != NearbyLoad.ready) {
      emit(state.copyWith(load: NearbyLoad.loading, error: null));
    }
    await _first(generation);
  }

  /// Switches the scope and loads its first page.
  Future<void> setScope(pb.NearbyScope scope) async {
    if (scope == state.scope && state.load == NearbyLoad.ready) return;
    final generation = ++_generation;
    emit(
      state.copyWith(
        scope: scope,
        load: NearbyLoad.loading,
        items: const [],
        nextPageToken: '',
        loadingMore: false,
        count: null,
        error: null,
      ),
    );
    await _first(generation);
  }

  /// The saved area changed: the rows, the count and the scope belong to the
  /// old one, so start over at the default scope.
  Future<void> _areaChanged() async {
    if (isClosed) return;
    final generation = ++_generation;
    emit(
      state.copyWith(
        load: NearbyLoad.loading,
        items: const [],
        nextPageToken: '',
        loadingMore: false,
        area: null,
        count: null,
        scope: pb.NearbyScope.NEARBY_SCOPE_AREA,
        error: null,
      ),
    );
    await _first(generation);
  }

  @override
  Future<void> close() {
    // isClosed turns true at once (callers check it right after close()).
    unawaited(_areaSub?.cancel());
    _areaSub = null;
    unawaited(_relationshipSub?.cancel());
    _relationshipSub = null;
    return super.close();
  }

  Future<void> loadMore() async {
    if (_refreshing == _generation) return;
    if (!state.hasMore || state.loadingMore || state.load != NearbyLoad.ready) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true, error: null));
    try {
      final page = await _page(state.nextPageToken);
      if (_stale(generation)) return;
      emit(
        state.copyWith(
          items: appendUnique(state.items, page.items, _id),
          nextPageToken: page.nextPageToken,
          loadingMore: false,
        ),
      );
    } on AppException catch (error) {
      if (_stale(generation)) return;
      emit(state.copyWith(loadingMore: false, error: error));
    }
  }

  Future<void> _first(int generation) async {
    _refreshing = generation;
    try {
      final page = await _page('');
      if (_stale(generation)) return;
      emit(
        state.copyWith(
          load: NearbyLoad.ready,
          items: page.items,
          nextPageToken: page.nextPageToken,
          loadingMore: false,
          area: page.area ?? state.area,
          count: page.count,
          error: null,
        ),
      );
    } on AppException catch (error) {
      if (_stale(generation)) return;
      if (error is StateConflictException &&
          error.reason == kAreaNotSetReason) {
        emit(
          state.copyWith(
            load: NearbyLoad.noArea,
            items: const [],
            nextPageToken: '',
            loadingMore: false,
            area: null,
            count: null,
            error: null,
          ),
        );
      } else if (error is FeatureDisabledException) {
        emit(
          state.copyWith(
            load: NearbyLoad.disabled,
            loadingMore: false,
            error: error,
          ),
        );
      } else if (state.items.isNotEmpty && keepsRows(error)) {
        emit(
          state.copyWith(
            load: NearbyLoad.ready,
            loadingMore: false,
            error: error,
          ),
        );
      } else {
        emit(
          state.copyWith(
            load: NearbyLoad.error,
            items: const [],
            nextPageToken: '',
            loadingMore: false,
            error: error,
          ),
        );
      }
    } finally {
      if (_refreshing == generation) _refreshing = null;
    }
  }

  /// One page of the current scope after [token], following pages the
  /// server emptied (hidden, blocked or ended rows are dropped after paging).
  /// The first page's area and count are kept from the first answer.
  Future<NearbyPage> _page(String token) async {
    NearbyPage? first;
    final last = await followEmptyPages<NearbyPage>(
      token,
      (t) async {
        final p = await _repository.listNearby(
          scope: state.scope,
          limit: pageSize,
          pageToken: t,
        );
        first ??= p;
        return p;
      },
      isEmpty: (p) => p.items.isEmpty,
      nextToken: (p) => p.nextPageToken,
    );
    final head = first!;
    if (identical(head, last)) return last;
    return NearbyPage(
      items: last.items,
      nextPageToken: last.nextPageToken,
      area: head.area ?? last.area,
      count: head.count ?? last.count,
    );
  }

  static String _id(pb.NearbyBeacon b) => b.view.beacon.beaconId;
}
