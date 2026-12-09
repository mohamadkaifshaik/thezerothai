import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/post/gates/protected_posts_view.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../data/lists_repository.dart';
import 'bloc/lists_cubit.dart';
import 'bloc/lists_state.dart';
import 'widgets/list_row.dart';
import 'widgets/lists_page_chrome.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';

/// `/u/:userId/lists`: another person's public Lists. 1 `ListUserLists`
/// per open. A row opens the list (`/lists/:id`). The `lists` flag gates
/// the route. A protected owner you do not follow answers PROTECTED_ACCOUNT
/// (the protected-account view). A person who is hidden from you
/// (blocked, gone) answers NOT_FOUND, shown as one fixed text that hints at no
/// cause.
///
/// The header is "Lists" over the person's @handle; the same rows at every
/// width (the phone and wide mocks differ in gutters and tiles). Not built:
/// the mocks' Follow button on a row (no RPC follows a List) and "Some of
/// their Lists are private" (the client cannot know).
class UserListsScreen extends StatefulWidget {
  const UserListsScreen({super.key, required this.userId, this.handle});

  final String userId;

  /// For the header only (`@handle`); null when the link carried none.
  final String? handle;

  @override
  State<UserListsScreen> createState() => _UserListsScreenState();
}

class _UserListsScreenState extends State<UserListsScreen> {
  late final ListsCubit _cubit = ListsCubit(
    repository: context.read<ListsRepository>(),
    ownerId: widget.userId,
  )..load();

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.profileByIdPath(widget.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final handle = widget.handle;
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind it
        // and ends with the bar's inset (ShellBottomInsetSliver).
        bottom: false,
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(
                title: 'Lists',
                titleContent: ListsHeaderTitle(
                  title: 'Lists',
                  subtitle: handle == null || handle.isEmpty
                      ? null
                      : '@$handle',
                ),
                onBack: _back,
              ),
              Expanded(
                child: BlocBuilder<ListsCubit, ListsState>(
                  bloc: _cubit,
                  builder: _body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ListsState state) {
    switch (state.status) {
      case ListsStatus.loading:
        return const UserListSkeleton(semanticsLabel: 'Loading Lists');
      case ListsStatus.error:
        final error = state.error;
        if (error is FeatureDisabledException) {
          return const AppEmptyView(
            icon: Icons.list_alt_outlined,
            title: "Lists aren't available right now",
            subtitle: 'Please try again in a little while.',
          );
        }
        if (error is ProtectedAccountException) {
          // A protected owner's Lists are for approved followers only.
          return ProtectedPostsView(
            title: 'These Lists are protected',
            message: widget.handle == null || widget.handle!.isEmpty
                ? 'Only approved followers can see this account’s Lists. '
                      'To request access, follow the account.'
                : 'Only approved followers can see @${widget.handle}’s '
                      'Lists. To request access, follow the account.',
          );
        }
        if (error is NotFoundException) {
          return const AppEmptyView(
            icon: Icons.list_alt_outlined,
            title: 'These Lists are unavailable',
            subtitle: "They can't be shown right now.",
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
        if (lists.isEmpty) {
          return const AppEmptyView(
            icon: Icons.list_alt_outlined,
            title: 'No public Lists',
            subtitle: "This person hasn't shared any Lists.",
          );
        }
        final style = listsPageRowStyle(context);
        return RefreshIndicator(
          onRefresh: _cubit.load,
          child: CustomScrollView(
            slivers: [
              SliverList.builder(
                itemCount: lists.length,
                itemBuilder: (context, i) {
                  final list = lists[i];
                  return ListRow(
                    key: ValueKey(list.listId),
                    list: list,
                    style: style,
                    onTap: () => context.push(AppRouter.listPath(list.listId)),
                  );
                },
              ),
              const ShellBottomInsetSliver(),
            ],
          ),
        );
    }
  }
}
