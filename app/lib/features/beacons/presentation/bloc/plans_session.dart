import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../communities/data/communities_repository.dart';
import '../../../communities/domain/communities_feature_flag.dart';
import '../../../graph/data/graph_repository.dart' show RelationshipChange;
import '../../../location/data/location_repository.dart';
import '../../data/beacons_repository.dart';
import '../../domain/beacons_feature_flag.dart';
import 'beacons_cubit.dart';
import 'my_beacons_cubit.dart';
import 'pending_beacon_blocks.dart';

/// The `/plans` list and its "Your plans" section, hoisted above both of
/// their placements: the band A list (the route
/// child) and the band B list pane (built by `MainShell`) are different
/// widgets, so crossing 840dp would otherwise load the list again.
///
/// - **Lazy.** Nothing is created until a placement reads [list] or
///   [yourPlans], and reading sends nothing: the route's open loads
///   (`refresh`), the list pane only makes sure a load was started
///   (`ensureLoaded`). Plans with `beacons` off builds no cubit (the paused
///   page), so nothing exists then either.
/// - **Per account.** `AppWidget` registers [reset] with the account reset
///   (sign-out and an account switch) and calls [featuresChanged] on every
///   new flag set: `beacons` off drops both; `communities` changing rebuilds
///   the list, because [BeaconsCubit] captures it at construction (its
///   audience chips), and loads the new one when the old one had loaded.
/// - Every replacement or drop ticks [changes], so a mounted placement
///   rebinds. Placements never close these cubits.
///
/// A plain object (not a `Listenable`) so it can be provided as a value.
class PlansSession {
  PlansSession({
    required BeaconsRepository repository,
    CommunitiesRepository? communities,
    LocationRepository? location,
    Stream<RelationshipChange>? relationshipChanges,
  }) : _repository = repository,
       _communities = communities,
       _location = location,
       _relationshipChanges = relationshipChanges;

  /// Blocks and mutes from anywhere in the app: the list drops that
  /// organiser's plans at once.
  final Stream<RelationshipChange>? _relationshipChanges;

  /// The "Your plans" page size (limit 2).
  static const yourPlansLimit = 2;

  final BeaconsRepository _repository;
  final CommunitiesRepository? _communities;

  /// The saved area behind the list's "Near <area>" chip (null: no chip).
  final LocationRepository? _location;

  BeaconsCubit? _list;
  bool _listWithCommunities = false;
  MyBeaconsCubit? _yourPlans;
  bool _disposed = false;
  final ValueNotifier<int> _revision = ValueNotifier(0);
  PendingBeaconBlocks _pendingBlocks = PendingBeaconBlocks();
  PendingBeaconBlocks get pendingBlocks => _pendingBlocks;
  final Set<String> _requested = {};

  /// Whether this account asked to join plan [beaconId] from a post's plan
  /// card during this session. The card reads it, so its "Requested"
  /// survives the card being scrolled away and rebuilt (the post's
  /// `BeaconPreview` carries no viewer state). Session memory only: the plan
  /// page stays the server's answer. Cleared by [reset] (sign-out, another
  /// account) and when `beacons` goes off.
  bool requestedFromPost(String beaconId) => _requested.contains(beaconId);

  /// A RequestToJoin for [beaconId] from a post's card succeeded.
  void markRequestedFromPost(String beaconId) => _requested.add(beaconId);

  /// Ticks when a cubit was replaced or dropped: a placement listening to
  /// it reads [list] or [yourPlans] again.
  Listenable get changes => _revision;

  void _notify() => _revision.value++;

  /// The `/plans` list (created on first read; nothing is sent).
  BeaconsCubit get list => _list ??= _newList();

  /// The "Your plans" section: the caller's next plans, 2 of them.
  MyBeaconsCubit get yourPlans => _yourPlans ??= MyBeaconsCubit(
    repository: _repository,
    pageSize: yourPlansLimit,
  );

  @visibleForTesting
  BeaconsCubit? get listIfCreated => _list;

  @visibleForTesting
  MyBeaconsCubit? get yourPlansIfCreated => _yourPlans;

  BeaconsCubit _newList() {
    _listWithCommunities = _communities?.enabled ?? false;
    final location = _location;
    return BeaconsCubit(
      repository: _repository,
      communities: _communities,
      communitiesEnabled: _listWithCommunities,
      savedArea: location == null ? null : () => _savedArea(location),
      areaChanges: location?.changes,
      relationshipChanges: _relationshipChanges,
    );
  }

  /// A fresh `GetMe` flag set: drops everything without `beacons`; rebuilds
  /// the list when `communities` is no longer what it was built with.
  void featuresChanged(Set<String> features) {
    if (_disposed) return;
    if (!features.contains(kFeatureBeacons)) {
      _requested.clear();
      if (_drop()) _notify();
      return;
    }
    final old = _list;
    if (old == null) return;
    final communities =
        _communities != null && features.contains(kFeatureCommunities);
    if (communities == _listWithCommunities) return;
    _list = null;
    final reload = old.started;
    unawaited(old.close());
    if (reload) unawaited(list.load());
    _notify();
  }

  /// Sign-out or an account switch: forget both (the next account reads
  /// fresh, empty cubits).
  void reset() {
    if (_disposed) return;
    pendingBlocks.dispose();
    _pendingBlocks = PendingBeaconBlocks();
    _requested.clear();
    if (_drop()) _notify();
  }

  /// A write in the band B detail (cancel, join, leave, an edit): the list
  /// pane beside it never left the screen, so it reloads what was loaded.
  /// Band A and phones reload on return instead.
  void refreshAfterWrite() {
    if (_list case final list? when list.started) unawaited(list.refresh());
    if (_yourPlans case final mine? when mine.started) {
      unawaited(mine.refresh());
    }
  }

  bool _drop() {
    final had = _list != null || _yourPlans != null;
    unawaited(_list?.close());
    unawaited(_yourPlans?.close());
    _list = null;
    _yourPlans = null;
    return had;
  }

  void dispose() {
    pendingBlocks.dispose();
    _drop();
    _disposed = true;
    _revision.dispose();
  }

  /// The caller's usable saved area: none with `location` off, and none
  /// without a current consent (the server would answer area_not_set). The
  /// settings read is memoised by the repository (one call per session).
  static Future<SavedAreaLookup> _savedArea(LocationRepository location) async {
    if (!location.enabled) return const SavedAreaLookup.off();
    final data = await location.getSettings();
    return SavedAreaLookup(
      enabled: true,
      area: data.consentValid ? data.area : null,
    );
  }
}
