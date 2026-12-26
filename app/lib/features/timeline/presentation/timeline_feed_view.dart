import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/home_retap_signal.dart';
import '../../../core/widgets/shell/shell_shortcuts.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../shared/media/media_prefetch.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart'
    show PaneWideSliver;
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/post/pending/pending_posts_section.dart';
import '../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../shared/widgets/post/menus/post_moderation_control.dart';
import '../../../shared/widgets/post/menus/post_pin_control.dart';
import '../../engagement/domain/engagement_feature_flag.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../moderation/domain/reports_feature_flag.dart';
import '../../settings/presentation/bloc/data_usage_cubit.dart';
import '../data/timeline_store.dart' show TimelineEntry;
import 'bloc/timeline_cubit.dart';
import 'bloc/timeline_state.dart';
import 'timeline_error_messages.dart';
import 'widgets/feed_post_row.dart';
import 'widgets/keyboard_feed_rows.dart';
import 'widgets/new_posts_pill.dart';
import '../../../shared/widgets/post/card/timeline_gap_row.dart';
import '../../../shared/widgets/primitives/layout/nested_refresh.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import 'widgets/feed_end_marker.dart';

/// How often the foreground tick fires: it re-renders relative times
/// ("5m", no RPC) and asks the cubit for a throttled refresh, which sends at
/// most one request per `kAutoRefreshInterval`. Stopped while backgrounded.
const kFeedTickInterval = Duration(seconds: 30);

/// The scrolling body of a cached feed (Home, profile Posts tab):
/// pull-to-refresh, "N new posts" pill, non-blocking notice, optimistic
/// pending posts, gap rows, infinite scroll and the empty state. It reads the
/// [TimelineCubit] above it and renders everything as slivers, so a screen
/// can put its own [headerSlivers] (the profile header) above the posts.
///
/// - Foreground only: the tick timer stops when the app leaves the
///   foreground and a resume asks for a throttled refresh (no polling).
/// - Cards are rebuilt every tick with a fresh `now`, so "5m" does not go
///   stale while the list stays open.
/// - Post cards open `/post/:id` on tap.
class TimelineFeedView extends StatefulWidget {
  const TimelineFeedView({
    super.key,
    required this.viewerUserId,
    required this.emptyTitle,
    this.emptySubtitle,
    this.endLabel = FeedEndMarker.caughtUp,
    this.emptyAction,
    this.headerSlivers = const [],
    this.showPending = true,
    this.pendingAuthorId,
    this.hideAuthorsOnRelationship = true,
    this.onRelationshipChanged,
    this.newPostsPillTop = kToolbarHeight + NewPostsPill.top,
    this.nested = false,
    this.scrollViewKey,
    this.fillViewport = false,
    this.pinControl,
    this.moderationControl,
    this.hideEmptyState = false,
    this.entriesSliverBuilder,
    this.unavailableView,
    this.active = true,
    this.retapSignal,
    this.communityReferenceStyle = false,
    this.listReferenceStyle = false,
  });

  /// Fires when the viewer taps Home while Home is open (`HomeRetapSignal`).
  /// The active feed answers: scrolled down, it animates to the top (a jump
  /// with reduced motion); already at the top, it refreshes for new posts.
  final HomeRetapSignal? retapSignal;

  final bool communityReferenceStyle;
  final bool listReferenceStyle;

  /// Whether this feed is the one on screen. A feed kept alive behind another
  /// (the Home tabs) passes false: its 30 s tick and resume refresh
  /// stand still, and becoming active again asks once for the throttled
  /// refresh (no RPC when it was refreshed less than 60 s ago).
  final bool active;

  /// What a feed the server calls NOT_FOUND shows (a private or deleted List,
  /// `TimelineState.unavailable`). Null = a plain "unavailable" empty view.
  final Widget? unavailableView;

  final String? viewerUserId;
  final String emptyTitle;
  final String? emptySubtitle;

  /// The line under the last row once there is no next page (the finite
  /// feed's end, [FeedEndMarker]). Null shows no marker.
  final String? endLabel;

  /// An optional call to action under the empty state (a pill button).
  final Widget? emptyAction;

  /// Slivers shown above the posts (they scroll with the feed).
  final List<Widget> headerSlivers;

  /// Show the viewer's optimistic posts above the feed.
  final bool showPending;

  /// Only show pending posts of this author (the own profile); null shows
  /// all (Home).
  final String? pendingAuthorId;

  /// Home hides a post's author after Block/Mute and restores them after
  /// Unblock/Unmute. A profile keeps its posts.
  final bool hideAuthorsOnRelationship;

  /// Also told about every Block/Mute/Unblock/Unmute result.
  final ValueChanged<graph.Relationship>? onRelationshipChanged;

  /// Where the floating "N new posts" pill sits, from the top: just under the
  /// screen's header. It floats, so it never shifts the list.
  final double newPostsPillTop;

  /// Inside a `NestedScrollView` body (the profile tabs): the feed scrolls on
  /// the nested view's inner controller (so the screen's header collapses
  /// with it), starts with a `SliverOverlapInjector`, and leaves pull-to-
  /// refresh to the screen: a body's own `RefreshIndicator` never sees the
  /// overscroll of a nested scroll, so the screen wraps the whole nested view.
  final bool nested;

  /// Key of the scroll view; give a `PageStorageKey` in a nested body so the
  /// tab keeps its offset while another tab is shown.
  final Key? scrollViewKey;

  /// Follow `next_page_token` while the rows do not fill the view (and never
  /// show the empty state while a next page exists). A page can be shorter
  /// than asked, or empty, and still carry a token (the server drops cards
  /// whose embedded author the caller blocks or mutes: the profile Reposts
  /// and Media tabs); a view that is not tall enough to scroll
  /// would never ask for the next page. Home turns it on too: it drops the
  /// posts of muted and blocked authors and stops after a few refill rounds,
  /// so its pages can be short. Off for unfiltered Posts timelines, whose
  /// pages are full. With no row at all, every feed asks for the next page
  /// and shows the skeleton while one exists, whatever this says.
  final bool fillViewport;

  /// Pin / Unpin rows on the viewer's own posts: the own profile
  /// passes one; every other feed leaves it null.
  final PostPinControl? pinControl;

  /// "Remove from Community" rows for a community moderator: only the
  /// community screen passes one.
  final PostModerationControl? moderationControl;

  /// Show nothing instead of the empty state: the profile's Posts tab when
  /// its only post is the one in the Pinned row above.
  final bool hideEmptyState;

  /// Draws the rows as this sliver instead of the post list (the phone
  /// profile's Media grid). Given the visible entries and the pane's width;
  /// null from it keeps the list. The states, paging and refresh around the
  /// rows stay the feed view's own.
  final Widget? Function(
    BuildContext context,
    List<TimelineEntry> entries,
    double paneWidth,
  )?
  entriesSliverBuilder;

  @override
  State<TimelineFeedView> createState() => _TimelineFeedViewState();
}

class _TimelineFeedViewState extends State<TimelineFeedView>
    with WidgetsBindingObserver {
  final ScrollController _controller = ScrollController();

  /// "Show new posts" has a row of its own above the first post. It is made
  /// when the button comes to a feed that is at its top; a feed someone is
  /// reading further down keeps its place, with the button over it.
  bool _newPostsRow = false;

  void _onNewPosts(int count) {
    final room =
        count > 0 && (_newPostsRow || (_scrollPosition?.pixels ?? 0) <= 1);
    if (room != _newPostsRow) setState(() => _newPostsRow = room);
  }

  Timer? _ticker;
  late DateTime _now = DateTime.now();
  final FeedKeyboardRows _keyboardRows = FeedKeyboardRows();
  ShellFeedSignal? _feedSignal;
  ShellKeyboardSignal? _topSignal;

  @override
  void initState() {
    super.initState();
    _newPostsRow = context.read<TimelineCubit>().state.newPosts > 0;
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onScroll);
    widget.retapSignal?.addListener(_onRetap);
    _startTicker();
    // A lazily mounted profile page may receive an already-loaded cubit.
    // Follow its remaining cursor after the first layout as well as after
    // later state changes, so short/empty filtered pages cannot get stuck.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fillIfShort());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    widget.retapSignal?.removeListener(_onRetap);
    _feedSignal?.removeListener(_onFeedKey);
    _topSignal?.removeListener(_onTopKey);
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = ShellKeyboardScope.maybeOf(context);
    final signal = scope?.feed;
    if (!identical(signal, _feedSignal)) {
      _feedSignal?.removeListener(_onFeedKey);
      _feedSignal = signal?..addListener(_onFeedKey);
    }
    final top = scope?.top;
    if (!identical(top, _topSignal)) {
      _topSignal?.removeListener(_onTopKey);
      _topSignal = top?..addListener(_onTopKey);
    }
  }

  /// `.` of the shell: what tapping Home again does, for the feed on screen.
  void _onTopKey() {
    final signal = _topSignal;
    if (signal == null || signal.claimed || !mounted || !widget.active) return;
    if (!shellKeyboardCanAnswer(context)) return;
    signal.claim();
    _onRetap();
  }

  /// `j` / `k` of the shell: the next or previous post of this feed, when it
  /// is the one on screen.
  void _onFeedKey() {
    final signal = _feedSignal;
    if (signal == null || signal.claimed || !mounted || !widget.active) return;
    if (!shellKeyboardCanAnswer(context)) return;
    final entries = context.read<TimelineCubit>().state.entries;
    final moved = _keyboardRows.move(
      signal.step,
      itemCount: entries.length,
      selectable: (index) => !entries[index].isGap,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
    if (moved) signal.claim();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(kFeedTickInterval, (_) => _tick());
  }

  @override
  void didUpdateWidget(TimelineFeedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.retapSignal != widget.retapSignal) {
      oldWidget.retapSignal?.removeListener(_onRetap);
      widget.retapSignal?.addListener(_onRetap);
    }
    if (!oldWidget.active && widget.active) {
      // Not during the build: the refresh emits at once.
      WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
    }
  }

  /// Home tapped again: to the top, or (already there) a refresh that shows
  /// the new posts directly, as a pull does.
  void _onRetap() {
    if (!mounted || !widget.active) return;
    if (_scrollToTop()) return;
    unawaited(context.read<TimelineCubit>().refresh());
  }

  /// Scrolls the feed to its first row (a jump with reduced motion). False
  /// when it is already there.
  bool _scrollToTop() {
    final position = _scrollPosition;
    if (position == null || position.pixels <= 1) return false;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(0);
    } else {
      unawaited(
        position.animateTo(
          0,
          duration: AppMotion.expoOutShort,
          curve: Curves.easeOutCubic,
        ),
      );
    }
    return true;
  }

  void _tick() {
    if (!mounted || !widget.active) return;
    // Relative times have minute granularity, so rebuild the feed only when a
    // minute boundary was crossed, not on every 30 s tick.
    final now = DateTime.now();
    if (_minuteOf(now) != _minuteOf(_now)) setState(() => _now = now);
    final cubit = context.read<TimelineCubit>();
    unawaited(cubit.refreshIfStale());
    unawaited(cubit.refreshCounters(onScreen: _keyboardRows.visibleIndices()));
  }

  static int _minuteOf(DateTime t) =>
      t.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!mounted) return;
      _startTicker();
      _tick();
    } else {
      // Never poll in the background.
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.userScrollDirection != ScrollDirection.forward &&
        position.maxScrollExtent > 0 &&
        position.pixels >= kPrefetchFraction * position.maxScrollExtent) {
      unawaited(context.read<TimelineCubit>().loadMore());
    }
  }

  /// After the rows changed and were laid out: asks for the next page while
  /// there is no row, or (with [TimelineFeedView.fillViewport]) while the
  /// rows leave nothing to scroll.
  /// The cubit ignores the ask while it is loading or after a failed page, so
  /// a failing page is retried by the user, not in a loop. While a
  /// RATE_LIMITED answer is held back the ask is skipped here too: the cubit
  /// would answer it with a new state (a new notice), which schedules the
  /// next ask, one per frame, for as long as the hold lasts.
  void _fillIfShort() {
    if (!mounted) return;
    final cubit = context.read<TimelineCubit>();
    final state = cubit.state;
    if (!state.hasMore ||
        state.loadingMore ||
        state.refreshing ||
        state.loadMoreFailed ||
        state.notice is RateLimitedException ||
        state.status == TimelineStatus.error) {
      return;
    }
    // No row at all: there is nothing to scroll (the skeleton in its place
    // may be taller than the view), so ask for the next page at once.
    if (state.entries.isEmpty) {
      unawaited(cubit.loadMore());
      return;
    }
    if (!widget.fillViewport) return;
    final position = _scrollPosition;
    if (position != null && position.maxScrollExtent <= 0) {
      unawaited(cubit.loadMore());
    }
  }

  /// A nested pager can attach two feeds to its primary controller during a
  /// transition. Select this feed's position instead of assuming a single
  /// attachment, or moving every visible page when showing new posts.
  ScrollPosition? get _scrollPosition {
    if (!widget.nested) {
      return _controller.hasClients ? _controller.position : null;
    }
    final controller = PrimaryScrollController.maybeOf(context);
    if (controller == null) return null;
    for (final position in controller.positions) {
      final feed = position.context.storageContext
          .findAncestorWidgetOfExactType<TimelineFeedView>();
      if (identical(feed, widget)) return position;
    }
    return null;
  }

  void _showNewPosts(TimelineCubit cubit) {
    cubit.showNewPosts();
    // Keep the outer profile header and other pages at their own offsets.
    _scrollPosition?.jumpTo(0);
  }

  /// Nested bodies have no controller of their own: the prefetch reads the
  /// inner scroll view's notifications instead.
  bool _onNestedScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        notification is! ScrollUpdateNotification ||
        (notification.scrollDelta ?? 0) <= 0) {
      return false;
    }
    final metrics = notification.metrics;
    if (metrics.maxScrollExtent > 0 &&
        metrics.pixels >= kPrefetchFraction * metrics.maxScrollExtent) {
      unawaited(context.read<TimelineCubit>().loadMore());
    }
    return false;
  }

  void _onRelationship(TimelineCubit cubit, graph.Relationship relationship) {
    // The request can outlive the card and the screen: act on the cubit
    // (guarded), never on a BuildContext.
    if (!cubit.isClosed && widget.hideAuthorsOnRelationship) {
      if (relationship.blocking || relationship.muting) {
        cubit.hideAuthor(relationship.userId);
      } else {
        cubit.restoreAuthor(relationship.userId);
      }
    }
    widget.onRelationshipChanged?.call(relationship);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TimelineCubit>();
    final dataSaver = context.select<DataUsageCubit?, bool>(
      (cubit) => cubit?.state.dataSaver ?? false,
    );
    final graphEnabled = isFeatureEnabled(context, kFeatureGraph);
    final reportsEnabled = isFeatureEnabled(context, kFeatureReports);
    final engagementEnabled = isFeatureEnabled(context, kFeatureEngagement);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Cap the content width on tablet/desktop, centered.
        final inset = ShellGeometry.readableInset(
          context,
          constraints.maxWidth,
        );
        return BlocBuilder<TimelineCubit, TimelineState>(
          buildWhen: (a, b) =>
              a.status != b.status ||
              !identical(a.entries, b.entries) ||
              a.loadingGapKey != b.loadingGapKey ||
              a.unavailable != b.unavailable ||
              a.error != b.error ||
              ((a.entries.isEmpty || b.entries.isEmpty) &&
                  (a.refreshing != b.refreshing ||
                      a.hasMore != b.hasMore ||
                      a.loadMoreFailed != b.loadMoreFailed)),
          builder: (context, state) {
            final scrollView = CustomScrollView(
              key: widget.scrollViewKey,
              // Prepare nearby rows and their media before they enter either edge.
              scrollCacheExtent: dataSaver
                  ? null
                  : const ScrollCacheExtent.viewport(1),
              controller: widget.nested ? null : _controller,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (widget.nested)
                  SliverOverlapInjector(
                    handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                      context,
                    ),
                  ),
                if (widget.nested) _newPostsRoom,
                for (final sliver in widget.headerSlivers)
                  _inset(inset, sliver),
                if (!widget.nested) _newPostsRoom,
                _inset(
                  inset,
                  SliverToBoxAdapter(
                    child:
                        BlocSelector<
                          TimelineCubit,
                          TimelineState,
                          AppException?
                        >(
                          selector: (s) => s.notice,
                          builder: (context, notice) => notice == null
                              ? const SizedBox.shrink()
                              : AppNoticeBanner(
                                  message: timelineNoticeMessage(notice),
                                  onRetry: noticeCanRetry(notice)
                                      ? cubit.refresh
                                      : null,
                                ),
                        ),
                  ),
                ),
                if (widget.showPending)
                  _inset(
                    inset,
                    SliverToBoxAdapter(
                      child: PendingPostsSection(
                        authorId: widget.pendingAuthorId,
                      ),
                    ),
                  ),
                ..._body(
                  context,
                  cubit,
                  state,
                  inset,
                  constraints.maxWidth,
                  graphEnabled,
                  reportsEnabled,
                  engagementEnabled,
                ),
                const ShellBottomInsetSliver(),
              ],
            );
            final stack = Stack(
              fit: StackFit.expand,
              children: [
                if (widget.nested)
                  // The screen's NestedRefresh refreshes this feed while it
                  // is the tab on screen.
                  NestedRefreshTarget(
                    active: widget.active,
                    onRefresh: cubit.refresh,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onNestedScroll,
                      child: scrollView,
                    ),
                  )
                else
                  RefreshIndicator(onRefresh: cubit.refresh, child: scrollView),
                BlocSelector<
                  TimelineCubit,
                  TimelineState,
                  ({int count, List<NewPostAuthor> authors})
                >(
                  selector: (s) =>
                      (count: s.newPosts, authors: s.newPostAuthors),
                  builder: (context, pill) {
                    if (pill.count <= 0) return const SizedBox.shrink();
                    return Positioned(
                      top: widget.newPostsPillTop,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: NewPostsPill(
                          count: pill.count,
                          authors: pill.authors,
                          onTap: () => _showNewPosts(cubit),
                        ),
                      ),
                    );
                  },
                ),
              ],
            );
            // The header slivers' controls reach the pane's edges (T8f).
            final region = AppBleedHitRegion(
              allowsScrollView: true,
              child: stack,
            );
            // After a change that can leave the view short, once laid out:
            // the row count or a flag [_fillIfShort] reads (not every
            // counter or engagement update).
            return BlocListener<TimelineCubit, TimelineState>(
              listenWhen: (a, b) =>
                  a.entries.length != b.entries.length ||
                  a.hasMore != b.hasMore ||
                  a.loadingMore != b.loadingMore ||
                  a.refreshing != b.refreshing ||
                  a.loadMoreFailed != b.loadMoreFailed ||
                  a.status != b.status ||
                  a.notice != b.notice,
              listener: (context, state) => WidgetsBinding.instance
                  .addPostFrameCallback((_) => _fillIfShort()),
              child: BlocListener<TimelineCubit, TimelineState>(
                listenWhen: (a, b) => a.newPosts != b.newPosts,
                listener: (context, state) => _onNewPosts(state.newPosts),
                child: region,
              ),
            );
          },
        );
      },
    );
  }

  Widget get _newPostsRoom => SliverToBoxAdapter(
    child: SizedBox(height: _newPostsRow ? NewPostsPill.rowHeight : 0),
  );

  /// [sliver] in the reading column. Its header dividers and tab bars
  /// (Home's tabs, a list's or a community's header) span the pane: the
  /// inset is their bleed (0 wherever the column fills the pane).
  Widget _inset(double inset, Widget sliver) => sliver is PaneWideSliver
      ? sliver
      : SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          sliver: AppMainColumnBleed(bleed: inset, child: sliver),
        );

  List<Widget> _body(
    BuildContext context,
    TimelineCubit cubit,
    TimelineState state,
    double inset,
    double paneWidth,
    bool graphEnabled,
    bool reportsEnabled,
    bool engagementEnabled,
  ) {
    if (state.entries.isEmpty) {
      final Widget child;
      if (state.unavailable) {
        child =
            widget.unavailableView ??
            const AppEmptyView(
              icon: DzIcons.document,
              title: "This timeline is unavailable",
            );
      } else if (state.error is FeatureDisabledException) {
        child = const AppEmptyView(
          icon: DzIcons.document,
          title: "This timeline isn't available yet",
          subtitle: "Please try again in a little while.",
        );
      } else if (state.status == TimelineStatus.error && state.error != null) {
        child = AppErrorView(error: state.error!, onRetry: cubit.refresh);
      } else if (state.status == TimelineStatus.loading || state.refreshing) {
        child = const PostListSkeleton();
      } else if (state.hasMore) {
        // No post yet but a next page exists: not empty, keep looking.
        child = state.loadMoreFailed
            ? _footer(cubit)
            : const PostListSkeleton();
      } else if (widget.hideEmptyState) {
        child = const SizedBox.shrink();
      } else {
        child = AppEmptyView(
          icon: DzIcons.document,
          title: widget.emptyTitle,
          subtitle: widget.emptySubtitle,
          action: widget.emptyAction,
        );
      }
      return [_inset(inset, SliverToBoxAdapter(child: child))];
    }
    final entries = state.entries;
    // Built once per list, on the first lookup: the list asks for every
    // keyed child after a change, and a scan per child was quadratic.
    Map<String, int>? indexByKey;
    final custom = widget.entriesSliverBuilder?.call(
      context,
      entries,
      paneWidth,
    );
    if (custom != null) {
      return [
        _inset(inset, custom),
        _inset(inset, SliverToBoxAdapter(child: _footer(cubit))),
      ];
    }
    return [
      _inset(
        inset,
        SliverList.builder(
          itemCount: entries.length,
          findChildIndexCallback: (key) {
            if (key is! ValueKey<String>) return null;
            final index = indexByKey ??= {
              for (var i = 0; i < entries.length; i++)
                'row-${entries[i].itemKey}': i,
            };
            return index[key.value];
          },
          itemBuilder: (context, index) {
            final thumbMaxWidth =
                (paneWidth * MediaQuery.devicePixelRatioOf(context)).round();
            final end = (index + 6).clamp(0, entries.length);
            for (var j = index + 1; j < end; j++) {
              final nextView = entries[j].postView;
              if (nextView != null) {
                prefetchPostMedia(
                  context,
                  nextView,
                  includeFull: false,
                  thumbMaxWidth: thumbMaxWidth > 0 ? thumbMaxWidth : null,
                );
              }
            }
            final entry = entries[index];
            final key = ValueKey('row-${entry.itemKey}');
            if (entry.isGap) {
              return TimelineGapRow(
                key: key,
                loading: state.loadingGapKey == entry.itemKey,
                onTap: () => cubit.fillGap(entry.itemKey),
              );
            }
            final postId = entry.postView!.post.postId;
            return KeyboardFeedRow(
              key: key,
              rows: _keyboardRows,
              index: index,
              onOpen: () => context.push(AppRouter.postPath(postId)),
              child: FeedPostRow(
                view: entry.postView!,
                viewerUserId: widget.viewerUserId,
                now: _now,
                graphEnabled: graphEnabled,
                reportsEnabled: reportsEnabled,
                engagementEnabled: engagementEnabled,
                onDelete: cubit.deletePost,
                onRelationshipChanged: (r) => _onRelationship(cubit, r),
                pinControl: widget.pinControl,
                moderationControl: widget.moderationControl,
                communityReferenceStyle: widget.communityReferenceStyle,
                listReferenceStyle: widget.listReferenceStyle,
              ),
            );
          },
        ),
      ),
      _inset(inset, SliverToBoxAdapter(child: _footer(cubit))),
    ];
  }

  Widget _footer(TimelineCubit cubit) {
    return BlocSelector<
      TimelineCubit,
      TimelineState,
      ({bool loadingMore, bool loadMoreFailed, bool atEnd})
    >(
      selector: (s) => (
        loadingMore: s.loadingMore,
        loadMoreFailed: s.loadMoreFailed,
        atEnd: !s.hasMore && s.entries.isNotEmpty,
      ),
      builder: (context, footer) {
        if (footer.loadingMore) {
          return const AppLoadMoreFooter.loading();
        }
        if (footer.loadMoreFailed) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Center(
              child: AppPillButton(
                label: "Couldn't load more posts. Retry",
                variant: AppButtonVariant.text,
                onPressed: cubit.retryLoadMore,
              ),
            ),
          );
        }
        final endLabel = widget.endLabel;
        if (footer.atEnd && endLabel != null) {
          return FeedEndMarker(label: endLabel, onBackToTop: _scrollToTop);
        }
        return const SizedBox(height: AppSpacing.lg);
      },
    );
  }
}
