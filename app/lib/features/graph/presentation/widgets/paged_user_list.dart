import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/post/gates/protected_posts_view.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../bloc/user_list_cubit.dart';
import '../bloc/user_list_state.dart';
import '../bloc/common_ground_cubit.dart';
import 'common_ground_line.dart';
import 'user_list_row.dart';

/// Renders a [UserListCubit]'s loading/ready/error/rate-limited/empty
/// states as a paged, pull-to-refreshable list — shared by the followers/
/// following screen and Settings' managed-accounts screens.
///
/// Prefetches the next page once the user has scrolled 70% of the way down
/// (project rule: incremental refresh, no eager over-fetching), and never
/// auto-retries a failed or rate-limited page. When the loaded rows do not
/// fill the screen it asks for the next page itself, since no scroll can.
/// A failed later page keeps the rows and shows an inline Retry at the end;
/// the empty state can be pulled to refresh too.
class PagedUserList extends StatefulWidget {
  const PagedUserList({
    super.key,
    required this.cubit,
    required this.emptyMessage,
    this.emptyIcon = DzIcons.people,
    this.rowBuilder,
    this.protectedMessage,
    this.itemFilter,
    this.header,
    this.followsViewer = false,
    this.commonGround,
  });

  final UserListCubit cubit;
  final String emptyMessage;

  /// What a `PROTECTED_ACCOUNT` answer says (a protected account's lists are for approved followers).
  /// Null = list screens that
  /// cannot meet it show the ordinary error.
  final String? protectedMessage;

  /// The icon above [emptyMessage] in the empty state.
  final DzIconData emptyIcon;

  /// Overrides the default [UserListRow] rendering (e.g. Settings' managed-
  /// accounts screens, which show an Unblock/Unmute action instead of a
  /// [FollowButton]).
  final Widget Function(BuildContext context, graph.UserListItem item)?
  rowBuilder;

  /// Shows only the loaded rows this accepts (the new-message picker
  /// filters the Following rows by what is typed; no request is made). A
  /// parent that changes it rebuilds the list. When it hides every loaded
  /// row, [emptyMessage] is the answer.
  final bool Function(graph.UserListItem item)? itemFilter;

  /// Scrolls above the first row while there are rows (the new-message
  /// picker's "Suggested"); never over the loading, error or empty states.
  /// Null (the default) draws nothing.
  final Widget? header;

  /// Every default row's person follows the viewer (their own Followers):
  /// the follow button reads "Follow back".
  final bool followsViewer;

  /// What the viewer shares with the people here: asked for as the rows
  /// arrive, and said in the default rows. Null asks nothing.
  final CommonGroundCubit? commonGround;

  @override
  State<PagedUserList> createState() => _PagedUserListState();
}

class _PagedUserListState extends State<PagedUserList> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  /// After a frame with rows but no room to scroll, nothing would ever call
  /// [_onScroll]: ask for the next page here instead (the cubit ignores the
  /// call when there is none, one is loading, or the last one failed).
  void _fillViewport() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final state = widget.cubit.state;
      if (state.status != UserListStatus.ready || !state.hasMore) return;
      if (_scrollController.position.maxScrollExtent <= 0) {
        widget.cubit.loadMore();
      }
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.maxScrollExtent > 0 &&
        position.pixels >= position.maxScrollExtent * 0.7) {
      widget.cubit.loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: widget.cubit,
      child: BlocConsumer<UserListCubit, UserListState>(
        listenWhen: (before, after) => !identical(before.items, after.items),
        listener: (context, state) => widget.commonGround?.look([
          for (final item in state.items) item.user.userId,
        ]),
        builder: (context, state) {
          if (state.status == UserListStatus.loading) {
            // Never scrolls: a few static rows, clipped on a short screen.
            return const SingleChildScrollView(
              physics: NeverScrollableScrollPhysics(),
              child: UserListSkeleton(),
            );
          }
          final protectedMessage = widget.protectedMessage;
          if (protectedMessage != null &&
              state.error is ProtectedAccountException) {
            // A state to explain, not a failure to retry.
            return Center(
              child: SingleChildScrollView(
                child: ProtectedPostsView(
                  title: 'This list is protected',
                  message: protectedMessage,
                ),
              ),
            );
          }
          if (state.status == UserListStatus.error ||
              state.status == UserListStatus.rateLimited) {
            return AppErrorView(
              error: state.error!,
              onRetry: widget.cubit.loadFirstPage,
            );
          }
          final filter = widget.itemFilter;
          final items = filter == null
              ? state.items
              : [
                  for (final item in state.items)
                    if (filter(item)) item,
                ];
          if (items.isEmpty) {
            // Rows the server may not show can leave a page empty while more
            // exist; after the cubit's own few tries, the person can ask.
            final canLoadMore =
                filter == null &&
                state.hasMore &&
                state.status == UserListStatus.ready;
            final loadingMore = state.status == UserListStatus.loadingMore;
            final loadMoreError = state.loadMoreError;
            return RefreshIndicator(
              onRefresh: widget.cubit.refresh,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppEmptyView(
                            icon: widget.emptyIcon,
                            title: widget.emptyMessage,
                          ),
                          if (loadingMore)
                            const AppLoadMoreFooter.loading()
                          else if (loadMoreError != null)
                            AppLoadMoreFooter.failed(
                              error: loadMoreError,
                              onRetry: widget.cubit.retryLoadMore,
                            )
                          else if (canLoadMore)
                            AppPillButton(
                              label: 'Load more',
                              variant: AppButtonVariant.text,
                              onPressed: widget.cubit.loadMore,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          final loadMoreError = state.loadMoreError;
          final showLoadingFooter = state.status == UserListStatus.loadingMore;
          final showFooter = showLoadingFooter || loadMoreError != null;
          if (state.hasMore && !showFooter) _fillViewport();
          final header = widget.header;
          final lead = header == null ? 0 : 1;
          return RefreshIndicator(
            onRefresh: widget.cubit.refresh,
            child: ListView.builder(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: lead + items.length + (showFooter ? 1 : 0),
              itemBuilder: (context, at) {
                if (header != null && at == 0) return header;
                final index = at - lead;
                if (index >= items.length) {
                  return loadMoreError != null
                      ? AppLoadMoreFooter.failed(
                          error: loadMoreError,
                          onRetry: widget.cubit.retryLoadMore,
                        )
                      : const AppLoadMoreFooter.loading();
                }
                final item = items[index];
                return widget.rowBuilder?.call(context, item) ??
                    CommonGroundLine(
                      key: ValueKey(item.user.userId),
                      cubit: widget.commonGround,
                      userId: item.user.userId,
                      builder: (context, line) => UserListRow(
                        item: item,
                        line: line,
                        showDivider: false,
                        followsViewer: widget.followsViewer,
                        onProfileTap: item.user.userId.isEmpty
                            ? null
                            : () => context.push(
                                AppRouter.profileByIdPath(item.user.userId),
                              ),
                      ),
                    );
              },
            ),
          );
        },
      ),
    );
  }
}
