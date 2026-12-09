import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/post/gates/protected_posts_view.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../bloc/user_list_cubit.dart';
import '../bloc/user_list_state.dart';
import 'user_list_row.dart';

/// Renders a [UserListCubit]'s loading/ready/error/rate-limited/empty
/// states as a paged, pull-to-refreshable list — shared by the followers/
/// following screen and Settings' managed-accounts screens.
///
/// Prefetches the next page once the user has scrolled 70% of the way down
/// (project rule: incremental refresh, no eager over-fetching), and never
/// auto-retries a rate-limited response.
class PagedUserList extends StatefulWidget {
  const PagedUserList({
    super.key,
    required this.cubit,
    required this.emptyMessage,
    this.emptyIcon = Icons.people_outline,
    this.rowBuilder,
    this.protectedMessage,
    this.itemFilter,
    this.header,
    this.followsViewer = false,
  });

  final UserListCubit cubit;
  final String emptyMessage;

  /// What a `PROTECTED_ACCOUNT` answer says (a protected account's lists are for approved followers).
  /// Null = list screens that
  /// cannot meet it show the ordinary error.
  final String? protectedMessage;

  /// The icon above [emptyMessage] in the empty state.
  final IconData emptyIcon;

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
      child: BlocBuilder<UserListCubit, UserListState>(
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
            return Center(
              child: SingleChildScrollView(
                child: AppEmptyView(
                  icon: widget.emptyIcon,
                  title: widget.emptyMessage,
                ),
              ),
            );
          }
          final showLoadingFooter = state.status == UserListStatus.loadingMore;
          final header = widget.header;
          final lead = header == null ? 0 : 1;
          return RefreshIndicator(
            onRefresh: widget.cubit.loadFirstPage,
            child: ListView.builder(
              controller: _scrollController,
              itemCount: lead + items.length + (showLoadingFooter ? 1 : 0),
              itemBuilder: (context, at) {
                if (header != null && at == 0) return header;
                final index = at - lead;
                if (index >= items.length) {
                  return const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Center(
                      child: SizedBox(
                        width: AppIconSize.md,
                        height: AppIconSize.md,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final item = items[index];
                return widget.rowBuilder?.call(context, item) ??
                    UserListRow(
                      key: ValueKey(item.user.userId),
                      item: item,
                      followsViewer: widget.followsViewer,
                      onProfileTap: item.user.userId.isEmpty
                          ? null
                          : () => context.push(
                              AppRouter.profileByIdPath(item.user.userId),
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
