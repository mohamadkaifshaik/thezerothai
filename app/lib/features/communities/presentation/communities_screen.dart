import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../search/data/search_repository.dart';
import '../../search/domain/search_feature_flags.dart';
import '../../search/domain/search_query.dart';
import '../../search/presentation/bloc/search_communities_cubit.dart';
import '../data/communities_repository.dart';
import '../domain/community_role.dart';
import '../domain/community_search.dart';
import 'bloc/communities_cubit.dart';
import 'bloc/communities_state.dart';
import 'communities_error_messages.dart';
import 'widgets/communities_phone.dart';
import 'widgets/community_join_control.dart';
import 'widgets/community_row.dart';
import 'widgets/community_search_field.dart';
import 'widgets/community_tabs.dart';

/// The first tab (F23).
const kMyCommunitiesTitle = 'My communities';

/// My communities is empty: one sentence in every layout (the Explore tab;
/// review item 10).
const kEmptyMineTabs =
    "You haven't joined any Communities yet. Join one from Explore to see "
    'its posts.';

/// The filter matched nothing in a list that is whole (F37 v1).
const kNoCommunitiesMatch = 'No Communities match.';

/// The filter matched nothing in a list that may be cut short (50 rows, or
/// a next page): it never claims that nothing exists (F37 v1).
const kNoLoadedCommunitiesMatch = 'No matches among the Communities shown.';

/// The heading over the server's name matches that the loaded rows do not
/// already show.
const kMoreCommunitiesTitle = 'More Communities';

/// The directory's "next page" pill.
const kShowMoreCommunities = 'Show more';

/// How long the search field waits after the last keystroke before it asks
/// the server.
const kCommunitySearchDebounce = Duration(milliseconds: 300);

/// The polite count line over a filtered list (F37, review item 8).
String communitiesMatchLine(int n, String query) => n == 1
    ? '1 Community matches "${query.trim()}"'
    : '$n Communities match "${query.trim()}"';

/// `/communities`: "My communities" and "Explore" (the directory, Top or
/// New, 50 a page with "Show more") with Join pills, a "Search communities"
/// field and a Create entry for creators (R10).
///
/// - 1 `ListMyCommunities` + 1 `ListCommunities` per open ([CommunitiesCubit]);
///   each list loads, fails and retries on its own. Both load on open,
///   whichever tab shows.
/// - Phones show both sections on one page and open the filter from the
///   header. Tablet and desktop use the tabbed directory.
/// - The filter (F37 v1) narrows both loaded lists by name and description,
///   with no call. Over a list that may be cut short (50 rows, or a next
///   page) it never says that nothing exists.
/// - Once the query is 2 or more characters (and `search_lists` is on), the
///   server's name-prefix search (SearchCommunities, 300 ms after the last
///   keystroke) adds the matches the loaded rows do not show under
///   "More Communities", so a community outside the loaded pages can be found.
/// - Create ("Create a community") only when the
///   server's `can_create` is true; it fails closed while loading or after an
///   error.
/// - Join is optimistic ("Joined" at once) and rolls back with a snackbar.
/// - The `communities` flag gates the route (the router redirects Home) and
///   every entry point. An RPC the deployed server does not have yet reads as
///   the calm "not available yet" text inside its list.
class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({super.key});

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

/// The tabs (F23).
enum _Tab { mine, explore }

class _CommunitiesScreenState extends State<CommunitiesScreen> {
  late final CommunitiesCubit _cubit = CommunitiesCubit(
    repository: context.read<CommunitiesRepository>(),
  )..load();

  /// The filter's text (F37); the page rebuilds on it.
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  String _shownQuery = '';
  bool _searchOpen = false;

  /// The server search for the current query (null: none asked).
  SearchCommunitiesCubit? _remote;
  StreamSubscription<SearchCommunitiesState>? _remoteSub;
  Timer? _remoteDebounce;

  _Tab _tab = _Tab.mine;

  @override
  void initState() {
    super.initState();
    _query.addListener(_onQuery);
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
    _cubit.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  Future<void> _join(pb.Community community) async {
    // A private community is asked on its own page (its About says what
    // it is about before the viewer asks).
    if (community.isPrivate) return _open(community);
    final error = await _cubit.join(community);
    if (error == null || !mounted) return;
    showAppSnack(context, communitiesErrorMessage(error));
  }

  void _toggleSearch() {
    setState(() => _searchOpen = !_showSearch);
    if (_searchOpen) {
      _searchFocus.requestFocus();
    } else {
      _searchFocus.unfocus();
      _query.clear();
    }
  }

  bool get _showSearch => _searchOpen || _shownQuery.isNotEmpty;

  void _open(pb.Community community) =>
      context.push(AppRouter.communityPath(community.communityId));

  void _create() => context.push(AppRouter.communityNewPath);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    return Scaffold(
      body: SafeArea(
        bottom: !wide,
        child: AppMainColumn(
          child: BlocBuilder<CommunitiesCubit, CommunitiesState>(
            bloc: _cubit,
            builder: (context, state) {
              if (!wide) return _phone(state);
              return Column(
                children: [
                  AppBackHeader(
                    title: 'Communities',
                    onBack: _back,
                    actions: [
                      if (state.canCreate)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.sm,
                          ),
                          child: AppIconButton(
                            tooltip: 'Create a community',
                            icon: Icons.add,
                            raised: true,
                            onPressed: _create,
                          ),
                        ),
                    ],
                    showBack: false,
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _cubit.load,
                      child: CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                AppSpacing.smd,
                                AppSpacing.md,
                                AppSpacing.xs,
                              ),
                              child: CommunitySearchField(
                                hint: kSearchCommunitiesHint,
                                controller: _query,
                                margin: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: CommunityTabBar(
                              labels: const [kMyCommunitiesTitle, 'Explore'],
                              selectedIndex: _tab.index,
                              semanticLabel: 'Community lists',
                              onChanged: (i) =>
                                  setState(() => _tab = _Tab.values[i]),
                            ),
                          ),
                          const SliverToBoxAdapter(
                            child: SizedBox(height: AppSpacing.sm),
                          ),
                          if (_tab == _Tab.mine)
                            ..._mine(context, state, wide: wide)
                          else
                            ..._directory(context, state, wide: wide),
                          const SliverToBoxAdapter(
                            child: SizedBox(height: AppSpacing.lg),
                          ),
                          const ShellBottomInsetSliver(),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _phone(CommunitiesState state) {
    final mine = filterCommunities(state.mine, _shownQuery);
    final topic = state.category;
    // The directory is already the server's page for this category; the
    // server search rows are not, so they are narrowed here.
    final directory = filterCommunities(state.directory, _shownQuery);
    final more = _remoteExtra(directory, topic: topic);
    const horizontal = EdgeInsets.symmetric(horizontal: AppSpacing.md);
    return Column(
      children: [
        AppBackHeader(
          title: 'Communities',
          onBack: _back,
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: _showSearch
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
            ),
          ],
        ),
        if (_showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: CommunitySearchField(
              hint: kSearchCommunitiesHint,
              controller: _query,
              focusNode: _searchFocus,
              margin: EdgeInsets.zero,
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _cubit.load,
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: CommunitiesPhoneHeading(kMyCommunitiesTitle),
                  ),
                ),
                SliverToBoxAdapter(child: _phoneMine(state, mine)),
                if (state.canCreate)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: CreateCommunityCard(onTap: _create),
                    ),
                  ),
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      AppCommunitiesPhone.sectionGap,
                      16,
                      AppCommunitiesPhone.cardGap - 4,
                    ),
                    child: CommunitiesPhoneHeading('Explore'),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: horizontal,
                    child: Row(
                      spacing: AppSpacing.sm,
                      children: [
                        _SortPills(sort: state.sort, onChanged: _setSort),
                        const _PillDivider(),
                        for (final t in CommunityTopic.values)
                          CommunityTopicPill(
                            topic: t,
                            selected: topic == t,
                            onTap: () => _setCategory(t),
                          ),
                      ],
                    ),
                  ),
                ),
                if (state.directoryStatus == CommunitiesLoad.ready &&
                    (directory.isNotEmpty || _remote != null)) ...[
                  if (_shownQuery.trim().isNotEmpty && directory.isNotEmpty)
                    SliverToBoxAdapter(
                      child: _CountLine(
                        communitiesMatchLine(
                          directory.length + (more?.length ?? 0),
                          _shownQuery,
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: horizontal,
                    sliver: SliverList.builder(
                      itemCount: directory.length,
                      itemBuilder: (context, index) {
                        final community = directory[index];
                        return ExploreCommunityRow(
                          key: ValueKey('explore-${community.communityId}'),
                          community: community,
                          topic: topic == CommunityTopic.forYou
                              ? CommunityTopic.of(community)
                              : topic,
                          joinState: _joinState(state, community),
                          onTap: () => _open(community),
                          onJoin: () => _join(community),
                        );
                      },
                    ),
                  ),
                  if (_shownQuery.trim().isEmpty)
                    ..._showMore(state)
                  else
                    ..._remoteSlivers(
                      state,
                      more,
                      localEmpty: directory.isEmpty,
                      mayBeCut: communitiesMayBeCut(
                        count: state.directory.length,
                        hasMore: state.directoryHasMore,
                      ),
                      padding: horizontal,
                      row: (community) => ExploreCommunityRow(
                        key: ValueKey('more-${community.communityId}'),
                        community: community,
                        topic: topic == CommunityTopic.forYou
                            ? CommunityTopic.of(community)
                            : topic,
                        joinState: _joinState(state, community),
                        onTap: () => _open(community),
                        onJoin: () => _join(community),
                      ),
                    ),
                ] else
                  SliverToBoxAdapter(child: _phoneDirectoryStatus(state)),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.lg),
                ),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _phoneMine(CommunitiesState state, List<pb.Community> rows) {
    if (state.mineStatus != CommunitiesLoad.ready ||
        state.mine.isEmpty ||
        rows.isEmpty) {
      return switch (state.mineStatus) {
        CommunitiesLoad.loading => const UserListSkeleton(
          rows: 2,
          semanticsLabel: 'Loading your Communities',
        ),
        CommunitiesLoad.error => _SectionError(
          error: state.mineError,
          onRetry: _cubit.load,
        ),
        CommunitiesLoad.ready => _SectionNote(
          state.mine.isEmpty
              ? kEmptyMineTabs
              : _noMatchText(
                  count: state.mine.length,
                  hasMore: state.mineHasMore,
                ),
        ),
      };
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_shownQuery.trim().isNotEmpty)
          _CountLine(communitiesMatchLine(rows.length, _shownQuery)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppCommunitiesPhone.cardGap,
              children: [
                for (final community in rows)
                  JoinedCommunityCard(
                    key: ValueKey('mine-${community.communityId}'),
                    community: community,
                    colorIndex: state.mine.indexOf(community),
                    onTap: () => _open(community),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _phoneDirectoryStatus(CommunitiesState state) =>
      switch (state.directoryStatus) {
        CommunitiesLoad.loading => const UserListSkeleton(
          rows: 3,
          semanticsLabel: 'Loading Communities to explore',
        ),
        CommunitiesLoad.error => _SectionError(
          error: state.directoryError,
          onRetry: _cubit.load,
        ),
        CommunitiesLoad.ready => _SectionNote(
          state.directory.isEmpty
              ? _emptyDirectoryText(state)
              : _noMatchText(
                  count: state.directory.length,
                  hasMore: state.directoryHasMore,
                ),
        ),
      };

  /// The empty directory: none at all, or none in the chosen category.
  String _emptyDirectoryText(CommunitiesState state) =>
      state.category == CommunityTopic.forYou
      ? 'No Communities to explore yet.'
      : 'No ${state.category.label} Communities yet.';

  String _noMatchText({required int count, required bool hasMore}) =>
      communitiesMayBeCut(count: count, hasMore: hasMore)
      ? kNoLoadedCommunitiesMatch
      : kNoCommunitiesMatch;

  /// The filter found nothing (F37 v1). Over a list that may be cut short
  /// it says only that nothing shown matches. With matches in the other tab
  /// ([other]: that tab and its count), a 48 dp "See N in ..." switches to
  /// it (review item 9).
  Widget _noMatch({required bool mayBeCut, required (_Tab, int) other}) {
    final note = _SectionNote(
      mayBeCut ? kNoLoadedCommunitiesMatch : kNoCommunitiesMatch,
    );
    if (other.$2 == 0) return note;
    final (tab, n) = other;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        note,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(
                AppSpacing.minTapTarget,
                AppSpacing.minTapTarget,
              ),
            ),
            onPressed: () => setState(() => _tab = tab),
            child: Text(
              tab == _Tab.explore
                  ? 'See $n in Explore'
                  : 'See $n in $kMyCommunitiesTitle',
            ),
          ),
        ),
      ],
    );
  }

  /// The filtered count of the list not showing (for [_noMatch]); 0 while it
  /// is not loaded.
  int _otherCount(CommunitiesState state, _Tab other) {
    final ready = other == _Tab.explore
        ? state.directoryStatus == CommunitiesLoad.ready
        : state.mineStatus == CommunitiesLoad.ready;
    if (!ready) return 0;
    return filterCommunities(
      other == _Tab.explore ? state.directory : state.mine,
      _query.text,
    ).length;
  }

  List<Widget> _mine(
    BuildContext context,
    CommunitiesState state, {
    required bool wide,
  }) {
    switch (state.mineStatus) {
      case CommunitiesLoad.loading:
        return const [
          SliverToBoxAdapter(
            child: UserListSkeleton(
              rows: 2,
              semanticsLabel: 'Loading your Communities',
            ),
          ),
        ];
      case CommunitiesLoad.error:
        return [
          SliverToBoxAdapter(
            child: _SectionError(error: state.mineError, onRetry: _cubit.load),
          ),
        ];
      case CommunitiesLoad.ready:
        if (state.mine.isEmpty) {
          return const [
            SliverToBoxAdapter(child: _SectionNote(kEmptyMineTabs)),
          ];
        }
        final rows = filterCommunities(state.mine, _query.text);
        if (rows.isEmpty) {
          return [
            SliverToBoxAdapter(
              child: _noMatch(
                mayBeCut: communitiesMayBeCut(
                  count: state.mine.length,
                  hasMore: state.mineHasMore,
                ),
                other: (_Tab.explore, _otherCount(state, _Tab.explore)),
              ),
            ),
          ];
        }
        return [
          if (_query.text.trim().isNotEmpty)
            SliverToBoxAdapter(
              child: _CountLine(communitiesMatchLine(rows.length, _query.text)),
            ),
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final community = rows[i];
              return CommunityRow(
                key: ValueKey('mine-${community.communityId}'),
                community: community,
                card: true,
                wide: wide,
                onTap: () => this.context.push(
                  AppRouter.communityPath(community.communityId),
                ),
                // Every row here is one the viewer joined: the design's
                // outlined "Joined" (inert; Leave is on the community's
                // page).
                trailing: CommunityJoinControl(
                  state: CommunityJoinState.joined,
                  name: community.name,
                  compact: true,
                ),
              );
            },
          ),
        ];
    }
  }

  /// "Explore" while it has no row to show: the skeleton, the error, the
  /// empty note or the filter's no-match; null once there are rows.
  Widget? _directoryStatus(BuildContext context, CommunitiesState state) {
    switch (state.directoryStatus) {
      case CommunitiesLoad.loading:
        return const UserListSkeleton(
          rows: 3,
          semanticsLabel: 'Loading Communities to explore',
        );
      case CommunitiesLoad.error:
        return _SectionError(error: state.directoryError, onRetry: _cubit.load);
      case CommunitiesLoad.ready:
        if (state.directory.isEmpty) {
          return _SectionNote(_emptyDirectoryText(state));
        }
        if (filterCommunities(state.directory, _query.text).isEmpty &&
            _remote == null) {
          return _noMatch(
            mayBeCut: communitiesMayBeCut(
              count: state.directory.length,
              hasMore: state.directoryHasMore,
            ),
            other: (_Tab.mine, _otherCount(state, _Tab.mine)),
          );
        }
        return null;
    }
  }

  /// One directory row with its Join pill.
  Widget _exploreRow(
    BuildContext context,
    CommunitiesState state,
    pb.Community community, {
    required bool wide,
  }) {
    final id = community.communityId;
    final joining = state.joining.contains(id);
    return CommunityRow(
      key: ValueKey('explore-$id'),
      community: community,
      card: true,
      wide: wide,
      onTap: () => this.context.push(AppRouter.communityPath(id)),
      trailing: CommunityJoinControl(
        state: _joinState(state, community),
        name: community.name,
        compact: true,
        busy: joining,
        onJoin: () => _join(community),
      ),
    );
  }

  void _setSort(CommunitiesSort sort) => unawaited(_cubit.setSort(sort));

  void _setCategory(CommunityTopic category) =>
      unawaited(_cubit.setCategory(category));

  Future<void> _loadMore() async {
    final error = await _cubit.loadMoreDirectory();
    if (error == null || !mounted) return;
    showAppSnack(context, communitiesErrorMessage(error));
  }

  /// The directory's "Show more" pill while the server has a next page.
  List<Widget> _showMore(CommunitiesState state) => [
    if (state.directoryHasMore)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Center(
            child: AppPillButton(
              key: const ValueKey('communities-show-more'),
              label: kShowMoreCommunities,
              variant: AppButtonVariant.outline,
              busy: state.directoryLoadingMore,
              busySemanticsLabel: 'Loading more Communities',
              onPressed: _loadMore,
            ),
          ),
        ),
      ),
  ];

  /// The server's matches that [shown] does not hold (and that match
  /// [topic] on phones); null while the server has not answered (or is not
  /// asked).
  List<pb.Community>? _remoteExtra(
    List<pb.Community> shown, {
    CommunityTopic topic = CommunityTopic.forYou,
  }) {
    final remote = _remote?.state;
    if (remote == null || remote.status != SearchCommunitiesStatus.ready) {
      return null;
    }
    final ids = {for (final c in shown) c.communityId};
    return [
      for (final c in remote.communities)
        if (!ids.contains(c.communityId) && topic.matches(c)) c,
    ];
  }

  /// The server search under the loaded matches: a one-row skeleton while
  /// it asks, its error with Retry, then [more] under "More Communities"
  /// with its own "Show more". With no loaded match ([localEmpty]) and none
  /// from the server either, nothing matches at all.
  List<Widget> _remoteSlivers(
    CommunitiesState state,
    List<pb.Community>? more, {
    required bool localEmpty,
    required bool mayBeCut,
    required Widget Function(pb.Community community) row,
    (_Tab, int)? other,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) {
    final remote = _remote;
    if (remote == null) {
      // Not asked (one character, or search is off): the filter's own
      // no-match.
      return [
        if (localEmpty)
          SliverToBoxAdapter(
            child: other == null
                ? _SectionNote(
                    mayBeCut ? kNoLoadedCommunitiesMatch : kNoCommunitiesMatch,
                  )
                : _noMatch(mayBeCut: mayBeCut, other: other),
          ),
      ];
    }
    final rs = remote.state;
    switch (rs.status) {
      case SearchCommunitiesStatus.loading:
        return const [
          SliverToBoxAdapter(
            child: UserListSkeleton(
              rows: 1,
              semanticsLabel: 'Searching all Communities',
            ),
          ),
        ];
      case SearchCommunitiesStatus.error:
        return [
          SliverToBoxAdapter(
            child: _SectionError(error: rs.error, onRetry: remote.load),
          ),
        ];
      case SearchCommunitiesStatus.ready:
        final rows = more ?? const <pb.Community>[];
        if (rows.isEmpty) {
          if (!localEmpty) return const [];
          return [
            SliverToBoxAdapter(
              child: other == null
                  ? const _SectionNote(kNoCommunitiesMatch)
                  : _noMatch(mayBeCut: false, other: other),
            ),
          ];
        }
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: CommunitiesPhoneHeading(kMoreCommunitiesTitle),
            ),
          ),
          SliverPadding(
            padding: padding,
            sliver: SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, i) => row(rows[i]),
            ),
          ),
          if (rs.nextPageToken != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: Center(
                  child: AppPillButton(
                    key: const ValueKey('communities-search-more'),
                    label: kShowMoreCommunities,
                    variant: AppButtonVariant.outline,
                    busy: rs.loadingMore,
                    busySemanticsLabel: 'Loading more Communities',
                    onPressed: remote.loadMore,
                  ),
                ),
              ),
            ),
        ];
    }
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

  List<Widget> _directory(
    BuildContext context,
    CommunitiesState state, {
    required bool wide,
  }) {
    final sortRow = SliverToBoxAdapter(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            _SortPills(sort: state.sort, onChanged: _setSort),
            const _PillDivider(),
            for (final t in CommunityTopic.values)
              CommunityTopicPill(
                topic: t,
                selected: state.category == t,
                onTap: () => _setCategory(t),
              ),
          ],
        ),
      ),
    );
    final status = _directoryStatus(context, state);
    if (status != null) return [sortRow, SliverToBoxAdapter(child: status)];
    final rows = filterCommunities(state.directory, _query.text);
    final more = _remoteExtra(rows, topic: state.category);
    final searching = _query.text.trim().isNotEmpty;
    return [
      sortRow,
      if (searching && rows.isNotEmpty)
        SliverToBoxAdapter(
          child: _CountLine(
            communitiesMatchLine(
              rows.length + (more?.length ?? 0),
              _query.text,
            ),
          ),
        ),
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) =>
            _exploreRow(context, state, rows[i], wide: wide),
      ),
      if (!searching)
        ..._showMore(state)
      else
        ..._remoteSlivers(
          state,
          more,
          localEmpty: rows.isEmpty,
          mayBeCut: communitiesMayBeCut(
            count: state.directory.length,
            hasMore: state.directoryHasMore,
          ),
          other: (_Tab.mine, _otherCount(state, _Tab.mine)),
          row: (community) =>
              _exploreRow(context, state, community, wide: wide),
        ),
    ];
  }
}

/// The directory's order as two choice pills ("Top", "New").
class _SortPills extends StatelessWidget {
  const _SortPills({required this.sort, required this.onChanged});

  final CommunitiesSort sort;
  final ValueChanged<CommunitiesSort> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Sort Communities',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        for (final s in CommunitiesSort.values)
          CommunityChoicePill(
            key: ValueKey('sort-${s.name}'),
            label: s.label,
            semanticLabel: s == CommunitiesSort.top
                ? 'Top: most members first'
                : 'New: newest first',
            selected: s == sort,
            onTap: () => onChanged(s),
          ),
      ],
    ),
  );
}

/// The thin rule between the sort pills and the topic pills on phones.
class _PillDivider extends StatelessWidget {
  const _PillDivider();

  @override
  Widget build(BuildContext context) => Padding(
    // Centred on the 34 dp pill, above its extra touch area.
    padding: const EdgeInsets.only(bottom: 12),
    child: SizedBox(
      height: 20,
      child: VerticalDivider(
        width: 1,
        thickness: 1,
        color: Theme.of(context).colorScheme.outlineVariant,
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
