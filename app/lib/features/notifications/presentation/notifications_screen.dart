import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pbenum.dart' show BeaconStatus;
import '../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/primitives/layout/nested_tab_page.dart';
import '../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../shared/widgets/post/card/timeline_gap_row.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../posts/data/posts_repository.dart';
import '../data/hidden_actors.dart';
import '../data/notifications_repository.dart';
import '../data/notifications_store.dart' show NotificationEntry;
import '../domain/notification_lines.dart';
import '../domain/notification_location.dart';
import '../domain/notifications_feature_flag.dart';
import 'bloc/follow_back_cubit.dart';
import 'bloc/join_requests_cubit.dart';
import 'bloc/notifications_cubit.dart';
import 'bloc/push_cubit.dart';
import 'bloc/unread_badge_cubit.dart';
import 'notification_subjects.dart';
import 'notifications_error_messages.dart';
import 'widgets/follow_back_button.dart';
import 'widgets/follow_requests_row.dart';
import 'widgets/join_request_answer.dart';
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
  const NotificationsScreen({super.key, this.clock = DateTime.now});

  /// What time it is, for the days and ages of the rows.
  final DateTime Function() clock;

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
      child: _NotificationsView(clock: clock),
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
    if (plans) NotificationsTab.plans,
    NotificationsTab.mentions,
  ];
}

/// The tab last open, kept with the repository for the session.
class _LastTab {
  NotificationsTab? tab;
}

final _lastTabs = Expando<_LastTab>('notifications_last_tab');

_LastTab _lastTabOf(NotificationsRepository repo) {
  final existing = _lastTabs[repo];
  if (existing != null) return existing;
  final created = _LastTab();
  _lastTabs[repo] = created;
  try {
    repo.addSessionResetListener(() => created.tab = null);
  } catch (_) {}
  return created;
}

class _NotificationsView extends StatefulWidget {
  const _NotificationsView({required this.clock});

  final DateTime Function() clock;

  @override
  State<_NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<_NotificationsView>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final ScrollController _controller = ScrollController();
  TabController? _tabController;
  List<NotificationsTab> _tabs = const [NotificationsTab.all];
  late DateTime _now = widget.clock();
  bool _tickerEnabled = true;

  /// The posts and plans the rows are about.
  late final NotificationSubjects _subjects = NotificationSubjects(
    notifications: context.read<NotificationsRepository>(),
    posts: context.read<PostsRepository?>(),
    beacons: context.read<BeaconsRepository?>(),
    onUnexpectedError: context.read<UnexpectedErrorReporter>(),
  );

  /// The requests to join the viewer's plans (made on first use).
  JoinRequestsCubit? _joinRequestsCubit;
  JoinRequestsCubit? get _joinRequests {
    final beacons = context.read<BeaconsRepository?>();
    return beacons == null
        ? null
        : _joinRequestsCubit ??= JoinRequestsCubit(repository: beacons);
  }

  Future<void> _refresh(NotificationsCubit cubit) {
    final now = widget.clock();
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
    _subjects.dispose();
    _joinRequestsCubit?.close();
    _followBackCubit?.close();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!_restoredTab) {
      _restoredTab = true;
      final saved = _lastTabOf(context.read<NotificationsRepository>()).tab;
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
      _lastTabOf(context.read<NotificationsRepository>()).tab = next;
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
      final now = widget.clock();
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
        _lastTabOf(context.read<NotificationsRepository>()).tab = next;
        setState(() => _showTab(next));
      },
      tabs: [for (final t in tabs) AppTab(label: t.label)],
    );
    // A feature turned on after a page landed (a GetMe refresh): ask for what
    // is already loaded. Deduplicated, and never again for a failed ask (only
    // a new page retries those), so a later build costs nothing.
    final loaded = cubit.state;
    if (!loaded.refreshing && loaded.entries.isNotEmpty) {
      _resolve(
        loaded.entries,
        followBack: followBack,
        plans: plans,
        retryFailed: false,
      );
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
                    // The requests have a row of their own in the list while
                    // one of them is loaded.
                    if (pageTab == NotificationsTab.all &&
                        !state.entries.any(_asksToFollow))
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
          // Once a page has landed, one batched ask of each kind for its new
          // rows; never one per row.
          listenWhen: _pageLanded,
          listener: (context, state) =>
              _resolve(state.entries, followBack: followBack, plans: plans),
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
                    showAccountAvatar: false,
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
                    showAccountAvatar: false,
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

  static bool _asksToFollow(NotificationEntry entry) =>
      entry.value?.type == NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST;

  /// Reads what the rows need beyond themselves.
  void _resolve(
    List<NotificationEntry> entries, {
    required bool followBack,
    required bool plans,
    bool retryFailed = true,
  }) {
    if (followBack) {
      unawaited(_followBack.resolve(entries, retryFailed: retryFailed));
    }
    if (plans) {
      unawaited(_joinRequests?.resolve(entries, retryFailed: retryFailed));
    }
    unawaited(_subjects.resolve(entries, plans: plans));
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
        child = const _LoadingRows();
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
                  AppPillButton(
                    label: 'Look through older notifications',
                    variant: AppButtonVariant.text,
                    onPressed: state.loadingMore ? null : cubit.loadMore,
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
    final lines = notificationLines(entries, _now);
    return [
      _inset(
        inset,
        SliverList.builder(
          itemCount: lines.length,
          findChildIndexCallback: (key) {
            if (key is! ValueKey<String>) return null;
            final index = lines.indexWhere(
              (l) => 'notification-${l.entry.itemKey}' == key.value,
            );
            return index < 0 ? null : index;
          },
          itemBuilder: (context, index) {
            final line = lines[index];
            final entry = line.entry;
            final key = ValueKey('notification-${entry.itemKey}');
            final n = line.notification;
            if (n == null) {
              return TimelineGapRow(
                key: key,
                noun: 'notifications',
                loading: state.loadingGapKey == entry.itemKey,
                onTap: () => cubit.fillGap(entry.itemKey),
              );
            }
            final unread = isNew(
              n.hasCreatedAt() ? n.createdAt.toDateTime() : null,
            );
            return Column(
              key: key,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (line.header case final day?) _DayHeader(day: day),
                _row(n, unread: unread, followBack: followBack, plans: plans),
              ],
            );
          },
        ),
      ),
      _inset(inset, SliverToBoxAdapter(child: _footer(cubit, state))),
    ];
  }

  Widget _row(
    pb.Notification n, {
    required bool unread,
    required bool followBack,
    required bool plans,
  }) {
    final location = notificationLocation(
      type: notificationTypeWire(n.type),
      postId: n.postId,
      actorId: n.actor.userId,
      beaconId: n.beaconId,
      communityId: n.communityId,
    );
    Widget row({JoinRequest? request, Widget? action}) => ListenableBuilder(
      listenable: _subjects,
      builder: (context, _) {
        final subject = _subjects.of(n, plans: plans);
        final over = switch (subject?.plan?.beacon.status) {
          BeaconStatus.BEACON_STATUS_CANCELLED ||
          BeaconStatus.BEACON_STATUS_ENDED => true,
          _ => false,
        };
        final note = request?.note ?? '';
        return NotificationRow(
          notification: n,
          unread: unread,
          now: _now,
          subject: subject,
          detail: note.isEmpty ? null : '\u201C$note\u201D',
          onTap: () {
            if (location != null) context.push(location);
          },
          // Nothing left to answer once the plan is over.
          action: request != null && over ? null : action,
        );
      },
    );
    final requests = plans ? _joinRequests : null;
    if (joinRequestOf(n) case final key? when requests != null) {
      return BlocSelector<
        JoinRequestsCubit,
        Map<JoinRequestKey, JoinRequest>,
        JoinRequest?
      >(
        bloc: requests,
        selector: (state) => state[key],
        builder: (context, request) => row(
          request: request,
          action: request?.status == JoinRequestStatus.closed
              ? null
              : JoinRequestAnswer(
                  requests: requests,
                  requestKey: key,
                  handle: n.actor.handle,
                ),
        ),
      );
    }
    if (n.type == NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST) {
      return row(action: const ReviewFollowRequests());
    }
    final actor = followBack ? followBackActorOf(n) : null;
    return row(
      action: actor == null
          ? null
          : FollowBackSlot(
              key: ValueKey('follow-back-$actor'),
              cubit: _followBack,
              actorId: actor,
            ),
    );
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
          child: AppPillButton(
            label: "Couldn't load more. Retry",
            variant: AppButtonVariant.text,
            onPressed: cubit.retryLoadMore,
          ),
        ),
      );
    }
    return const SizedBox(height: AppSpacing.lg);
  }
}

/// Rows shaped like notifications while the first page loads.
class _LoadingRows extends StatelessWidget {
  const _LoadingRows();

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    semanticsLabel: 'Loading notifications',
    child: Column(
      children: [
        for (var i = 0; i < 6; i++)
          const AppSkeletonRow(
            avatarSize: 44,
            barWidths: [0.7, 0.5],
            gap: 14,
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.smd,
            ),
          ),
      ],
    ),
  );
}

/// "Today", "This week", "Earlier": where a part of the list starts.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day});

  final NotificationDay day;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.md,
      6,
    ),
    child: Semantics(
      header: true,
      child: Text(
        day.label,
        style: AppTextStyles.dzSubtitle(Theme.of(context))
            .copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );
}
