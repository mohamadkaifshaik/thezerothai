import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../communities/data/communities_repository.dart';
import '../../data/home_tabs_repository.dart';
import '../../data/lists_repository.dart';
import '../../domain/home_tab_entry.dart';
import 'home_tabs_state.dart';

/// The pinned Home tabs for the tab bar and "Manage pinned" over
/// [HomeTabsRepository] (the only SetHomeTabs caller).
///
/// - Mirrors the repository's `changes` (0 RPCs); the selected tab is kept by
///   key, so a reorder never changes what is shown, and an unpinned or hidden
///   selected tab falls back to Following.
/// - A community tab with no known name (the server sends none) costs one
///   `GetCommunity`, once per community per cubit, likewise.
/// - A list tab with no known name (another user's list on a new device) costs
///   one `GetList`, once per list per cubit; the name then arrives through the
///   repository's own header feed. A failed call leaves the neutral label.
/// - [pin] / [unpin] / [reorder] return the failure (or null) like
///   `ListDetailCubit.togglePin`; the repository has already rolled back.
class HomeTabsCubit extends Cubit<HomeTabsState> {
  HomeTabsCubit({
    required HomeTabsRepository tabs,
    required ListsRepository lists,
    CommunitiesRepository? communities,
  }) : _tabs = tabs,
       _lists = lists,
       _communities = communities,
       _preferFirstPinnedOnEmpty = _consumeSelectFirstPinned(tabs),
       super(const HomeTabsState()) {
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
  final Set<String> _asked = {};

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
    for (final t in tabs) {
      if (_tabs.needsLabel(t) && _asked.add(t.key)) unawaited(_askLabel(t));
    }
  }

  Future<void> _askLabel(HomeTabEntry tab) async {
    try {
      if (tab.kind == HomeTabKind.community) {
        // The header feed names the tab (HomeTabsRepository.noteCommunityInfo).
        await _communities?.getCommunity(tab.id);
      } else {
        await _lists.getList(tab.id);
      }
    } on AppException {
      // The neutral label stays; the tab itself shows the real state.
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
    unawaited(_sub.cancel());
    return super.close();
  }
}
