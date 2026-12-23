import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../communities/data/communities_repository.dart';
import '../../../graph/data/graph_repository.dart' show RelationshipChange;
import '../../../location/domain/location_models.dart';
import '../../data/beacons_repository.dart';
import '../../domain/page_merge.dart';
import '../../domain/plan_day.dart';
import 'beacons_state.dart';
import 'nearby_plans_cubit.dart' show kAreaNotSetReason;

/// `/plans`: audience chips and one ListBeacons per selected chip (R30).
///
/// - **Chips.** Public first, then one per joined community from the
///   communities session cache (0 calls once the Communities screen or a
///   compose loaded it; one ListMyCommunities otherwise). With `communities`
///   off for the caller, or when that lookup fails, the chips are Public only
///   and the list still loads.
/// - **Pages.** `limit` 20, `from` unset (the server's now); [loadMore]
///   appends with the token; a chip switch starts a fresh page. A generation
///   counter drops a stale answer (a load that finished after a later select).
/// - **Activity (F29).** [selectActivity] filters on the server; the
///   audience chips and every load and Load more keep it. "All" sends none.
/// - **Day.** [selectDay] does the same with a window in the viewer's own
///   days, fixed when the first page is asked for, so every page of one list
///   has the same ends (the server binds the token to them).
/// - **Near my area (audit P1-2).** With [savedArea] answering an area, a
///   "Near <area>" chip comes first and is the default until the user picks
///   another chip: public plans in and around that area (ListNearbyBeacons,
///   Area scope). With
///   location on but no area, [BeaconsState.areaPrompt] asks for one over the
///   Public list. Nearby refused (area gone, flag off) falls back to Public.
///   [areaChanges] rebuilds the chips whenever the saved area changes.
class BeaconsCubit extends Cubit<BeaconsState> {
  BeaconsCubit({
    required BeaconsRepository repository,
    CommunitiesRepository? communities,
    bool communitiesEnabled = false,
    this.debounce = const Duration(milliseconds: 250),
    Future<SavedAreaLookup> Function()? savedArea,
    Stream<Object?>? areaChanges,
    Stream<RelationshipChange>? relationshipChanges,
    DateTime Function() now = DateTime.now,
  }) : _now = now,
       _repository = repository,
       _communities = communitiesEnabled ? communities : null,
       _savedArea = savedArea,
       super(const BeaconsState()) {
    _areaSub = areaChanges?.listen((_) {
      if (!isClosed) unawaited(load());
    });
    _relationshipSub = relationshipChanges?.listen((change) {
      final r = change.relationship;
      if (r.blocking || r.muting) hideOrganiser(change.userId);
    });
  }

  StreamSubscription<RelationshipChange>? _relationshipSub;

  /// The viewer blocked or muted [userId]: their plans leave the list at once
  /// (the server leaves them out of every later page).
  void hideOrganiser(String userId) {
    if (isClosed) return;
    final kept = [
      for (final v in state.views)
        if (v.beacon.organiser.userId != userId) v,
    ];
    if (kept.length != state.views.length) emit(state.copyWith(views: kept));
  }

  final Future<SavedAreaLookup> Function()? _savedArea;
  StreamSubscription<Object?>? _areaSub;

  /// The user chose a chip: the Near chip no longer takes over on a reload.
  bool _userPicked = false;

  @override
  Future<void> close() {
    // isClosed turns true at once (callers check it right after close()).
    unawaited(_areaSub?.cancel());
    _areaSub = null;
    unawaited(_relationshipSub?.cancel());
    _relationshipSub = null;
    return super.close();
  }

  static const _pageSize = 20;

  /// How long a chip switch waits before it asks the server: a run of fast
  /// taps sends one ListBeacons (for the last chip), not one per tap, so it
  /// cannot burn the per-user read limit. The chip and the skeleton show at
  /// once.
  final Duration debounce;

  final BeaconsRepository _repository;
  final CommunitiesRepository? _communities;
  int _generation = 0;

  /// First-page loads ([load], [select]) still running.
  int _inFlight = 0;

  bool _stale(int generation) => isClosed || generation != _generation;

  /// Whether a first page was ever asked for (the hoisted list
  /// is shared by the page and the cards of others, see [ensureLoaded]).
  bool get started => _generation > 0;

  /// [load] unless one was already started.
  Future<void> ensureLoaded() => started ? Future.value() : load();

  /// [load] unless a first page is already on its way.
  Future<void> refresh() => _inFlight > 0 ? Future.value() : load();

  /// Loads the chips (once per [load]) and the selected audience's first page.
  Future<void> load() async {
    final generation = ++_generation;
    _inFlight++;
    try {
      emit(
        state.copyWith(
          status: state.views.isEmpty ? BeaconsLoad.loading : null,
          loadingMore: false,
          clearError: true,
        ),
      );
      final (audiences, prompt) = await _audiencesAndPrompt();
      if (_stale(generation)) return;
      final near = audiences.firstOrNull;
      final BeaconsAudience selected;
      if (near != null && near.isNearby && !_userPicked) {
        selected = near; // the default while the user has not chosen
      } else if (audiences.contains(state.selected)) {
        selected = audiences.firstWhere((a) => a == state.selected);
      } else {
        selected = const BeaconsAudience.public();
      }
      if (selected != state.selected || selected.name != state.selected.name) {
        // The chosen community is gone (or the Near chip moved to another
        // area): its rows must not show under the new chip.
        emit(
          state.copyWith(
            areaPrompt: prompt,
            audiences: audiences,
            selected: selected,
            status: BeaconsLoad.loading,
            views: const [],
            nextPageToken: '',
            loadingMore: false,
          ),
        );
      } else {
        emit(
          state.copyWith(
            audiences: audiences,
            selected: selected,
            areaPrompt: prompt,
          ),
        );
      }
      await _loadFirstPage(generation);
    } finally {
      _inFlight--;
    }
  }

  /// Switches the audience and loads its first page.
  Future<void> select(BeaconsAudience audience) async {
    _userPicked = true;
    if (audience == state.selected && state.status == BeaconsLoad.ready) {
      return;
    }
    await _narrow(state.copyWith(selected: audience));
  }

  /// Switches the activity chip (F29; UNSPECIFIED is "All") and loads its
  /// first page, in the selected audience. The same chip again sends
  /// nothing once its page is shown.
  Future<void> selectActivity(pb.BeaconActivity activity) async {
    if (activity == state.activity && state.status == BeaconsLoad.ready) {
      return;
    }
    await _narrow(state.copyWith(activity: activity));
  }

  /// Switches the day chip and loads its first page, in the selected audience
  /// and activity. The same chip again sends nothing once its page is shown.
  Future<void> selectDay(PlanDay day) async {
    if (day == state.day && state.status == BeaconsLoad.ready) return;
    await _narrow(state.copyWith(day: day));
  }

  /// Every day and every activity again, in the selected audience.
  Future<void> clearFilters() async {
    if (!state.filtered) return;
    await _narrow(
      state.copyWith(
        day: PlanDay.any,
        activity: pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED,
      ),
    );
  }

  /// Shows [next]'s chips over a skeleton and loads their first page.
  Future<void> _narrow(BeaconsState next) async {
    final generation = ++_generation;
    _inFlight++;
    try {
      emit(
        next.copyWith(
          status: BeaconsLoad.loading,
          views: const [],
          nextPageToken: '',
          loadingMore: false,
          clearError: true,
          clearCount: true,
        ),
      );
      if (!await _settled(generation)) return;
      await _loadFirstPage(generation);
    } finally {
      _inFlight--;
    }
  }

  /// Waits [debounce]; false when a later switch (or a close) replaced this
  /// one meanwhile, so only the last of a run of taps loads.
  Future<bool> _settled(int generation) async {
    if (debounce > Duration.zero) await Future<void>.delayed(debounce);
    return !_stale(generation);
  }

  /// Appends the next page; nothing when there is none or one is in flight.
  Future<void> loadMore() async {
    if (_inFlight > 0) return;
    if (!state.hasMore ||
        state.loadingMore ||
        state.status != BeaconsLoad.ready) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true, clearError: true));
    try {
      final page = await _page(state.nextPageToken);
      if (_stale(generation)) return;
      emit(
        state.copyWith(
          views: appendUnique(state.views, _kept(page.views), _id),
          nextPageToken: page.nextPageToken,
          loadingMore: false,
        ),
      );
    } on AppException catch (error) {
      if (_stale(generation)) return;
      emit(state.copyWith(loadingMore: false, error: error));
    }
  }

  /// The chips and whether to ask for an area: "Near <area>" first when one
  /// is saved, then [_audiences]. A failed area lookup is no area and no
  /// prompt (the list still loads).
  Future<(List<BeaconsAudience>, bool)> _audiencesAndPrompt() async {
    SavedAreaLookup area = const SavedAreaLookup.off();
    final lookup = _savedArea;
    if (lookup != null) {
      try {
        area = await lookup();
      } on Object {
        area = const SavedAreaLookup.off();
      }
    }
    final rest = await _audiences();
    final saved = area.area;
    if (saved == null) return (rest, area.enabled);
    return ([BeaconsAudience.nearby(saved.name), ...rest], false);
  }

  Future<List<BeaconsAudience>> _audiences() async {
    final communities = _communities;
    if (communities == null) return const [BeaconsAudience.public()];
    try {
      final mine = await communities.myCommunities();
      return [
        const BeaconsAudience.public(),
        for (final c in mine.communities)
          BeaconsAudience.community(c.communityId, c.name),
      ];
    } on AppException {
      return const [BeaconsAudience.public()];
    }
  }

  /// The rows of the selected activity and day. The server filters; an older
  /// one ignores a filter it does not know, and the rows outside it are
  /// dropped here (the page keeps its token, so Load more still shows).
  List<pb.BeaconView> _kept(List<pb.BeaconView> views) {
    if (!state.filtered) return views;
    final activity = state.activity;
    const all = pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED;
    return [
      for (final v in views)
        if ((activity == all || v.beacon.activity == activity) &&
            state.day.holds(v.beacon.startAt.toDateTime(), _asked))
          v,
    ];
  }

  final DateTime Function() _now;

  /// When the first page was asked for: the day chips count from it.
  late DateTime _asked = _now();

  /// What the first near page of this load counted.
  pb.NearbyCount? _count;

  Future<void> _loadFirstPage(int generation) async {
    _asked = _now();
    _count = null;
    try {
      final page = await _page('');
      if (_stale(generation)) return;
      emit(
        state.copyWith(
          status: BeaconsLoad.ready,
          views: _kept(page.views),
          nextPageToken: page.nextPageToken,
          loadingMore: false,
          clearError: true,
          nearbyCount: _count,
          clearCount: _count == null,
        ),
      );
    } on AppException catch (error) {
      if (_stale(generation)) return;
      if (state.selected.isNearby && _nearbyRefused(error)) {
        // The saved area went away (or Nearby is off for the caller): drop
        // the chip and show Public instead of an error.
        emit(
          state.copyWith(
            audiences: [
              for (final a in state.audiences)
                if (!a.isNearby) a,
            ],
            selected: const BeaconsAudience.public(),
            status: BeaconsLoad.loading,
            views: const [],
            nextPageToken: '',
          ),
        );
        await _loadFirstPage(generation);
        return;
      }
      if (state.views.isNotEmpty) {
        emit(
          state.copyWith(
            status: BeaconsLoad.ready,
            loadingMore: false,
            error: error,
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          status: BeaconsLoad.error,
          views: const [],
          nextPageToken: '',
          loadingMore: false,
          error: error,
        ),
      );
    }
  }

  /// One page of the selected audience and activity after [token], following
  /// pages the server emptied (hidden, blocked or ended rows are dropped
  /// after paging).
  Future<BeaconsPage> _page(String token) {
    final (:from, :before) = state.day.window(_asked);
    return followEmptyPages(
      token,
      (t) => state.selected.isNearby
          ? _nearbyPage(t, from: from, before: before)
          : _repository.listBeacons(
              communityId: state.selected.id,
              limit: _pageSize,
              pageToken: t,
              activity: state.activity,
              from: from,
              before: before,
            ),
      isEmpty: (p) => _kept(p.views).isEmpty,
      nextToken: (p) => p.nextPageToken,
    );
  }

  static String _id(pb.BeaconView v) => v.beacon.beaconId;

  /// One Nearby page (the caller's saved area, Area scope) as list rows.
  Future<BeaconsPage> _nearbyPage(
    String token, {
    DateTime? from,
    DateTime? before,
  }) async {
    final p = await _repository.listNearby(
      scope: pb.NearbyScope.NEARBY_SCOPE_AREA,
      limit: _pageSize,
      pageToken: token,
      activity: state.activity,
      from: from,
      before: before,
    );
    _count ??= p.count;
    return BeaconsPage(
      views: [for (final i in p.items) i.view],
      nextPageToken: p.nextPageToken,
    );
  }

  static bool _nearbyRefused(AppException e) =>
      e is FeatureDisabledException ||
      (e is StateConflictException && e.reason == kAreaNotSetReason);
}

/// What [BeaconsCubit] needs to know about the caller's saved area: whether
/// location is on for them ([enabled]) and the usable area, if any.
class SavedAreaLookup {
  const SavedAreaLookup({required this.enabled, this.area});
  const SavedAreaLookup.off() : enabled = false, area = null;

  final bool enabled;
  final AreaRef? area;
}
