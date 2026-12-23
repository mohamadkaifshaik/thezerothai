import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/data/posts_repository.dart';
import '../../graph/data/graph_repository.dart'
    show GraphRepository, relationshipChangesOf;
import '../../posts/data/posts_repository.dart' show PostsRepository;
import '../data/bookmarks_repository.dart';
import '../data/likes_repository.dart';
import '../data/post_history_repository.dart';
import '../domain/bookmark_history_feature_flag.dart';
import '../domain/likes_list_feature_flag.dart';
import 'bloc/bookmarks_list_cubit.dart';
import 'bloc/bookmarks_list_state.dart';
import 'bloc/post_history_cubit.dart';
import 'bloc/engagement_state.dart' show EngagementAction;
import 'engagement_error_messages.dart';
import 'likes_tab.dart';
import 'widgets/history_post_list.dart';
import 'opened_posts_tab.dart';
import 'saved_copy.dart';
import 'widgets/saved_phone.dart';

/// Empty list: a heading and one line of guidance (our own wording).
const kBookmarksEmptyTitle = 'Save posts for later';
const kBookmarksEmptyBody = 'Tap the bookmark on a post to keep it here.';

/// Shown instead of the list when the server answers FEATURE_DISABLED
/// (bookmarks are switched off for everyone): no Retry, pull down to check
/// again.
const kBookmarksUnavailableBody = 'Please check back later.';

/// The sections of the Saved screen. The URL names the
/// History tab with `?tab=history` and the Likes tab with `?tab=likes`; any
/// other value (or none) is Bookmarks.
enum HistoryTab {
  bookmarks,
  history,
  likes;

  /// The tab a `/bookmarks?tab=<value>` link opens.
  static HistoryTab fromQuery(String? value) => switch (value) {
    'history' => HistoryTab.history,
    'likes' => HistoryTab.likes,
    _ => HistoryTab.bookmarks,
  };

  /// The tab-bar label.
  String get label => switch (this) {
    HistoryTab.bookmarks => 'Bookmarks',
    HistoryTab.history => 'History',
    HistoryTab.likes => 'Likes',
  };
}

/// `/bookmarks`: the caller's bookmarks, likes and opened posts, named
/// "Saved" everywhere (rail, drawer, header). The phone shows compact rows;
/// wider layouts show live post cards. The drawer, rail and bookmark toast all
/// lead here.
///
/// - The route needs only the `posts` flag: listing and removing work while
///   `bookmarks` is not globally off (D5), so the bookmark icon is always
///   offered here, even to a caller dropped from the allowlist. Without the
///   `engagement` flag there is no action row and so no way to un-bookmark.
/// - **Tabs.** Likes and History appear when the session offers them. A tab
///   loads on first selection and keeps its rows and scroll position while
///   another tab is visible. If Likes becomes unavailable, Bookmarks opens.
/// - Every open asks the server for page 1 (no cache, no `since`); a scroll
///   past `kPrefetchFraction` asks for the next page. Pages can be short or
///   empty while a token exists, so the list also asks again whenever the
///   rows do not fill it.
/// - Un-bookmarking a row removes it with an "Removed from Bookmarks" Undo
///   snackbar; a failure puts it back with the reason.
/// - Display only: the rows come from [BookmarksListCubit] and
///   `LikesListCubit`.
class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key, this.initialTab = HistoryTab.bookmarks});

  /// The tab a link asked for (`?tab=likes`); honoured only while the Likes
  /// tab is offered.
  final HistoryTab initialTab;

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen>
    with TickerProviderStateMixin {
  late HistoryTab _selected = widget.initialTab;
  TabController? _tabController;
  List<HistoryTab> _offered = const [];

  /// The server refused the Likes list for good this visit: no Likes tab.
  bool _likesGone = false;

  /// The tabs the user has looked at: only those exist (and have asked the
  /// server for anything).
  final Set<HistoryTab> _opened = {};
  PostHistoryCubit? _phoneHistory;
  String? _phoneHistoryUid;

  PostHistoryCubit _historyFor(String uid, {bool load = true}) {
    if (_phoneHistoryUid != uid) {
      _closePhoneHistory();
      _phoneHistoryUid = uid;
      final cubit = _phoneHistory = PostHistoryCubit(
        history: context.read<PostHistoryRepository>(),
        posts: context.read<PostsRepository>(),
        uid: uid,
      );
      if (load) unawaited(cubit.load());
    }
    return _phoneHistory!;
  }

  void _closePhoneHistory() {
    final cubit = _phoneHistory;
    _phoneHistory = null;
    _phoneHistoryUid = null;
    if (cubit != null) unawaited(cubit.close());
  }

  Future<void> _clearHistory(String uid) async {
    if (!await confirmClearPostHistory(context) || !mounted) return;
    if (context.read<AuthBloc>().state.user?.uid != uid ||
        !featureEnabledSnapshot(context, kFeatureBookmarkHistory)) {
      return;
    }
    await _historyFor(uid, load: false).clear();
  }

  void _syncTabController(List<HistoryTab> offered, HistoryTab current) {
    final same =
        _tabController != null &&
        _offered.length == offered.length &&
        [for (var i = 0; i < offered.length; i++) _offered[i] == offered[i]]
            .every((e) => e);
    final idx = offered.indexOf(current).clamp(0, offered.length - 1);
    if (!same) {
      _offered = offered;
      _tabController
        ?..removeListener(_onTabControllerChanged)
        ..dispose();
      _tabController = TabController(
        length: offered.length,
        vsync: this,
        initialIndex: idx,
      )..addListener(_onTabControllerChanged);
      return;
    }
    if (_tabController != null &&
        !_tabController!.indexIsChanging &&
        _tabController!.index != idx) {
      _tabController!.animateTo(
        idx,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : null,
      );
    }
  }

  void _onTabControllerChanged() {
    final controller = _tabController;
    if (controller == null || controller.indexIsChanging) return;
    final idx = controller.index;
    if (idx < 0 || idx >= _offered.length) return;
    final next = _offered[idx];
    if (next != _selected) {
      setState(() => _selected = next);
    }
  }

  @override
  void dispose() {
    _tabController
      ?..removeListener(_onTabControllerChanged)
      ..dispose();
    _closePhoneHistory();
    super.dispose();
  }

  @override
  void didUpdateWidget(BookmarksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The same screen asked for another tab (the link changed only its query).
    if (oldWidget.initialTab != widget.initialTab) {
      _selected = widget.initialTab;
    }
  }

  /// Back to where the user came from; with no history (a deep link) Home.
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  void _likesUnavailable() {
    if (!mounted || _likesGone) return;
    setState(() {
      _likesGone = true;
      _selected = HistoryTab.bookmarks;
    });
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    // The repository is read only once the flag is on: the Likes machinery
    // does not exist for a caller without it.
    final likesOffered =
        isFeatureEnabled(context, kFeatureLikesList) &&
        !_likesGone &&
        context.read<LikesRepository>().available;
    // The History tab (`bookmark_history`) lists this account's opened posts
    // from the device; it needs a signed-in uid to read them.
    final historyOffered = isFeatureEnabled(context, kFeatureBookmarkHistory);
    final historyUid = historyOffered
        ? context.select((AuthBloc bloc) => bloc.state.user?.uid)
        : null;
    final showHistory = historyOffered && historyUid != null;
    if (!phone || _phoneHistoryUid != historyUid) _closePhoneHistory();
    final offered = [
      HistoryTab.bookmarks,
      if (showHistory && !phone) HistoryTab.history,
      if (likesOffered) HistoryTab.likes,
      if (showHistory && phone) HistoryTab.history,
    ];
    final current = offered.contains(_selected)
        ? _selected
        : HistoryTab.bookmarks;
    _syncTabController(offered, current);
    final tabController = _tabController!;
    _opened.add(current);
    final handle = phone
        ? ''
        : context.select(
            (OnboardingBloc bloc) => bloc.state.profile?.handle ?? '',
          );
    void select(int index) {
      tabController.animateTo(
        index,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : null,
      );
      setState(() => _selected = offered[index]);
    }

    return Scaffold(
      backgroundColor: phone && Theme.of(context).brightness == Brightness.light
          ? AppPalette.pearl
          : null,
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind it
        // and ends with the bar's inset (ShellBottomInsetSliver).
        bottom: false,
        child: AppMainColumn(
          showVerticalBorders: !phone,
          child: Column(
            children: [
              if (phone)
                SavedPhoneHeader(
                  onBack: _back,
                  onClear: historyUid == null
                      ? null
                      : () => _clearHistory(historyUid),
                )
              else
                // A rail destination on wide screens: no Back (roadmap
                // P2-1), the same name and actions as the phone's header.
                AppTopBar.of(
                  context,
                  title: kSavedTitle,
                  // The viewer's own @handle, from the session (0 RPCs).
                  subtitle: handle.isEmpty ? null : '@$handle',
                  actions: [
                    if (historyUid != null)
                      AppTopBarAction(
                        icon: Icons.delete_sweep_outlined,
                        tooltip: kClearHistoryLabel,
                        onPressed: () => _clearHistory(historyUid),
                      ),
                  ],
                ),
              if (phone && offered.length > 1)
                SavedPhoneTabs(
                  labels: [for (final tab in offered) tab.label],
                  selectedIndex: offered.indexOf(current),
                  onChanged: select,
                )
              else if (offered.length > 1)
                AppTabBar(
                  style: AppTabBarStyle.zNotifications,
                  controller: tabController,
                  semanticLabel: 'History',
                  selectedIndex: offered.indexOf(current),
                  onChanged: select,
                  tabs: [for (final tab in offered) AppTab(label: tab.label)],
                ),
              Expanded(
                child: TabBarView(
                  controller: tabController,
                  children: [
                    for (final tab in offered)
                      AppKeepAliveTabPage(
                        key: ValueKey('history-page-${tab.name}'),
                        child: switch (tab) {
                          HistoryTab.bookmarks =>
                            _opened.contains(HistoryTab.bookmarks)
                                ? _BookmarksTab(
                                    key: const ValueKey('history-bookmarks'),
                                    active: current == HistoryTab.bookmarks,
                                    phone: phone,
                                  )
                                : const PostListSkeleton(rows: 4),
                          HistoryTab.history =>
                            historyUid != null &&
                                    showHistory &&
                                    _opened.contains(HistoryTab.history)
                                ? OpenedPostsTab(
                                    key: ValueKey('history-opened-$historyUid'),
                                    uid: historyUid,
                                    phoneCubit: phone
                                        ? _historyFor(historyUid)
                                        : null,
                                  )
                                : const PostListSkeleton(rows: 4),
                          HistoryTab.likes =>
                            likesOffered && _opened.contains(HistoryTab.likes)
                                ? LikesTab(
                                    key: const ValueKey('history-likes'),
                                    active: current == HistoryTab.likes,
                                    onUnavailable: _likesUnavailable,
                                    phone: phone,
                                  )
                                : const PostListSkeleton(rows: 4),
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Bookmarks tab: provides [BookmarksListCubit] (page 1 asked for as the
/// tab is first built) and words its one-shot removal / failure snackbars.
class _BookmarksTab extends StatelessWidget {
  const _BookmarksTab({super.key, required this.active, required this.phone});

  /// Whether this tab is the one the user is looking at. Out of sight it
  /// stays quiet: a bookmark toggled on a card of the Likes tab is worded by
  /// that card, not twice.
  final bool active;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<BookmarksListCubit>(
      create: (context) {
        GraphRepository? graph;
        try {
          graph = context.read<GraphRepository>();
        } on ProviderNotFoundException {
          graph = null;
        }
        PostsRepository? posts;
        try {
          posts = context.read<PostsRepository>();
        } on ProviderNotFoundException {
          posts = null;
        }
        Stream<String>? removedPosts;
        try {
          removedPosts = posts?.removedPosts;
        } on Object {
          removedPosts = null;
        }
        return BookmarksListCubit(
          repository: context.read<BookmarksRepository>(),
          removedPosts: removedPosts,
          relationshipChanges: graph == null
              ? null
              : relationshipChangesOf(graph),
          onUnexpectedError: context.read<UnexpectedErrorReporter>(),
        )..load();
      },
      child: _BookmarksTabView(active: active, phone: phone),
    );
  }
}

class _BookmarksTabView extends StatefulWidget {
  const _BookmarksTabView({required this.active, required this.phone});

  final bool active;
  final bool phone;

  @override
  State<_BookmarksTabView> createState() => _BookmarksTabViewState();
}

class _BookmarksTabViewState extends State<_BookmarksTabView> {
  // The "Removed from Bookmarks" snackbar while it is up. Its Undo belongs to
  // this screen's cubit (closed on leave), so leaving takes the bar with it.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _removalBar;
  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void didUpdateWidget(_BookmarksTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.phone && oldWidget.active && !widget.active) {
      final bar = _removalBar;
      if (bar != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(_removalBar, bar)) bar.close();
        });
      }
    }
  }

  @override
  void dispose() {
    final bar = _removalBar;
    final messenger = _messenger;
    if (bar != null && messenger != null) {
      // After this frame: the messenger is rebuilt outside the unmount (and
      // may be gone itself, with the whole app).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger.mounted) bar.close();
      });
    }
    super.dispose();
  }

  void _showRemoval(BuildContext context, BookmarkRemoval removal) {
    final cubit = context.read<BookmarksListCubit>();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final bar = messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Removed from Bookmarks',
          style: widget.phone
              ? const TextStyle(
                  color: AppPalette.white,
                  fontSize: AppFontSize.label,
                )
              : null,
        ),
        backgroundColor: widget.phone ? AppPalette.navy : null,
        behavior: widget.phone ? SnackBarBehavior.floating : null,
        margin: widget.phone ? const EdgeInsets.fromLTRB(16, 0, 16, 20) : null,
        padding: widget.phone
            ? const EdgeInsetsDirectional.fromSTEB(16, 2, 8, 2)
            : null,
        shape: widget.phone
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.field),
              )
            : null,
        // An Undo has no use after a few seconds: do not keep it.
        persist: false,
        // A withheld row has no Undo: AddBookmark of a post the caller
        // can no longer see answers NOT_FOUND, so it could only fail.
        action: removal.view.withheld
            ? null
            : SnackBarAction(
                label: 'Undo',
                textColor: widget.phone ? AppPalette.tealElectric : null,
                onPressed: () => unawaited(cubit.restore(removal)),
              ),
      ),
    );
    _removalBar = bar;
    unawaited(
      bar.closed.then((_) {
        if (identical(_removalBar, bar)) _removalBar = null;
      }),
    );
    cubit.removalShown();
  }

  void _showFailure(BuildContext context, BookmarkListFailure failure) {
    final cubit = context.read<BookmarksListCubit>();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            engagementErrorMessage(
              failure.error,
              action: failure.saving
                  ? EngagementAction.bookmark
                  : EngagementAction.unbookmark,
            ),
          ),
        ),
      );
    cubit.failureShown();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookmarksListCubit>();
    return MultiBlocListener(
      listeners: [
        BlocListener<BookmarksListCubit, BookmarksListState>(
          listenWhen: (before, after) =>
              after.removal != null &&
              before.removal?.serial != after.removal!.serial,
          // Out of sight: clear it unshown (its Undo is for a row not on view).
          listener: (context, state) => widget.active
              ? _showRemoval(context, state.removal!)
              : cubit.removalShown(),
        ),
        BlocListener<BookmarksListCubit, BookmarksListState>(
          listenWhen: (before, after) =>
              after.failure != null &&
              before.failure?.serial != after.failure!.serial,
          listener: (context, state) => widget.active
              ? _showFailure(context, state.failure!)
              : cubit.failureShown(),
        ),
      ],
      child: BlocBuilder<BookmarksListCubit, BookmarksListState>(
        builder: (context, state) => HistoryPostList(
          rows: state.visibleItems,
          loading: state.status == BookmarksListStatus.loading,
          loadingMore: state.status == BookmarksListStatus.loadingMore,
          hasMore: state.hasMore,
          error: state.status == BookmarksListStatus.error ? state.error : null,
          notice: state.notice,
          noticeFromPaging: cubit.noticeFromPaging,
          rowKeyPrefix: 'bookmark',
          withheldAction: WithheldAction.removeBookmark,
          loadingLabel: 'Loading bookmarks',
          noticeMessage: bookmarksListNoticeMessage,
          savedPhone: widget.phone,
          header: widget.phone
              ? const SavedPhoneHint('You can save up to 1,000 posts.')
              : null,
          empty: widget.phone
              ? const SavedPhoneEmpty(
                  title: kBookmarksEmptyTitle,
                  body: kBookmarksEmptyBody,
                )
              : const AppEmptyView(
                  icon: Icons.bookmark_border,
                  title: kBookmarksEmptyTitle,
                  subtitle: kBookmarksEmptyBody,
                ),
          unavailable: const AppEmptyView(
            icon: Icons.bookmark_border,
            title: kBookmarksUnavailableTitle,
            subtitle: kBookmarksUnavailableBody,
          ),
          // Remove works while the flag is not globally off.
          bookmarkEnabled: true,
          onRefresh: cubit.refresh,
          onLoadMore: () => unawaited(cubit.loadMore()),
          onReload: cubit.load,
          onRetryNotice: cubit.retry,
        ),
      ),
    );
  }
}
