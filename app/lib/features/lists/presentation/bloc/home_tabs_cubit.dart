import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/network/network_type_service.dart';
import '../../../communities/data/communities_repository.dart';
import '../../data/home_tabs_repository.dart';
import '../../data/lists_repository.dart';
import '../../domain/home_tab_entry.dart';
import 'home_tabs_state.dart';

/// The pinned Home tabs for the tab bar and "Tabs on your Home" over
/// [HomeTabsRepository] (the only SetHomeTabs caller).
///
/// - Mirrors the repository's `changes` (0 RPCs); the selected tab is kept by
///   key, so a reorder never changes what is shown, and an unpinned or hidden
///   selected tab falls back to Following.
/// - Missing names come from the header feed. Retry a network failure
///   once while the same label is still missing.
/// - [pin] / [unpin] / [reorder] return the failure (or null) like
///   `ListDetailCubit.togglePin`; the repository has already rolled back.
class HomeTabsCubit extends Cubit<HomeTabsState> {
  HomeTabsCubit({
    required HomeTabsRepository tabs,
    required ListsRepository lists,
    CommunitiesRepository? communities,
    NetworkTypeService? network,
  }) : _tabs = tabs,
       _lists = lists,
       _network = network,
       _communities = communities,
       _preferFirstPinnedOnEmpty = _consumeSelectFirstPinned(tabs),
       super(const HomeTabsState()) {
    _connection = network?.onlineChanges.listen((online) {
      if (online) _retryMissing();
    });
    _sub = _tabs.changes.listen((_) => _sync());
    _sync();
  }

  static bool _consumeSelectFirstPinned(HomeTabsRepository tabs) {
    try {
      return tabs.consumeSelectFirstPinnedNext();
    } on Object {
      // Test mocks that did not stub the one-shot onboarding flag default off.
      return false;
    }
  }

  final HomeTabsRepository _tabs;
  final ListsRepository _lists;
  final CommunitiesRepository? _communities;
  final bool _preferFirstPinnedOnEmpty;
  bool _appliedInitialTab = false;
  late final StreamSubscription<List<HomeTabEntry>> _sub;
  final _pending = <String, Object>{};
  final _finished = <String>{};
  final NetworkTypeService? _network;
  StreamSubscription<bool>? _connection;
  final _retries = <String>{};
  Timer? _timer;

  void _retryMissing() {
    _timer?.cancel();
    _timer = null;
    if (isClosed || _retries.isEmpty || _network?.online == false) return;
    _sync();
    for (final tab in _tabs.tabs) {
      if (_retries.remove(tab.key) && _tabs.needsLabel(tab)) {
        unawaited(_askLabel(tab, retry: true));
      }
    }
  }

  void _sync() {
    if (isClosed) return;
    final tabs = _tabs.tabs;
    final labels = {
      for (final t in tabs)
        t.key: _tabs.needsLabel(t)
            ? (t.kind == HomeTabKind.community
                  ? kUnnamedCommunityTabLabel
                  : kUnnamedListTabLabel)
            : _tabs.labelFor(t),
    };
    var selected = state.selectedKey;
    if (!_appliedInitialTab &&
        _preferFirstPinnedOnEmpty &&
        selected == kFollowingTabKey &&
        tabs.isNotEmpty) {
      selected = tabs.first.key;
      _appliedInitialTab = true;
    } else if (selected != kFollowingTabKey &&
        !tabs.any((t) => t.key == selected)) {
      selected = kFollowingTabKey;
    }
    emit(
      state.copyWith(
        tabs: tabs,
        labels: labels,
        selectedKey: selected,
        saving: _tabs.saving,
        writeUnavailable: _tabs.writeUnavailable,
        isFull: _tabs.isFull,
      ),
    );
    final missing = {
      for (final t in tabs)
        if (_tabs.needsLabel(t)) t.key,
    };
    _finished.retainAll(missing);
    _pending.removeWhere((key, _) => !missing.contains(key));
    _retries.retainAll(missing);
    for (final t in tabs) {
      if (missing.contains(t.key) &&
          !_finished.contains(t.key) &&
          !_pending.containsKey(t.key)) {
        unawaited(_askLabel(t));
      }
    }
  }

  Future<void> _askLabel(HomeTabEntry tab, {bool retry = false}) async {
    final key = tab.key;
    final token = _pending[key] = Object();
    bool current() =>
        !isClosed &&
        _pending[key] == token &&
        _tabs.tabs.any((t) => t.key == key && _tabs.needsLabel(t));
    try {
      if (tab.kind == HomeTabKind.community) {
        await _communities?.getCommunity(tab.id, publishIf: current);
      } else {
        await _lists.getList(tab.id, publishIf: current);
      }
    } on NetworkException {
      if (!retry && current()) {
        _retries.add(key);
        if (_network?.online != false) {
          _timer ??= Timer(const Duration(seconds: 2), _retryMissing);
        }
        return;
      }
    } on AppException {
      // Access failures keep the neutral label.
    }
    if (_pending[key] == token) {
      _pending.remove(key);
      _finished.add(key);
      _sync();
    }
  }

  /// Shows [key] ([kFollowingTabKey] or a pinned tab's key).
  void select(String key) {
    _appliedInitialTab = true;
    if (key == state.selectedKey) return;
    if (key != kFollowingTabKey && !state.tabs.any((t) => t.key == key)) return;
    emit(state.copyWith(selectedKey: key));
  }

  Future<AppException?> pin(HomeTabKind kind, String id, String title) =>
      _run(() => _tabs.pin(kind, id, title: title));

  Future<AppException?> unpin(HomeTabEntry tab) =>
      _run(() => _tabs.unpin(tab.kind, tab.id));

  Future<AppException?> reorder(int oldIndex, int newIndex) =>
      _run(() => _tabs.reorder(oldIndex, newIndex));

  Future<AppException?> _run(Future<void> Function() action) async {
    final done = action();
    // The repository applied the change at once: show it, and "saving".
    _sync();
    try {
      await done;
      return null;
    } on AppException catch (error) {
      return error;
    } finally {
      _sync();
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    unawaited(_connection?.cancel());
    unawaited(_sub.cancel());
    return super.close();
  }
}
