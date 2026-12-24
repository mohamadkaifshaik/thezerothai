import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/context_pane_slots.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../search/data/search_repository.dart';
import '../../search/domain/search_feature_flags.dart';
import '../../search/domain/search_query.dart';
import '../../search/presentation/bloc/search_communities_cubit.dart';
import '../../timeline/data/timeline_repository.dart';
import '../data/communities_repository.dart';
import '../domain/community_role.dart';
import '../domain/community_search.dart';
import 'bloc/communities_cubit.dart';
import 'bloc/communities_state.dart';
import 'communities_error_messages.dart';
import 'widgets/community_join_control.dart';
import 'widgets/community_plans_card.dart';
import 'widgets/community_row.dart';
import 'widgets/community_search_copy.dart';
import 'widgets/my_communities.dart';

/// The two sections of the page.
const kMyCommunitiesTitle = 'Yours';
const kFindCommunitiesTitle = 'Find your people';

/// Under "Yours" before the first one is joined.
const kNoCommunitiesJoined =
    'Join a community below, and what is new in it shows here.';

/// The search matched nothing in lists that are whole.
const kNoCommunitiesMatch = 'No Communities match.';

/// The search matched nothing in a list that may be cut short (50 rows, or a
/// next page), with no server search to ask: it never claims that nothing
/// exists.
const kNoLoadedCommunitiesMatch = 'No matches among the Communities shown.';

/// The "next page" pill.
const kShowMoreCommunities = 'Show more';

/// How long the search waits after the last keystroke before it asks the
/// server.
const kCommunitySearchDebounce = Duration(milliseconds: 300);

/// The polite count line over the matches.
String communitiesMatchLine(int n, String query) => n == 1
    ? '1 Community matches "${query.trim()}"'
    : '$n Communities match "${query.trim()}"';

/// `/communities`: the viewer's own with what is new in each, then communities
/// to join, of every topic or of one.
///
/// - 1 `ListMyCommunities` + 1 `ListCommunities` per open ([CommunitiesCubit]);
///   each list loads, fails and retries on its own.
/// - "6 new posts" counts from the newest post this device has shown of that
///   community (the kept feeds); a community never opened here has no number.
/// - A search looks through the loaded lists by name and description and, from
///   2 characters with `search_lists` on, adds the server's name matches
///   (SearchCommunities, 300 ms after the last keystroke). Over a list that may
///   be cut short it never says that nothing exists.
/// - Create only when the server's `can_create` is true; it fails closed while
///   loading or after an error.
/// - Join is optimistic ("Joined" at once) and rolls back with a snackbar; a
///   private community is asked on its own page.
/// - Beside the page: the plans of the viewer's communities.
class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({super.key});

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends State<CommunitiesScreen> {
  late final CommunitiesCubit _cubit = CommunitiesCubit(
    repository: context.read<CommunitiesRepository>(),
    seenPosts: context.read<TimelineRepository?>()?.newestCommunityPosts,
  )..load();
  final _pane = ContextPaneLease();

  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  String _shownQuery = '';
  bool _searchOpen = false;

  /// The server search for the current query (null: none asked).
  SearchCommunitiesCubit? _remote;
  StreamSubscription<SearchCommunitiesState>? _remoteSub;
  Timer? _remoteDebounce;

  bool get _searching => _shownQuery.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _query.addListener(_onQuery);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pane.attach(
      context,
      AppRouter.communitiesPath,
      (_) => BlocBuilder<CommunitiesCubit, CommunitiesState>(
        bloc: _cubit,
        buildWhen: (a, b) => a.mine != b.mine,
        builder: (_, state) => CommunityPlansCard(communities: state.mine),
      ),
    );
  }

  void _onQuery() {
    if (_query.text == _shownQuery || !mounted) return;
    setState(() => _shownQuery = _query.text);
    _remoteDebounce?.cancel();
    if (_remoteQueryOf(_query.text) == null) {
      _syncRemote();
    } else {
      _remoteDebounce = Timer(kCommunitySearchDebounce, _syncRemote);
    }
  }

  /// The SearchCommunities query for [text]: its directory form, 2 or more
  /// characters; null when the server is not asked.
  static String? _remoteQueryOf(String text) {
    final q = SearchQuery.parse(text).directoryQuery;
    return q == null || q.runes.length < 2 ? null : q;
  }

  /// Whether this caller may ask the server (`search_lists` and a
  /// [SearchRepository] in scope); false in a host without them.
  bool _remoteAvailable() {
    try {
      context.read<SearchRepository>();
      return featureEnabledSnapshot(context, kFeatureSearchLists);
    } on ProviderNotFoundException {
      return false;
    }
  }

  void _syncRemote() {
    if (!mounted) return;
    final q = _remoteQueryOf(_query.text);
    if (q != null && q == _remote?.query) return;
    _closeRemote();
    if (q == null || !_remoteAvailable()) {
      setState(() {});
      return;
    }
    final repository = context.read<CommunitiesRepository>();
    final remote = SearchCommunitiesCubit(
      repository: context.read<SearchRepository>(),
      query: q,
      communityChanges: communityChangesOf(repository),
    );
    _remote = remote;
    _remoteSub = remote.stream.listen((_) {
      if (mounted) setState(() {});
    });
    setState(() {});
    unawaited(remote.load());
  }

  void _closeRemote() {
    unawaited(_remoteSub?.cancel());
    unawaited(_remote?.close());
    _remoteSub = null;
    _remote = null;
  }

  @override
  void dispose() {
    _query
      ..removeListener(_onQuery)
      ..dispose();
    _searchFocus.dispose();
    _remoteDebounce?.cancel();
    _closeRemote();
    _pane.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _back() =>
      context.canPop() ? context.pop() : context.go(AppRouter.homePath);

  Future<void> _join(pb.Community community) async {
    // A private community is asked on its own page (its About says what
    // it is about before the viewer asks).
    if (community.isPrivate) return _open(community);
    final error = await _cubit.join(community);
    if (error == null || !mounted) return;
    showAppSnack(context, communitiesErrorMessage(error));
  }

  Future<void> _loadMore() async {
    final error = await _cubit.loadMoreDirectory();
    if (error == null || !mounted) return;
    showAppSnack(context, communitiesErrorMessage(error));
  }

  void _toggleSearch() {
    setState(() => _searchOpen = !_searchOpen);
    if (_searchOpen) {
      _searchFocus.requestFocus();
    } else {
      _searchFocus.unfocus();
      _query.clear();
    }
  }

  Future<void> _open(pb.Community community) async {
    await context.push(AppRouter.communityPath(community.communityId));
    if (mounted) _cubit.opened(community.communityId);
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final roomy = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: BlocBuilder<CommunitiesCubit, CommunitiesState>(
            bloc: _cubit,
            builder: (context, state) => Column(
              children: [
                AppBackHeader(
                  title: 'Communities',
                  onBack: _back,
                  showBack: phone,
                  actions: [
                    _searchOpen
                        ? AppRoundAction.material(
                            icon: Icons.close,
                            tooltip: 'Close search',
                            onPressed: _toggleSearch,
                          )
                        : AppRoundAction(
                            icon: DzIcons.search,
                            tooltip: 'Search communities',
                            onPressed: _toggleSearch,
                          ),
                    if (state.canCreate)
                      Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        child: roomy
                            ? AppPillButton(
                                label: 'Create',
                                semanticsLabel: 'Create a community',
                                icon: Icons.add,
                                compact: true,
                                onPressed: _create,
                              )
                            // Large text needs the room.
                            : AppRoundAction(
                                icon: DzIcons.plus,
                                tooltip: 'Create a community',
                                onPressed: _create,
                              ),
                      ),
                  ],
                ),
                if (_searchOpen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.smd,
                      AppSpacing.md,
                      0,
                    ),
                    child: AppSearchBox(
                      hint: kSearchCommunitiesHint,
                      controller: _query,
                      focusNode: _searchFocus,
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _cubit.load,
                    child: CustomScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        if (_searching)
                          ..._found(state)
                        else ...[
                          const SliverToBoxAdapter(
                            child: _Heading(kMyCommunitiesTitle),
                          ),
                          SliverToBoxAdapter(child: _mine(state)),
                          SliverToBoxAdapter(
                            child: _Heading(
                              kFindCommunitiesTitle,
                              trailing: _SortMenu(
                                sort: state.sort,
                                onChanged: (sort) =>
                                    unawaited(_cubit.setSort(sort)),
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: _Topics(
                              chosen: state.category,
                              onChosen: (topic) =>
                                  unawaited(_cubit.setCategory(topic)),
                            ),
                          ),
                          ..._directory(state),
                        ],
                        const SliverToBoxAdapter(
                          child: SizedBox(height: AppSpacing.lg),
                        ),
                        const ShellBottomInsetSliver(),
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

  void _create() => unawaited(context.push(AppRouter.communityNewPath));

  Widget _mine(CommunitiesState state) => switch (state.mineStatus) {
    CommunitiesLoad.loading => const UserListSkeleton(
      rows: 2,
      semanticsLabel: 'Loading your Communities',
    ),
    CommunitiesLoad.error => _SectionError(
      error: state.mineError,
      onRetry: _cubit.load,
    ),
    CommunitiesLoad.ready =>
      state.mine.isEmpty
          ? const _SectionNote(kNoCommunitiesJoined)
          : MyCommunitiesRow(
              communities: state.mine,
              onOpen: (community) => unawaited(_open(community)),
            ),
  };

  List<Widget> _directory(CommunitiesState state) {
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    switch (state.directoryStatus) {
      case CommunitiesLoad.loading:
        return [
          box(
            const UserListSkeleton(
              rows: 3,
              semanticsLabel: 'Loading Communities to explore',
            ),
          ),
        ];
      case CommunitiesLoad.error:
        return [
          box(_SectionError(error: state.directoryError, onRetry: _cubit.load)),
        ];
      case CommunitiesLoad.ready:
        if (state.directory.isEmpty && !state.directoryHasMore) {
          return [
            box(
              _SectionNote(
                state.category == CommunityTopic.forYou
                    ? 'No Communities to explore yet.'
                    : 'No ${state.category.label} Communities yet.',
              ),
            ),
          ];
        }
        return [
          _rows(state, state.directory),
          if (state.directoryHasMore)
            box(
              _ShowMore(
                key: const ValueKey('communities-show-more'),
                busy: state.directoryLoadingMore,
                onPressed: _loadMore,
              ),
            ),
        ];
    }
  }

  Widget _rows(CommunitiesState state, List<pb.Community> rows) =>
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final community = rows[i];
          return CommunityRow(
            key: ValueKey('community-${community.communityId}'),
            community: community,
            onTap: () => unawaited(_open(community)),
            trailing: CommunityJoinControl(
              state: _joinState(state, community),
              name: community.name,
              compact: true,
              busy: state.joining.contains(community.communityId),
              onJoin: () => unawaited(_join(community)),
            ),
          );
        },
      );

  /// What the search finds: the loaded communities (the viewer's own first),
  /// then the server's matches that are not among them.
  List<Widget> _found(CommunitiesState state) {
    final remote = _remote;
    final answer = remote?.state;
    final known = <String>{};
    final rows = [
      for (final c in [
        ...filterCommunities(state.mine, _shownQuery),
        ...filterCommunities(state.directory, _shownQuery),
        if (answer?.status == SearchCommunitiesStatus.ready)
          ...answer!.communities,
      ])
        if (known.add(c.communityId)) c,
    ];
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    return [
      if (rows.isNotEmpty) ...[
        box(_CountLine(communitiesMatchLine(rows.length, _shownQuery))),
        _rows(state, rows),
      ],
      ...switch (answer?.status) {
        SearchCommunitiesStatus.loading => [
          box(
            const UserListSkeleton(
              rows: 1,
              semanticsLabel: 'Searching all Communities',
            ),
          ),
        ],
        SearchCommunitiesStatus.error => [
          box(_SectionError(error: answer!.error, onRetry: remote!.load)),
        ],
        SearchCommunitiesStatus.ready when answer!.nextPageToken != null => [
          box(
            _ShowMore(
              key: const ValueKey('communities-search-more'),
              busy: answer.loadingMore,
              onPressed: remote!.loadMore,
            ),
          ),
        ],
        _ when rows.isEmpty => [
          box(
            _SectionNote(
              // Not asked (one character, or search is off) and a list that
              // may hold more: nothing is certain.
              answer == null &&
                      (communitiesMayBeCut(
                            count: state.mine.length,
                            hasMore: state.mineHasMore,
                          ) ||
                          communitiesMayBeCut(
                            count: state.directory.length,
                            hasMore: state.directoryHasMore,
                          ))
                  ? kNoLoadedCommunitiesMatch
                  : kNoCommunitiesMatch,
            ),
          ),
        ],
        _ => const [],
      },
    ];
  }

  CommunityJoinState _joinState(
    CommunitiesState state,
    pb.Community community,
  ) {
    final id = community.communityId;
    if (state.banned.contains(id) || community.role == CommunityRole.banned) {
      return CommunityJoinState.banned;
    }
    // A server search row keeps the role it was found with: "mine" says
    // whether it was joined since.
    if (state.joining.contains(id) ||
        community.role.isMember ||
        state.mine.any((c) => c.communityId == id)) {
      return CommunityJoinState.joined;
    }
    if (community.role == CommunityRole.requested) {
      return CommunityJoinState.requested;
    }
    return community.isPrivate
        ? CommunityJoinState.request
        : CommunityJoinState.join;
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      start: AppSpacing.md,
      end: AppSpacing.xs,
      top: AppSpacing.sm,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// The order of "Find your people": most members first, or the newest first.
class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.sort, required this.onChanged});

  final CommunitiesSort sort;
  final ValueChanged<CommunitiesSort> onChanged;

  static String _label(CommunitiesSort sort) => switch (sort) {
    CommunitiesSort.top => 'Most members first',
    CommunitiesSort.newest => 'Newest first',
  };

  @override
  Widget build(BuildContext context) => PopupMenuButton<CommunitiesSort>(
    tooltip: 'Sort Communities',
    icon: const Icon(Icons.swap_vert),
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final s in CommunitiesSort.values)
        PopupMenuItem(
          value: s,
          child: AppMenuItemRow(
            icon: s == CommunitiesSort.top
                ? Icons.groups_outlined
                : Icons.new_releases_outlined,
            label: _label(s),
            selected: s == sort,
          ),
        ),
    ],
  );
}

/// "For you" and the topics, one of them chosen, in a row that scrolls.
class _Topics extends StatelessWidget {
  const _Topics({required this.chosen, required this.onChosen});

  final CommunityTopic chosen;
  final ValueChanged<CommunityTopic> onChosen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        for (final topic in CommunityTopic.values)
          ChoiceChip(
            label: Text(topic.label),
            selected: topic == chosen,
            onSelected: (_) => onChosen(topic),
          ),
      ],
    ),
  );
}

class _ShowMore extends StatelessWidget {
  const _ShowMore({super.key, required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Center(
      child: AppPillButton(
        label: kShowMoreCommunities,
        variant: AppButtonVariant.outline,
        busy: busy,
        busySemanticsLabel: 'Loading more Communities',
        onPressed: onPressed,
      ),
    ),
  );
}

/// A muted sentence under a section header (empty section).
class _SectionNote extends StatelessWidget {
  const _SectionNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// The polite count line over a filtered list (F37, review item 8): muted,
/// announced when it changes.
class _CountLine extends StatelessWidget {
  const _CountLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// One section's failure: the calm "not available yet" note when the server
/// does not serve it (yet), otherwise the shared error view with Retry.
class _SectionError extends StatelessWidget {
  const _SectionError({required this.error, required this.onRetry});

  final AppException? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final error = this.error ?? const UnknownApiException('Failed to load');
    if (error is FeatureDisabledException) {
      return const _SectionNote(
        "This isn't available right now. Please try again in a little while.",
      );
    }
    return AppErrorView(error: error, onRetry: onRetry);
  }
}
