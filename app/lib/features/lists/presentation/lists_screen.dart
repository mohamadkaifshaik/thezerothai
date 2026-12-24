import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/context_pane_slots.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/layout/app_section_header.dart';
import '../data/home_tabs_repository.dart';
import '../data/lists_repository.dart';
import '../domain/home_tab_entry.dart';
import '../domain/lists_feature_flag.dart';
import 'bloc/list_feed_cubit.dart';
import 'bloc/list_feed_state.dart';
import 'bloc/lists_cubit.dart';
import 'bloc/lists_state.dart';
import 'lists_error_messages.dart';
import 'widgets/home_tabs_card.dart';
import 'widgets/list_editor_sheet.dart';
import 'widgets/list_follow_button.dart';
import 'widgets/list_row.dart';
import 'widgets/list_row_skeleton.dart';
import 'widgets/lists_page_chrome.dart';

/// `/lists`: the Home tabs (beside the page where there is a side column), the
/// viewer's own Lists and, with `list_follows`, the ones they follow with the
/// way to Discover.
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
    fetch: (token) => _repository.listFollowedLists(
      pageSize: kListFollowsPageSize,
      pageToken: token,
    ),
  )..load();

  @override
  void dispose() {
    unawaited(_cubit.close());
    unawaited(_followed?.close());
    super.dispose();
  }

  void _back() =>
      context.canPop() ? context.pop() : context.go(AppRouter.homePath);

  /// Opens [path]; what the viewer follows may have changed over there.
  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) unawaited(_followed?.load());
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

  Future<void> _togglePin(pb.ListInfo list) async {
    Future<AppException?> change() async {
      try {
        await (_tabs.isPinned(HomeTabKind.list, list.listId)
            ? _tabs.unpin(HomeTabKind.list, list.listId)
            : _tabs.pin(HomeTabKind.list, list.listId, title: list.name));
        return null;
      } on AppException catch (error) {
        return error;
      }
    }

    await reportHomeTabsChange(context, change());
  }

  Future<void> _toggleFollow(String listId) async {
    final error = await _followedCubit().toggleFollow(listId);
    if (error != null && mounted) {
      showAppSnack(context, listsErrorMessage(error));
    }
  }

  Future<void> _refresh() =>
      Future.wait([_cubit.load(showLoading: false), ?_followed?.load()]);

  @override
  Widget build(BuildContext context) {
    final followsOn = isFeatureEnabled(context, kFeatureListFollows);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: BlocBuilder<ListsCubit, ListsState>(
            bloc: _cubit,
            builder: (context, state) {
              final canCreate =
                  state.status == ListsStatus.ready && !state.atCap;
              return Column(
                children: [
                  AppBackHeader(
                    title: 'Lists',
                    onBack: _back,
                    showBack: isListsPhone(context),
                    actions: [
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.sm,
                        ),
                        child: Tooltip(
                          message: state.atCap
                              ? 'You have $kMaxListsPerUser Lists, the most '
                                    'allowed. Delete one to create another.'
                              : 'Create a new List',
                          child: AppPillButton(
                            label: 'New List',
                            // Large text needs the room.
                            icon:
                                MediaQuery.textScalerOf(context).scale(1) > 1.3
                                ? null
                                : Icons.add,
                            compact: true,
                            onPressed: canCreate
                                ? () => unawaited(_openEditor())
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Expanded(child: _body(context, state, followsOn)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ListsState state, bool followsOn) {
    switch (state.status) {
      case ListsStatus.loading:
        return const ListRowSkeleton();
      case ListsStatus.error:
        final error = state.error;
        return Center(
          child: SingleChildScrollView(
            child: error is FeatureDisabledException
                ? const AppEmptyView(
                    icon: Icons.list_alt_outlined,
                    title: "Lists aren't available right now",
                    subtitle: 'Please try again in a little while.',
                  )
                : AppErrorView(
                    error: error ?? const UnknownApiException('Failed to load'),
                    onRetry: _cubit.load,
                  ),
          ),
        );
      case ListsStatus.ready:
        final lists = state.lists;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ScrollPrefetchListener(
            enabled: followsOn,
            onPrefetch: () {
              final followed = _followedCubit();
              if (followed.state.hasMore &&
                  !followed.state.loadingMore &&
                  !followed.state.loadMoreFailed) {
                unawaited(followed.loadMore());
              }
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (!shellSideColumnBeside(context))
                  const SliverToBoxAdapter(
                    child: HomeTabsCard(
                      margin: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.smd,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(
                  child: AppSectionHeader(title: 'Your Lists'),
                ),
                if (lists.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: AppEmptyView(
                        icon: Icons.list_alt_outlined,
                        title: 'No Lists yet',
                        subtitle:
                            'Put people together in a List and read their '
                            'posts on their own.',
                        action: AppPillButton(
                          label: 'Make your first List',
                          compact: true,
                          onPressed: () => unawaited(_openEditor()),
                        ),
                      ),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: lists.length,
                    itemBuilder: (context, i) => _ownRow(lists[i]),
                  ),
                if (followsOn) _followedSection(),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        );
    }
  }

  Widget _ownRow(pb.ListInfo list) => ListRow(
    key: ValueKey(list.listId),
    list: list,
    among: ListRowAmong.yours,
    onTap: () => unawaited(_open(AppRouter.listPath(list.listId))),
    menu: PopupMenuButton<VoidCallback>(
      tooltip: 'Options for ${list.name}',
      icon: const Icon(Icons.more_horiz),
      onSelected: (choice) => choice(),
      itemBuilder: (_) {
        final pinned = _tabs.isPinned(HomeTabKind.list, list.listId);
        return [
          PopupMenuItem(
            value: () =>
                unawaited(context.push(AppRouter.listMembersPath(list.listId))),
            child: const AppMenuItemRow(
              icon: Icons.people_outline,
              label: 'People on this List',
            ),
          ),
          if (pinned || !_tabs.isFull && !_tabs.writeUnavailable)
            PopupMenuItem(
              value: () => unawaited(_togglePin(list)),
              child: AppMenuItemRow(
                icon: Icons.push_pin_outlined,
                label: pinned ? 'Unpin from Home' : 'Pin to Home',
              ),
            ),
          PopupMenuItem(
            value: () => unawaited(_openEditor(list)),
            child: const AppMenuItemRow(
              icon: Icons.edit_outlined,
              label: 'Edit List',
            ),
          ),
        ];
      },
    ),
  );

  /// "Lists you follow" with the way to Discover. A row the viewer unfollows
  /// stays, with Follow, until the page is read again.
  Widget _followedSection() => BlocBuilder<ListFeedCubit, ListFeedState>(
    bloc: _followedCubit(),
    builder: (context, followed) {
      final lists = followed.lists;
      return SliverMainAxisGroup(
        slivers: [
          const SliverToBoxAdapter(child: Divider(height: AppSpacing.md)),
          SliverToBoxAdapter(
            child: AppSectionHeader(
              title: 'Lists you follow',
              actionLabel: 'Discover',
              onAction: () => unawaited(_open(AppRouter.discoverListsPath)),
            ),
          ),
          if (followed.status == ListFeedStatus.error)
            SliverToBoxAdapter(
              child: Center(
                child: AppPillButton(
                  label: "Couldn't load these. Retry",
                  variant: AppButtonVariant.text,
                  onPressed: _followedCubit().load,
                ),
              ),
            ),
          if (followed.status == ListFeedStatus.ready && lists.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Text(
                  'Follow a List and it is kept here.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          SliverList.builder(
            itemCount: lists.length,
            itemBuilder: (context, i) {
              final list = lists[i];
              return ListRow(
                key: ValueKey('followed-${list.listId}'),
                list: list,
                among: ListRowAmong.everyones,
                followers: true,
                onTap: () => unawaited(_open(AppRouter.listPath(list.listId))),
                action: ListFollowButton(
                  listName: list.name,
                  following: list.followedByViewer,
                  busy: followed.busyIds.contains(list.listId),
                  onToggle: () => unawaited(_toggleFollow(list.listId)),
                ),
              );
            },
          ),
          if (followed.hasMore || followed.loadMoreFailed)
            SliverToBoxAdapter(
              child: Center(
                child: AppPillButton(
                  label: followed.loadMoreFailed
                      ? "Couldn't load more. Retry"
                      : 'Show more',
                  variant: AppButtonVariant.text,
                  onPressed: followed.loadingMore
                      ? null
                      : _followedCubit().loadMore,
                ),
              ),
            ),
        ],
      );
    },
  );
}
