import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/icons/dz_icons.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../timeline/domain/profile_tabs_feature_flag.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_more_button.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../posts/data/posts_repository.dart';
import '../../graph/data/graph_repository.dart'
    show GraphRepository, relationshipChangesOf;
import '../../posts/data/posts_repository.dart' show PostsRepository;
import '../data/bookmarks_repository.dart';
import '../data/likes_repository.dart';
import '../data/post_history_repository.dart';
import '../domain/bookmark_history_feature_flag.dart';
import '../domain/likes_list_feature_flag.dart';
import '../domain/saved_view.dart';
import 'bloc/bookmarks_list_cubit.dart';
import 'bloc/bookmarks_list_state.dart';
import 'bloc/post_history_cubit.dart';
import 'bloc/engagement_state.dart' show EngagementAction;
import 'engagement_error_messages.dart';
import 'likes_tab.dart';
import 'widgets/history_post_list.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../beacons/presentation/bloc/saved_plans_cubit.dart';
import 'widgets/saved_plans.dart';
import 'widgets/saved_rows.dart';
import 'opened_posts_tab.dart';
import 'saved_copy.dart';

/// Empty list: a heading and one line of guidance (our own wording).
const kBookmarksEmptyTitle = 'Save posts for later';
const kBookmarksEmptyBody =
    'Tap the bookmark on a post or a plan to keep it here.';

/// Shown instead of the list when the server answers FEATURE_DISABLED
/// (bookmarks are switched off for everyone): no Retry, pull down to check
/// again.
const kBookmarksUnavailableBody = 'Please check back later.';

/// `/bookmarks`: the caller's saved posts, likes and opened posts, named
/// "Saved" everywhere (rail, drawer, header) and the same at every size. The
/// drawer, rail and saved toast all lead here.
///
/// - The route needs only the `posts` flag: listing and removing work while
///   `bookmarks` is not globally off (D5), so the bookmark icon is always
///   offered here, even to a caller dropped from the allowlist. Without the
///   `engagement` flag there is no action row and so no way to un-bookmark.
/// - **Chips** ([SavedView]). Likes and History appear when the session
///   offers them; each asks for its rows when it is first chosen and keeps
///   them. If Likes becomes unavailable, All opens.
/// - **Search** narrows the rows of the chosen chip on the device.
/// - The saved plans ([SavedPlans]) stand on top of All and Plans.
/// - Every open asks the server for page 1 (no cache, no `since`); a scroll
///   past `kPrefetchFraction` asks for the next page. Pages can be short or
///   empty while a token exists, so the list also asks again whenever the
///   rows do not fill it.
/// - Un-bookmarking a row removes it with an "Removed from Saved" Undo
///   snackbar; a failure puts it back with the reason.
/// - Display only: the rows come from [BookmarksListCubit] and
///   `LikesListCubit`.
class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({
    super.key,
    this.initialView = SavedView.all,
    this.now = DateTime.now,
  });

  /// The chip a link asked for (`?tab=likes`); honoured only while it is
  /// offered.
  final SavedView initialView;

  /// The clock (tests).
  final DateTime Function() now;

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  late SavedView _selected = widget.initialView;

  /// The server refused the Likes list for good this visit: no Likes chip.
  bool _likesGone = false;

  /// The lists the user has looked at: only those exist (and have asked the
  /// server for anything).
  bool _savedOpened = false;
  bool _likesOpened = false;
  bool _historyOpened = false;

  /// Made here, not by its list: Clear history works before it was opened.
  PostHistoryCubit? _history;
  String? _historyUid;

  bool _searching = false;
  final TextEditingController _query = TextEditingController();

  PostHistoryCubit _historyFor(String uid, {bool load = true}) {
    if (_historyUid != uid) {
      _closeHistory();
      _historyUid = uid;
      final cubit = _history = PostHistoryCubit(
        history: context.read<PostHistoryRepository>(),
        posts: context.read<PostsRepository>(),
        uid: uid,
      );
      if (load) unawaited(cubit.load());
    }
    return _history!;
  }

  void _closeHistory() {
    final cubit = _history;
    _history = null;
    _historyUid = null;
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

  @override
  void dispose() {
    _closeHistory();
    _query.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(BookmarksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The same screen asked for another chip (the link changed only its
    // query).
    if (oldWidget.initialView != widget.initialView) {
      _selected = widget.initialView;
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

  void _closeSearch() {
    _query.clear();
    setState(() => _searching = false);
  }

  void _likesUnavailable() {
    if (!mounted || _likesGone) return;
    setState(() {
      _likesGone = true;
      _selected = SavedView.all;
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
    // History (`bookmark_history`) lists this account's opened posts from the
    // device; it needs a signed-in uid to read them.
    final historyUid = isFeatureEnabled(context, kFeatureBookmarkHistory)
        ? context.select((AuthBloc bloc) => bloc.state.user?.uid)
        : null;
    if (_historyUid != historyUid) _closeHistory();
    final handle = context.select(
      (OnboardingBloc bloc) => bloc.state.profile?.handle ?? '',
    );
    final offered = [
      SavedView.all,
      SavedView.posts,
      SavedView.plans,
      SavedView.articles,
      if (likesOffered) SavedView.likes,
      if (historyUid != null) SavedView.history,
    ];
    final current = offered.contains(_selected) ? _selected : SavedView.all;
    final likes = current == SavedView.likes;
    final history = current == SavedView.history;
    _likesOpened = likesOffered && (_likesOpened || likes);
    _historyOpened = historyUid != null && (_historyOpened || history);
    _savedOpened = _savedOpened || !(likes || history);

    return PopScope(
      // Back closes the search first.
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Scaffold(
        body: SafeArea(
          // The floating bar overlays the page: the scroll view runs behind
          // it and ends with the bar's inset (ShellBottomInsetSliver).
          bottom: false,
          child: AppMainColumn(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(phone: phone, historyUid: historyUid),
                AppFilterPillRow(
                  label: 'Saved sections',
                  pills: [
                    for (final view in offered)
                      AppFilterPill(
                        label: view.label,
                        selected: view == current,
                        onPressed: () => setState(() => _selected = view),
                      ),
                    if (handle.isNotEmpty &&
                        isFeatureEnabled(context, kFeatureProfileTabs))
                      AppFilterPill(
                        label: 'Reposts',
                        selected: false,
                        onPressed: () => context.push(
                          AppRouter.profileRepostsPath(handle),
                        ),
                      ),
                  ],
                ),
                const Divider(height: 1),
                Expanded(
                  child: ValueListenableBuilder(
                    valueListenable: _query,
                    builder: (context, query, _) => IndexedStack(
                      index: likes
                          ? 1
                          : history
                          ? 2
                          : 0,
                      sizing: StackFit.expand,
                      children: [
                        if (_savedOpened)
                          _SavedTab(
                            key: const ValueKey('history-bookmarks'),
                            active: !(likes || history),
                            view: likes || history ? SavedView.all : current,
                            query: query.text,
                            now: widget.now,
                            onSeePlans: () =>
                                setState(() => _selected = SavedView.plans),
                          )
                        else
                          const SizedBox.shrink(),
                        if (_likesOpened)
                          LikesTab(
                            key: const ValueKey('history-likes'),
                            active: likes,
                            onUnavailable: _likesUnavailable,
                            query: query.text,
                          )
                        else
                          const SizedBox.shrink(),
                        if (_historyOpened)
                          OpenedPostsTab(
                            key: ValueKey('history-opened-$historyUid'),
                            cubit: _historyFor(historyUid!),
                            query: query.text,
                          )
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header({required bool phone, required String? historyUid}) {
    if (_searching) {
      return AppBackHeader(
        title: 'Search saved',
        titleContent: AppSearchBox(
          hint: 'Search saved',
          controller: _query,
          autofocus: true,
        ),
        backTooltip: 'Close search',
        onBack: _closeSearch,
        actions: const [SizedBox(width: AppSpacing.smd)],
      );
    }
    return AppBackHeader(
      title: kSavedTitle,
      // A rail destination on wide screens: nothing to go back to.
      showBack: phone,
      onBack: _back,
      actions: [
        AppIconButton.dz(
          tooltip: 'Search saved',
          icon: DzIcons.search,
          onPressed: () => setState(() => _searching = true),
        ),
        if (historyUid != null)
          AppMoreButton(
            tooltip: 'More options',
            onSelected: (_) => unawaited(_clearHistory(historyUid)),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'clear',
                child: AppMenuItemRow.dz(
                  icon: DzIcons.trash,
                  label: kClearHistoryLabel,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The saved posts: provides [BookmarksListCubit] (page 1 asked for as the
/// list is first built), draws the rows of [view] that match [query], and words its one-shot removal / failure snackbars.
class _SavedTab extends StatelessWidget {
  const _SavedTab({
    super.key,
    required this.active,
    required this.view,
    required this.query,
    required this.now,
    required this.onSeePlans,
  });

  /// Whether this list is the one the user is looking at. Out of sight it
  /// stays quiet: a bookmark toggled on a card of Likes is worded by that
  /// card, not twice.
  final bool active;
  final SavedView view;
  final String query;
  final DateTime Function() now;
  final VoidCallback onSeePlans;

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
      child: _SavedTabView(
        active: active,
        view: view,
        query: query,
        now: now,
        onSeePlans: onSeePlans,
      ),
    );
  }
}

class _SavedTabView extends StatefulWidget {
  const _SavedTabView({
    required this.active,
    required this.view,
    required this.query,
    required this.now,
    required this.onSeePlans,
  });

  final bool active;
  final SavedView view;
  final String query;
  final DateTime Function() now;
  final VoidCallback onSeePlans;

  @override
  State<_SavedTabView> createState() => _SavedTabViewState();
}

class _SavedTabViewState extends State<_SavedTabView> {
  // The "Removed from Saved" snackbar while it is up. Its Undo belongs to
  // this screen's cubit (closed on leave), so leaving takes the bar with it.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _removalBar;
  ScaffoldMessengerState? _messenger;

  /// The saved plans; null where there are none to ask for (plans off).
  SavedPlansCubit? _plans;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    if (_plans == null && featureEnabledSnapshot(context, kFeatureBeacons)) {
      if (context.read<BeaconsRepository?>() case final repository?) {
        _plans = SavedPlansCubit(repository);
        unawaited(_plans!.load());
      }
    }
  }

  @override
  void didUpdateWidget(_SavedTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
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
    unawaited(_plans?.close());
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
    final messenger = ScaffoldMessenger.of(context);
    final bar = messenger.showAppSnack(
      'Removed from Saved',
      // An Undo has no use after a few seconds: do not keep it.
      persist: false,
      // A withheld row has no Undo: AddBookmark of a post the caller
      // can no longer see answers NOT_FOUND, so it could only fail.
      action: removal.view.withheld
          ? null
          : SnackBarAction(
              label: 'Undo',
              onPressed: () => unawaited(cubit.restore(removal)),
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
    showAppSnack(
      context,
      engagementErrorMessage(
        failure.error,
        action: failure.saving
            ? EngagementAction.bookmark
            : EngagementAction.unbookmark,
      ),
    );
    cubit.failureShown();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookmarksListCubit>();
    final view = widget.view;
    final query = widget.query.trim();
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
      child: switch (_plans) {
        final plans? => BlocBuilder<SavedPlansCubit, List<beacons.BeaconView>>(
          bloc: plans,
          builder: (context, plans) => _list(cubit, view, query, [
            if (view == SavedView.all || view == SavedView.plans)
              for (final plan in plans)
                if (query.isEmpty || savedPlanMatches(plan, query)) plan,
          ]),
        ),
        null => _list(cubit, view, query, const []),
      },
    );
  }

  /// The saved posts of [view] that match [query], under [plans].
  Widget _list(
    BookmarksListCubit cubit,
    SavedView view,
    String query,
    List<beacons.BeaconView> plans,
  ) {
    final narrowed = view != SavedView.all || query.isNotEmpty;
    // With a plan on top the list is not empty.
    Widget unlessPlans(Widget empty) =>
        plans.isEmpty ? empty : const SizedBox.shrink();
    return BlocBuilder<BookmarksListCubit, BookmarksListState>(
      builder: (context, state) => HistoryPostList(
        rows: state.visibleItems,
        where: narrowed
            ? (post) => view.holds(post) && savedMatches(post, query)
            : null,
        whereKey: (view, query),
        noMatch: unlessPlans(
          query.isNotEmpty
              ? const SavedNoMatches()
              : AppEmptyView(
                  icon: Icons.bookmark_border,
                  title: 'No saved ${view.kind}',
                  subtitle: kBookmarksEmptyBody,
                ),
        ),
        header: view == SavedView.all || view == SavedView.plans
            ? SavedPlans(
                plans: plans,
                saved: state.visibleItems,
                all: view == SavedView.plans,
                onSeeAll: widget.onSeePlans,
                onChanged: () => unawaited(_plans?.load()),
                query: query,
                now: widget.now,
              )
            : null,
        loading: state.status == BookmarksListStatus.loading,
        loadingMore: state.status == BookmarksListStatus.loadingMore,
        hasMore: state.hasMore,
        error: state.status == BookmarksListStatus.error ? state.error : null,
        notice: state.notice,
        noticeFromPaging: cubit.noticeFromPaging,
        rowKeyPrefix: 'bookmark',
        withheldAction: WithheldAction.removeBookmark,
        loadingLabel: 'Loading saved posts',
        noticeMessage: bookmarksListNoticeMessage,
        empty: unlessPlans(
          const AppEmptyView(
            icon: Icons.bookmark_border,
            title: kBookmarksEmptyTitle,
            subtitle: kBookmarksEmptyBody,
          ),
        ),
        unavailable: const AppEmptyView(
          icon: Icons.bookmark_border,
          title: kBookmarksUnavailableTitle,
          subtitle: kBookmarksUnavailableBody,
        ),
        // Remove works while the flag is not globally off.
        bookmarkEnabled: true,
        onRefresh: () => Future.wait([cubit.refresh(), ?_plans?.load()]),
        onLoadMore: () => unawaited(cubit.loadMore()),
        onReload: cubit.load,
        onRetryNotice: cubit.retry,
      ),
    );
  }
}
