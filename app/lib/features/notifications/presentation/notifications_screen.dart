import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../core/widgets/states/app_tap_area.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/primitives/layout/nested_tab_page.dart';
import '../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../shared/widgets/post/card/timeline_gap_row.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacon_text_rules.dart' show isBeaconId;
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../posts/data/posts_repository.dart';
import '../data/hidden_actors.dart';
import '../data/notifications_repository.dart';
import '../data/notifications_store.dart' show NotificationEntry;
import '../domain/notification_location.dart';
import '../domain/notifications_feature_flag.dart';
import 'bloc/follow_back_cubit.dart';
import 'bloc/notifications_cubit.dart';
import 'bloc/push_cubit.dart';
import 'bloc/unread_badge_cubit.dart';
import 'notifications_error_messages.dart';
import 'widgets/follow_back_button.dart';
import 'widgets/follow_requests_row.dart';
import 'widgets/notification_row.dart';
import 'widgets/push_opt_in_card.dart';
import 'widgets/notification_settings_action.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';

/// `/notifications`: the cached list renders at once, one
/// throttled `since_token` refresh follows, and opening it marks everything
/// seen (once per refresh). With the `notifications` flag off, the Phase 0
/// placeholder shows (the route also redirects away).
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!isFeatureEnabled(context, kFeatureNotifications)) {
      return Scaffold(
        appBar: const AppPageBar(title: 'Notifications'),
        body: const Center(
          child: AppEmptyView(
            icon: Icons.notifications_none,
            title: "Notifications aren't available yet",
          ),
        ),
      );
    }
    return BlocProvider<NotificationsCubit>(
      create: (context) => NotificationsCubit(
        repository: context.read<NotificationsRepository>(),
        badge: context.read<UnreadBadgeCubit>(),
        onUnexpectedError: context.read<UnexpectedErrorReporter>(),
        hiddenActors: context.read<NotificationHiddenActors?>(),
      )..load(),
      child: const _NotificationsView(),
    );
  }
}

/// A filtered tab with fewer rows than this fetches older pages on its own
/// (P1-10), at most [kFilteredTabAutoPages] per visit.
const kFilteredTabMinRows = 10;
const kFilteredTabAutoPages = 3;

/// The tabs of `/notifications`. Plans and Mentions filter the loaded rows;
/// a sparse one fetches a few older pages of the same list (P1-10).
enum NotificationsTab {
  all('All'),
  plans('Plans'),
  mentions('Mentions');

  const NotificationsTab(this.label);

  final String label;
}

/// The tabs the caller sees: Plans only with `beacons` on (the screen itself
/// needs `notifications`). One order on every width band, so rotating a
/// tablet or resizing a window never reorders the tabs under the viewer.
List<NotificationsTab> notificationsTabsFor(BuildContext context) {
  final plans = isFeatureEnabled(context, kFeatureBeacons);
  return [
    NotificationsTab.all,
    NotificationsTab.mentions,
    if (plans) NotificationsTab.plans,
  ];
}

class _NotificationsUiCache {
  static const int _maxSubjectEntries = 250;

  NotificationsTab? lastTab;
  final Map<(bool, String), String?> subjects = {};

  void clear() {
    lastTab = null;
    subjects.clear();
  }

  void rememberSubject(bool isPlan, String id, String? text) {
    final key = (isPlan, id);
    if (!subjects.containsKey(key) && subjects.length >= _maxSubjectEntries) {
      subjects.remove(subjects.keys.first);
    }
    subjects[key] = text;
  }
}

final _notificationsUiCaches = Expando<_NotificationsUiCache>(
  'notifications_ui_cache',
);

_NotificationsUiCache _uiCacheFor(NotificationsRepository repo) {
  final existing = _notificationsUiCaches[repo];
  if (existing != null) return existing;
  final created = _NotificationsUiCache();
  _notificationsUiCaches[repo] = created;
  try {
    repo.addSessionResetListener(created.clear);
  } catch (_) {}
  return created;
}

class _NotificationsView extends StatefulWidget {
  const _NotificationsView();

  @override
  State<_NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<_NotificationsView>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final ScrollController _controller = ScrollController();
  TabController? _tabController;
  List<NotificationsTab> _tabs = const [NotificationsTab.all];
  late DateTime _now = DateTime.now();
  bool _tickerEnabled = true;

  /// Notifies rows when a batch of subject excerpts finishes resolving.
  final ValueNotifier<int> _subjectVersion = ValueNotifier<int>(0);

  // In-flight subject keys so concurrent page landings never duplicate RPCs.
  final Set<(bool, String)> _subjectsInFlight = {};

  static const int _kSubjectBatchConcurrency = 4;

  (bool, String)? _subjectKeyOf(pb.Notification notification, bool plans) {
    final type = notification.type;
    if (type == NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST ||
        type == NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED) {
      final id = notification.beaconId;
      if (!plans || !isBeaconId(id)) return null;
      return (true, id);
    }
    if (type == NotificationType.NOTIFICATION_TYPE_REPLY ||
        type == NotificationType.NOTIFICATION_TYPE_MENTION ||
        type == NotificationType.NOTIFICATION_TYPE_LIKE) {
      final id = notification.postId;
      if (id.isEmpty) return null;
      return (false, id);
    }
    return null;
  }

  /// Resolves missing subject excerpts for [entries] in bounded concurrent
  /// batches when a page lands (matching [_followBack.resolve]), instead of
  /// firing N+1 RPCs from `SliverList.builder`'s `itemBuilder`.
  Future<void> _resolveSubjects(
    List<NotificationEntry> entries, {
    required bool plans,
  }) async {
    if (!mounted) return;
    final uiCache = _uiCacheFor(context.read<NotificationsRepository>());
    final postsRepo = context.read<PostsRepository?>();
    final beaconsRepo = context.read<BeaconsRepository?>();
    final reportError = context.read<UnexpectedErrorReporter>();
    final pending = <(bool, String)>[];
    final seen = <(bool, String)>{};
    for (final entry in entries) {
      final n = entry.value;
      if (n == null) continue;
      final key = _subjectKeyOf(n, plans);
      if (key == null || !seen.add(key)) continue;
      if (uiCache.subjects.containsKey(key) ||
          _subjectsInFlight.contains(key)) {
        continue;
      }
      if (key.$1 && beaconsRepo == null) continue;
      if (!key.$1 && postsRepo == null) continue;
      pending.add(key);
    }
    if (pending.isEmpty) return;
    _subjectsInFlight.addAll(pending);
    for (var i = 0; i < pending.length; i += _kSubjectBatchConcurrency) {
      if (!mounted) break;
      final chunk = pending.sublist(
        i,
        (i + _kSubjectBatchConcurrency).clamp(0, pending.length),
      );
      var updated = false;
      await Future.wait([
        for (final key in chunk)
          _readSubject(
            uiCache,
            key.$1,
            key.$2,
            reportError,
            key.$1
                ? () async =>
                      (await beaconsRepo!.getBeacon(key.$2)).beacon.title
                : () async => (await postsRepo!.getPost(key.$2)).post.text,
          ).then((changed) {
            if (changed) updated = true;
          }),
      ]);
      if (mounted && updated) {
        _subjectVersion.value++;
      }
    }
  }

  Future<bool> _readSubject(
    _NotificationsUiCache uiCache,
    bool isPlan,
    String id,
    UnexpectedErrorReporter reportError,
    Future<String> Function() read,
  ) async {
    final key = (isPlan, id);
    try {
      final text = (await read()).trim().replaceAll(RegExp(r'\s+'), ' ');
      final resolved = text.isEmpty ? null : text;
      uiCache.rememberSubject(isPlan, id, resolved);
      return true;
    } on AppException {
      // Cache null so a deleted/inaccessible post or plan is not hammered on
      // subsequent page landings within the session.
      uiCache.rememberSubject(isPlan, id, null);
      return false;
    } catch (error, stack) {
      reportError(error, stack);
      return false;
    } finally {
      _subjectsInFlight.remove(key);
    }
  }

  Future<void> _refresh(NotificationsCubit cubit) {
    final now = DateTime.now();
    if (now.difference(_now) >= const Duration(seconds: 60)) {
      setState(() => _now = now);
    }
    return cubit.refresh();
  }

  /// A filter of the loaded rows, no extra RPC. A tab that goes away (Plans
  /// when `beacons` turns off) falls back to All.
  NotificationsTab _tab = NotificationsTab.all;
  bool _restoredTab = false;

  /// P1-10: older pages fetched on their own for the filtered tab on show,
  /// so Plans or Mentions is not near-empty while matching rows sit a page
  /// or two back. At most [kFilteredTabAutoPages] per visit to a tab (a
  /// switch of tab starts a new visit); a failed page stops it.
  int _autoPages = 0;
  NotificationsTab? _autoPagesTab;
  bool _autoPageScheduled = false;

  /// F14: the relationship to each follow row's actor, one batched
  /// `GetRelationships` per page (made on first use, with `graph` on).
  FollowBackCubit? _followBackCubit;
  FollowBackCubit get _followBack => _followBackCubit ??= FollowBackCubit(
    graph: context.read<GraphRepository>(),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController
      ?..removeListener(_onTabChanged)
      ..dispose();
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    _subjectVersion.dispose();
    _followBackCubit?.close();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!_restoredTab) {
      _restoredTab = true;
      final saved = _uiCacheFor(context.read<NotificationsRepository>())
          .lastTab;
      if (saved != null) _tab = saved;
    }
  }

  void _syncTabController(List<NotificationsTab> tabs) {
    final same =
        _tabController != null &&
        _tabs.length == tabs.length &&
        [for (var i = 0; i < tabs.length; i++) _tabs[i] == tabs[i]]
            .every((e) => e);
    if (same) return;
    _tabs = tabs;
    final initial = tabs.contains(_tab) ? tabs.indexOf(_tab) : 0;
    _tab = tabs[initial];
    _tabController
      ?..removeListener(_onTabChanged)
      ..dispose();
    _tabController = TabController(
      length: tabs.length,
      vsync: this,
      initialIndex: initial,
    )..addListener(_onTabChanged);
  }

  void _onTabChanged() {
    final controller = _tabController;
    if (controller == null || controller.indexIsChanging) return;
    final next = _tabs[controller.index];
    if (next != _tab) {
      _uiCacheFor(context.read<NotificationsRepository>()).lastTab = next;
      setState(() => _showTab(next));
    }
  }

  bool _onTabScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final metrics = notification.metrics;
    if (metrics.maxScrollExtent > 0 &&
        metrics.pixels >= kPrefetchFraction * metrics.maxScrollExtent) {
      unawaited(context.read<NotificationsCubit>().loadMore());
    }
    return false;
  }

  /// Whether a page of rows has landed between [a] and [b] (the cache, a
  /// refresh, an older page, a filled gap): F14 asks once for its new follow
  /// actors, never while a fetch is still running.
  static bool _pageLanded(NotificationsState a, NotificationsState b) =>
      !b.refreshing &&
      !b.loadingMore &&
      b.loadingGapKey == null &&
      (!identical(a.entries, b.entries) ||
          a.refreshing != b.refreshing ||
          a.loadingMore != b.loadingMore ||
          a.loadingGapKey != b.loadingGapKey);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Resume only: never poll in the background or on a timer, and never
    // churn covered routes or clear cached subjects on shade dismissal.
    if (state == AppLifecycleState.resumed && mounted && _tickerEnabled) {
      final now = DateTime.now();
      if (now.difference(_now) >= const Duration(seconds: 60)) {
        setState(() => _now = now);
      }
      unawaited(context.read<NotificationsCubit>().refreshIfStale());
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.maxScrollExtent > 0 &&
        position.pixels >= kPrefetchFraction * position.maxScrollExtent) {
      unawaited(context.read<NotificationsCubit>().loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NotificationsCubit>();
    final tabs = notificationsTabsFor(context);
    _syncTabController(tabs);
    final tabController = _tabController!;
    final followBack = isGraphEnabled(context);
    final plans = isFeatureEnabled(context, kFeatureBeacons);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final tabBar = AppTabBar(
      style: AppTabBarStyle.primary,
      controller: tabController,
      semanticLabel: 'Notifications timelines',
      selectedIndex: tabController.index,
      onChanged: (index) {
        tabController.animateTo(
          index,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : null,
        );
        final next = tabs[index];
        _uiCacheFor(context.read<NotificationsRepository>()).lastTab = next;
        setState(() => _showTab(next));
      },
      tabs: [for (final t in tabs) AppTab(label: t.label)],
    );
    // F14 turned on after a page landed (a GetMe refresh): ask for what is
    // already loaded, so no reserved line waits forever. Deduplicated, and
    // never again for a failed actor (only a new page retries those), so a
    // later build costs nothing.
    if (followBack) {
      final loaded = cubit.state;
      if (!loaded.refreshing && loaded.entries.isNotEmpty) {
        unawaited(_followBack.resolve(loaded.entries, retryFailed: false));
      }
    }
    if (phone) {
      final loaded = cubit.state;
      if (!loaded.refreshing && loaded.entries.isNotEmpty) {
        unawaited(_resolveSubjects(loaded.entries, plans: plans));
      }
    }
    Widget tabBodyFor(NotificationsTab pageTab) => LayoutBuilder(
      builder: (context, constraints) {
        final inset = ShellGeometry.readableInset(
          context,
          constraints.maxWidth,
        );
        return BlocBuilder<NotificationsCubit, NotificationsState>(
          builder: (context, state) {
            return NotificationListener<ScrollNotification>(
              onNotification: _onTabScroll,
              child: RefreshIndicator(
                onRefresh: () => _refresh(cubit),
                child: CustomScrollView(
                  key: PageStorageKey('notifications-${pageTab.name}'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    _inset(
                      inset,
                      const SliverToBoxAdapter(child: FollowRequestsRow()),
                    ),
                    _inset(
                      inset,
                      const SliverToBoxAdapter(
                        child: PushOptInCard(
                          placement: PushOptInPlacement.notifications,
                        ),
                      ),
                    ),
                    if (state.notice != null)
                      _inset(
                        inset,
                        SliverToBoxAdapter(
                          child: AppNoticeBanner(
                            message: notificationsNoticeMessage(state.notice!),
                            onRetry: noticeCanRetry(state.notice!)
                                ? () => _refresh(cubit)
                                : null,
                          ),
                        ),
                      ),
                    ..._body(
                      context,
                      cubit,
                      state,
                      inset,
                      pageTab,
                      followBack,
                      plans,
                    ),
                    const ShellBottomInsetSliver(),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    final pager = TabBarView(
      controller: tabController,
      children: [
        for (final (i, t) in tabs.indexed)
          NestedTabPage(
            key: ValueKey(t),
            tabs: tabController,
            index: i,
            child: tabBodyFor(t),
          ),
      ],
    );
    return MultiBlocListener(
      listeners: [
        BlocListener<PushCubit, PushState>(
          // An FCM nudge while the screen is visible: one throttled refresh.
          listenWhen: (a, b) => _tickerEnabled && b.received > a.received,
          listener: (context, _) => cubit.refreshOnPush(),
        ),
        BlocListener<NotificationsCubit, NotificationsState>(
          // F14 (`graph` on): once a page has landed, one batched ask for
          // its new follow actors.
          listenWhen: (a, b) => followBack && _pageLanded(a, b),
          listener: (context, state) =>
              unawaited(_followBack.resolve(state.entries)),
        ),
        BlocListener<NotificationsCubit, NotificationsState>(
          // Phone layout shows subject excerpts: batch-resolve once per landed
          // page instead of firing N+1 RPCs from itemBuilder.
          listenWhen: (a, b) => phone && _pageLanded(a, b),
          listener: (context, state) =>
              unawaited(_resolveSubjects(state.entries, plans: plans)),
        ),
      ],
      child: Scaffold(
        body: phone
            ? NestedScrollView(
                floatHeaderSlivers: true,
                headerSliverBuilder: (context, _) => [
                  AppTopBar.sliver(
                    style: AppTopBarStyle.primary,
                    title: 'Notifications',
                    actions: const [NotificationSettingsAction()],
                    bottom: Material(child: tabBar),
                    bottomHeight: AppTabBar.heightFor(
                      context,
                      style: AppTabBarStyle.primary,
                    ),
                  ),
                ],
                body: pager,
              )
            : NestedScrollView(
                floatHeaderSlivers: true,
                controller: _controller,
                headerSliverBuilder: (context, _) => [
                  AppTopBar.sliver(
                    style: AppTopBarStyle.primary,
                    title: 'Notifications',
                    actions: const [NotificationSettingsAction()],
                    divider: false,
                  ),
                  AppPinnedTabBarSliver(
                    style: AppTabBarStyle.primary,
                    child: tabBar,
                  ),
                ],
                body: pager,
              ),
      ),
    );
  }

  /// Shows [next]: a new visit, with its own [kFilteredTabAutoPages].
  void _showTab(NotificationsTab next) {
    _tab = next;
    _autoPagesTab = null;
  }

  /// Fetches one more page after this frame when the filtered [tab] shows
  /// fewer than [kFilteredTabMinRows] rows and its visit has pages left.
  void _autoPage(
    NotificationsCubit cubit,
    NotificationsState state,
    NotificationsTab tab,
    int shown,
  ) {
    // The pager can build a tab beside the shown one: only the shown counts.
    if (tab != _tab) return;
    if (_autoPagesTab != tab) {
      _autoPagesTab = tab;
      _autoPages = 0;
    }
    if (_autoPageScheduled ||
        shown >= kFilteredTabMinRows ||
        _autoPages >= kFilteredTabAutoPages ||
        !state.hasMore ||
        state.loadingMore ||
        state.refreshing ||
        state.loadMoreFailed) {
      return;
    }
    _autoPageScheduled = true;
    _autoPages++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoPageScheduled = false;
      if (!mounted || _tab != tab) return;
      unawaited(cubit.loadMore());
    });
  }

  Widget _inset(double inset, Widget sliver) => SliverPadding(
    padding: EdgeInsets.symmetric(horizontal: inset),
    sliver: sliver,
  );

  List<Widget> _body(
    BuildContext context,
    NotificationsCubit cubit,
    NotificationsState state,
    double inset,
    NotificationsTab tab,
    bool followBack,
    bool plans,
  ) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    if (!state.hasNotifications) {
      final Widget child;
      if (state.status == NotificationsStatus.error && state.error != null) {
        child = AppErrorView(error: state.error!, onRetry: cubit.refresh);
      } else if (state.status == NotificationsStatus.loading) {
        child = const PostListSkeleton(
          semanticsLabel: 'Loading notifications',
          indentBody: true,
        );
      } else {
        child = _empty(tab, phone: phone);
      }
      return [_inset(inset, SliverToBoxAdapter(child: child))];
    }
    // Plans and Mentions filter the loaded rows (gap markers stay so a gap
    // can still be filled); a sparse filter fetches a few older pages.
    final bool Function(NotificationType)? filter = switch (tab) {
      NotificationsTab.all => null,
      NotificationsTab.plans => isPlanType,
      NotificationsTab.mentions => isMentionType,
    };
    final entries = filter == null
        ? state.entries
        : [
            for (final e in state.entries)
              if (e.isGap || filter(e.value!.type)) e,
          ];
    if (filter != null) {
      _autoPage(cubit, state, tab, entries.where((e) => !e.isGap).length);
    }
    if (filter != null && !entries.any((e) => !e.isGap)) {
      final empty = _empty(tab, phone: phone);
      return [
        _inset(
          inset,
          SliverToBoxAdapter(
            child: Column(
              children: [
                empty,
                if (state.hasMore)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, AppSpacing.minTapTarget),
                    ),
                    onPressed: state.loadingMore ? null : cubit.loadMore,
                    child: const Text('Look through older notifications'),
                  ),
              ],
            ),
          ),
        ),
      ];
    }
    final since = state.highlightSince;
    bool isNew(DateTime? created) =>
        created != null && (since == null || created.isAfter(since));
    final firstNew = phone
        ? entries.indexWhere((entry) {
            final item = entry.value;
            return item != null &&
                item.hasCreatedAt() &&
                isNew(item.createdAt.toDateTime());
          })
        : -1;
    final firstEarlier = phone
        ? entries.indexWhere((entry) {
            final item = entry.value;
            return item != null &&
                !isNew(
                  item.hasCreatedAt() ? item.createdAt.toDateTime() : null,
                );
          })
        : -1;
    return [
      _inset(
        inset,
        SliverList.builder(
          itemCount: entries.length,
          findChildIndexCallback: (key) {
            if (key is! ValueKey<String>) return null;
            final index = entries.indexWhere(
              (e) => 'notification-${e.itemKey}' == key.value,
            );
            return index < 0 ? null : index;
          },
          itemBuilder: (context, index) {
            final entry = entries[index];
            final key = ValueKey('notification-${entry.itemKey}');
            if (entry.isGap) {
              return TimelineGapRow(
                key: key,
                noun: 'notifications',
                loading: state.loadingGapKey == entry.itemKey,
                onTap: () => cubit.fillGap(entry.itemKey),
              );
            }
            final n = entry.value!;
            final created = n.hasCreatedAt() ? n.createdAt.toDateTime() : null;
            final unread = isNew(created);
            final location = notificationLocation(
              type: notificationTypeWire(n.type),
              postId: n.postId,
              actorId: n.actor.userId,
              beaconId: n.beaconId,
              communityId: n.communityId,
            );
            final followBackActor = followBack ? followBackActorOf(n) : null;
            final subjectKey = phone ? _subjectKeyOf(n, plans) : null;
            final uiCache = subjectKey == null
                ? null
                : _uiCacheFor(context.read<NotificationsRepository>());
            Widget row([String? subjectText]) => NotificationRow(
              notification: n,
              unread: unread,
              now: _now,
              subjectText: subjectText,
              onTap: () {
                if (location != null) context.push(location);
              },
              action:
                  plans &&
                      n.type ==
                          NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST
                  ? _ReviewRequest(beaconId: n.beaconId, phone: phone)
                  : followBackActor == null
                  ? null
                  : FollowBackSlot(
                      key: ValueKey('follow-back-$followBackActor'),
                      cubit: _followBack,
                      actorId: followBackActor,
                    ),
            );
            return Column(
              key: key,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (index == firstNew || index == firstEarlier)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        14,
                        AppSpacing.md,
                        AppSpacing.xs,
                      ),
                      child: Semantics(
                        header: true,
                        child: Text(
                          index == firstNew ? 'NEW' : 'EARLIER',
                          style: AppTextStyles.dzCaps(Theme.of(context))
                              .copyWith(height: 16 / 13),
                        ),
                      ),
                    ),
                  ),
                if (subjectKey == null)
                  row()
                else if (uiCache!.subjects.containsKey(subjectKey))
                  row(uiCache.subjects[subjectKey])
                else
                  ValueListenableBuilder<int>(
                    valueListenable: _subjectVersion,
                    builder: (context, _, _) =>
                        row(uiCache.subjects[subjectKey]),
                  ),
                if (!phone) const Divider(height: 1),
              ],
            );
          },
        ),
      ),
      _inset(inset, SliverToBoxAdapter(child: _footer(cubit, state))),
    ];
  }

  Widget _empty(NotificationsTab tab, {required bool phone}) {
    final (icon, title, subtitle) = switch (tab) {
      NotificationsTab.all => (
        Icons.notifications_none,
        'No notifications yet',
        'New followers, mentions and replies will show up here.',
      ),
      NotificationsTab.mentions => (
        Icons.alternate_email,
        'No mentions yet',
        'When someone mentions you or replies to you, it will show up here.',
      ),
      NotificationsTab.plans => (
        Icons.event_outlined,
        'No plan updates yet',
        'When someone asks to join your plan, or a plan you joined changes, '
            'it will show up here.',
      ),
    };
    if (!phone) {
      return AppEmptyView(icon: icon, title: title, subtitle: subtitle);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 60),
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Column(
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyles.dzScreenTitleZ(theme).copyWith(
                  fontSize: AppFontSize.heading,
                  height: 1.2,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: AppTextStyles.dzBodyReply(theme)
                    .copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _footer(NotificationsCubit cubit, NotificationsState state) {
    if (state.loadingMore) {
      return const AppLoadMoreFooter.loading();
    }
    if (state.loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Center(
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.minTapTarget),
            ),
            onPressed: cubit.retryLoadMore,
            child: const Text("Couldn't load more. Retry"),
          ),
        ),
      );
    }
    return const SizedBox(height: AppSpacing.lg);
  }
}

/// "Review" on a join request (the mock's primary pill): opens the plan's
/// People page, where the request is answered. Nothing for a malformed id,
/// as the row's own tap opens nothing then.
class _ReviewRequest extends StatelessWidget {
  const _ReviewRequest({required this.beaconId, required this.phone});

  final String beaconId;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    if (!isBeaconId(beaconId)) return const SizedBox.shrink();
    void openRequest() => context.push(AppRouter.planPeoplePath(beaconId));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: phone
          ? AppTapArea(
              child: TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: theme.brightness == Brightness.light
                      ? AppPalette.navy
                      : colors.primaryContainer,
                  foregroundColor: theme.brightness == Brightness.light
                      ? AppPalette.white
                      : colors.onPrimaryContainer,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                  textStyle: AppTextStyles.dzCount(theme).copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [],
                  ),
                ),
                onPressed: openRequest,
                child: const Text('Review request'),
              ),
            )
          : AppPillButton(
              label: 'Review request',
              variant: AppButtonVariant.navy,
              compact: true,
              onPressed: openRequest,
            ),
    );
  }
}
