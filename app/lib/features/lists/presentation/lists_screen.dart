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
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import 'widgets/list_row_skeleton.dart';
import '../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../communities/data/communities_repository.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../data/home_tabs_repository.dart';
import '../data/lists_repository.dart';
import '../domain/home_tab_entry.dart';
import '../domain/lists_feature_flag.dart';
import 'bloc/list_feed_cubit.dart';
import 'bloc/list_feed_state.dart';
import 'bloc/lists_cubit.dart';
import 'bloc/lists_state.dart';
import 'widgets/list_editor_sheet.dart';
import 'widgets/list_row.dart';
import 'widgets/lists_page_chrome.dart';
import 'widgets/lists_phone.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';

/// The phone Lists directory combines Home tab management and list browsing.
/// Wide layouts show pinned Lists and link to the separate Manage pinned page.
/// Discovery and followed Lists are gated by `list_follows`.
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  late final ListsRepository _repository = context.read<ListsRepository>();
  late final HomeTabsRepository _tabs = context.read<HomeTabsRepository>();
  late final ListsCubit _cubit = ListsCubit(repository: _repository)..load();

  /// Created on the first build with `list_follows` on, never before.
  ListFeedCubit? _followed;

  ListFeedCubit _followedCubit() => _followed ??= ListFeedCubit(
    repository: _repository,
    unfollowedLeavesFeed: true,
    fetch: (token) => _repository.listFollowedLists(
      pageSize: kListFollowsPageSize,
      pageToken: token,
    ),
  )..load();

  Future<void> _openList(String listId, {bool refreshOwn = false}) async {
    await context.push(AppRouter.listPath(listId));
    // The viewer may have followed or unfollowed it over there.
    if (!mounted) return;
    _followed?.load();
    if (refreshOwn && _cubit.state.lists.any((list) => list.listId == listId)) {
      await _cubit.load(showLoading: false);
    }
  }

  @override
  void dispose() {
    _cubit.close();
    _followed?.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  Future<void> _openEditor([pb.ListInfo? existing]) async {
    final outcome = await showListEditor(
      context,
      repository: _repository,
      existing: existing,
    );
    if (!mounted || outcome == null) return;
    final saved = outcome.list;
    if (saved != null) {
      existing == null ? _cubit.created(saved) : _cubit.updated(saved);
    } else if (outcome.deletedId != null) {
      _cubit.deleted(outcome.deletedId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final followsOn = isFeatureEnabled(context, kFeatureListFollows);
    final phone = isListsPhone(context);
    final communities = phone && isFeatureEnabled(context, kFeatureCommunities)
        ? context.read<CommunitiesRepository?>()
        : null;
    return Scaffold(
      body: SafeArea(
        bottom: phone,
        child: AppMainColumn(
          child: BlocBuilder<ListsCubit, ListsState>(
            bloc: _cubit,
            builder: (context, state) {
              final canCreate =
                  state.status == ListsStatus.ready && !state.atCap;
              final createTooltip = state.atCap
                  ? 'You have $kMaxListsPerUser Lists, the most allowed. Delete one to create another.'
                  : 'Create a new List';
              final handle = state.lists.firstOrNull?.owner.handle;
              return Column(
                children: [
                  if (phone)
                    AppBackHeader(
                      title: 'Lists',
                      onBack: _back,
                      actions: [
                        if (followsOn)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: AppSpacing.sm,
                            ),
                            child: AppRoundAction(
                              icon: DzIcons.search,
                              tooltip: 'Discover lists',
                              onPressed: () async {
                                await context.push(AppRouter.discoverListsPath);
                                if (mounted) _followed?.load();
                              },
                            ),
                          ),
                      ],
                    )
                  else
                    AppBackHeader(
                      title: 'Lists',
                      onBack: _back,
                      actions: [
                        if (state.status == ListsStatus.ready)
                          ListsRaisedIconButton(
                            tooltip: createTooltip,
                            icon: Icons.playlist_add,
                            onPressed: canCreate ? _openEditor : null,
                          ),
                      ],
                      showBack: false,
                      subtitle: handle == null || handle.isEmpty
                          ? null
                          : '@$handle',
                    ),
                  Expanded(
                    child: phone && state.status == ListsStatus.ready
                        ? ListsPhoneDirectory(
                            lists: state.lists,
                            communities: communities,
                            onRefresh: () => _cubit.load(showLoading: false),
                            onOpenList: (id) => _openList(id, refreshOwn: true),
                            onEditList: _openEditor,
                            createTooltip: createTooltip,
                            onCreate: canCreate ? _openEditor : null,
                            footer: followsOn
                                ? _followSlivers(context, ListRowStyle.phone)
                                : const [],
                          )
                        : _body(context, state, followsOn),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ListsState state, bool followsOn) {
    final onCreate = state.status == ListsStatus.ready && !state.atCap
        ? () => unawaited(_openEditor())
        : null;
    switch (state.status) {
      case ListsStatus.loading:
        return const ListRowSkeleton();
      case ListsStatus.error:
        final error = state.error;
        if (error is FeatureDisabledException) {
          return const Center(
            child: SingleChildScrollView(
              child: AppEmptyView(
                icon: Icons.list_alt_outlined,
                title: "Lists aren't available right now",
                subtitle: 'Please try again in a little while.',
              ),
            ),
          );
        }
        return Center(
          child: SingleChildScrollView(
            child: AppErrorView(
              error: error ?? const UnknownApiException('Failed to load'),
              onRetry: _cubit.load,
            ),
          ),
        );
      case ListsStatus.ready:
        final lists = state.lists;
        final style = listsPageRowStyle(context);
        return StreamBuilder<List<HomeTabEntry>>(
          initialData: _tabs.tabs,
          stream: _tabs.changes,
          builder: (context, tabs) {
            final pinned = _pinned(lists, tabs.data ?? const []);
            final pinnedIds = {for (final l in pinned) l.listId};
            final rest = [
              for (final l in lists)
                if (!pinnedIds.contains(l.listId)) l,
            ];
            Widget row(pb.ListInfo list) => ListRow(
              key: ValueKey(list.listId),
              list: list,
              style: style,
              pinned: pinnedIds.contains(list.listId),
              onTap: () => context.push(AppRouter.listPath(list.listId)),
              onEdit: lists.any((l) => l.listId == list.listId)
                  ? () => _openEditor(list)
                  : null,
            );
            return RefreshIndicator(
              onRefresh: _cubit.load,
              child: ScrollPrefetchListener(
                enabled: followsOn,
                onPrefetch: () {
                  final followed = _followedCubit();
                  if (followed.state.hasMore &&
                      !followed.state.loadingMore &&
                      !followed.state.loadMoreFailed) {
                    followed.loadMore();
                  }
                },
                child: CustomScrollView(
                  slivers: [
                    if (pinned.isNotEmpty) ...[
                      const SliverToBoxAdapter(
                        child: ListsSectionHeader(title: 'Pinned'),
                      ),
                      SliverList.builder(
                        itemCount: pinned.length,
                        itemBuilder: (context, i) => row(pinned[i]),
                      ),
                    ],
                    if (lists.isEmpty)
                      // A box, not SliverFillRemaining: the empty view sizes
                      // itself with a LayoutBuilder (no intrinsic height).
                      SliverToBoxAdapter(child: _EmptyLists(onCreate: onCreate))
                    else if (rest.isNotEmpty) ...[
                      const SliverToBoxAdapter(
                        child: ListsSectionHeader(title: 'Your Lists'),
                      ),
                      SliverList.builder(
                        itemCount: rest.length,
                        itemBuilder: (context, i) => row(rest[i]),
                      ),
                    ],
                    if (followsOn) ..._followSlivers(context, style),
                    const ShellBottomInsetSliver(),
                  ],
                ),
              ),
            );
          },
        );
    }
  }

  /// "Discover lists" and "Lists you follow" (the `list_follows` flag is on).
  List<Widget> _followSlivers(BuildContext context, ListRowStyle style) {
    return [
      if (style == ListRowStyle.wide)
        SliverToBoxAdapter(
          child: _DiscoverEntry(
            style: style,
            onTap: () => context.push(AppRouter.discoverListsPath),
          ),
        ),
      BlocBuilder<ListFeedCubit, ListFeedState>(
        bloc: _followedCubit(),
        builder: (context, followed) {
          // Loading, failed or empty: no section (and no error on the page).
          if (followed.status != ListFeedStatus.ready ||
              followed.lists.isEmpty) {
            return const SliverToBoxAdapter(child: SizedBox.shrink());
          }
          return SliverMainAxisGroup(
            slivers: [
              const SliverToBoxAdapter(
                child: ListsSectionHeader(title: 'Lists you follow'),
              ),
              SliverList.builder(
                itemCount: followed.lists.length,
                itemBuilder: (context, i) {
                  final list = followed.lists[i];
                  return ListRow(
                    key: ValueKey('followed-${list.listId}'),
                    list: list,
                    style: style,
                    followers: true,
                    onTap: () => _openList(list.listId),
                  );
                },
              ),
              if (followed.hasMore || followed.loadMoreFailed)
                SliverToBoxAdapter(
                  child: Center(
                    child: TextButton(
                      onPressed: followed.loadingMore
                          ? null
                          : _followedCubit().loadMore,
                      child: Text(
                        followed.loadMoreFailed
                            ? "Couldn't load more. Retry"
                            : 'Show more',
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ];
  }

  /// The List tabs of Home, in their order, as the Lists this page knows:
  /// the viewer's own, else a header seen this session. A tab with neither
  /// is left out.
  List<pb.ListInfo> _pinned(List<pb.ListInfo> own, List<HomeTabEntry> tabs) => [
    for (final tab in tabs)
      if (tab.kind == HomeTabKind.list)
        ?(own.where((l) => l.listId == tab.id).firstOrNull ??
            _repository.header(tab.id)),
  ];
}

/// No Lists of your own: the app's empty state (icon, title, the one
/// sentence) with the way to make one, instead of a lone grey sentence.
class _EmptyLists extends StatelessWidget {
  const _EmptyLists({this.onCreate});

  /// Opens the List editor; null while loading or at the cap.
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: AppEmptyView(
      icon: Icons.list_alt_outlined,
      title: 'No Lists yet',
      subtitle:
          "You haven't created any Lists yet. Make one to follow a group of "
          'people in its own timeline.',
      action: onCreate == null
          ? null
          : AppPillButton(
              label: 'New List',
              compact: true,
              onPressed: onCreate,
            ),
    ),
  );
}

/// The "Discover lists" row (the Lists page's entry to `/lists/discover`):
/// the page row look of the width, a teal-tinted tile and a chevron.
class _DiscoverEntry extends StatelessWidget {
  const _DiscoverEntry({required this.style, required this.onTap});

  final ListRowStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = style == ListRowStyle.wide;
    final gutter = wide
        ? AppListsLayout.wideGutter
        : AppListsLayout.phoneGutter;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: 'Discover lists',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: gutter,
              vertical: wide
                  ? AppListsLayout.wideRowPaddingV
                  : AppListsLayout.phoneRowPaddingV,
            ),
            child: Row(
              children: [
                const ListTileIcon(navy: false, icon: Icons.explore_outlined),
                SizedBox(
                  width: wide
                      ? AppListsLayout.wideRowGap
                      : AppListsLayout.phoneRowGap,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Discover lists',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: wide
                            ? theme.textTheme.titleSmall
                            : theme.textTheme.titleMedium,
                      ),
                      Text(
                        'Public Lists, most followed first',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
