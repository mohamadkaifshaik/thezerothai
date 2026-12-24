import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/post/gates/protected_posts_view.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/user/follow_button.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/presentation/bloc/relationship_cubit.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/lists_repository.dart';
import '../domain/list_follow_rules.dart';
import '../domain/lists_feature_flag.dart';
import 'bloc/list_feed_cubit.dart';
import 'bloc/list_feed_state.dart';
import 'lists_error_messages.dart';
import 'widgets/list_follow_button.dart';
import 'widgets/list_row.dart';
import 'widgets/list_row_skeleton.dart';

/// `/u/:userId/lists`: another person's public Lists, in one answer. A row
/// opens the List; with `list_follows` it has the Follow toggle.
///
/// A protected owner you do not follow answers PROTECTED_ACCOUNT: the page
/// says why and offers to follow them. A person who is hidden from you
/// (blocked, gone) answers NOT_FOUND, shown as one fixed text that hints at no
/// cause.
class UserListsScreen extends StatefulWidget {
  const UserListsScreen({super.key, required this.userId, this.handle});

  final String userId;

  /// For the header until the Lists name their owner; null when the link
  /// carried none.
  final String? handle;

  @override
  State<UserListsScreen> createState() => _UserListsScreenState();
}

class _UserListsScreenState extends State<UserListsScreen> {
  late final ListsRepository _repository = context.read<ListsRepository>();
  late final ListFeedCubit _cubit = ListFeedCubit(
    repository: _repository,
    fetch: (pageToken) =>
        _repository.listUserLists(ownerId: widget.userId, pageToken: pageToken),
  )..load();

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.profileByIdPath(widget.userId));
    }
  }

  Future<void> _toggle(String listId) async {
    final error = await _cubit.toggleFollow(listId);
    if (error != null && mounted) {
      showAppSnack(context, listsErrorMessage(error));
    }
  }

  /// The owner as the header names them; null when nothing says who it is.
  String? _owner(ListFeedState state) {
    final owner = state.lists.firstOrNull?.owner;
    final name = owner?.displayName.trim() ?? '';
    if (name.isNotEmpty) return name;
    final handle = widget.handle ?? owner?.handle ?? '';
    return handle.isEmpty ? null : '@$handle';
  }

  @override
  Widget build(BuildContext context) {
    final viewer = context.select((OnboardingBloc bloc) => bloc.state.myUserId);
    final follows = isFeatureEnabled(context, kFeatureListFollows);
    final people = isGraphEnabled(context);
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind it
        // and ends with the bar's inset (ShellBottomInsetSliver).
        bottom: false,
        child: AppMainColumn(
          child: BlocBuilder<ListFeedCubit, ListFeedState>(
            bloc: _cubit,
            builder: (context, state) {
              final owner = _owner(state);
              final count = state.lists.length;
              return Column(
                children: [
                  AppBackHeader(
                    title: owner == null ? 'Lists' : "$owner's lists",
                    titleMaxLines: null,
                    onBack: _back,
                    subtitle: count == 0
                        ? null
                        : count == 1
                        ? '1 public list'
                        : '$count public lists',
                  ),
                  Expanded(
                    child: state.status == ListFeedStatus.error
                        ? _failure(state.error, people: people)
                        : _body(state, viewer, follows: follows),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _body(ListFeedState state, String? viewer, {required bool follows}) {
    if (state.status == ListFeedStatus.loading) return const ListRowSkeleton();
    if (state.lists.isEmpty) {
      return const AppEmptyView(
        icon: Icons.list_alt_outlined,
        title: 'No public Lists',
        subtitle: "This person hasn't shared any Lists.",
      );
    }
    return RefreshIndicator(
      onRefresh: _cubit.load,
      child: CustomScrollView(
        slivers: [
          SliverList.builder(
            itemCount: state.lists.length,
            itemBuilder: (context, i) {
              final list = state.lists[i];
              return ListRow(
                key: ValueKey(list.listId),
                list: list,
                among: ListRowAmong.theirs,
                followers: follows,
                onTap: () => context.push(AppRouter.listPath(list.listId)),
                action: follows && canFollowList(list, viewer)
                    ? ListFollowButton(
                        listName: list.name,
                        following: list.followedByViewer,
                        busy: state.busyIds.contains(list.listId),
                        onToggle: () => _toggle(list.listId),
                      )
                    : null,
              );
            },
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                'Private lists are never shown here.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const ShellBottomInsetSliver(),
        ],
      ),
    );
  }

  Widget _failure(AppException? error, {required bool people}) {
    if (error is FeatureDisabledException) {
      return const AppEmptyView(
        icon: Icons.list_alt_outlined,
        title: "Lists aren't available right now",
        subtitle: 'Please try again in a little while.',
      );
    }
    if (error is ProtectedAccountException) {
      final handle = widget.handle ?? '';
      return ProtectedPostsView(
        title: 'These Lists are protected',
        message:
            'Only approved followers can see '
            '${handle.isEmpty ? 'this account’s' : '@$handle’s'} Lists.',
        action: people ? _FollowOwner(userId: widget.userId) : null,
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
  }
}

/// Follow, for the owner of protected Lists. Nothing until the viewer's
/// relationship to them is known.
class _FollowOwner extends StatefulWidget {
  const _FollowOwner({required this.userId});

  final String userId;

  @override
  State<_FollowOwner> createState() => _FollowOwnerState();
}

class _FollowOwnerState extends State<_FollowOwner> {
  RelationshipCubit? _cubit;
  bool _followsViewer = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<GraphRepository>();
    try {
      final known = await repository.profileRelationshipFor(widget.userId);
      if (!mounted) return;
      setState(() {
        _followsViewer = known.followedBy ?? false;
        _cubit = RelationshipCubit(
          graphRepository: repository,
          userId: widget.userId,
          initial: known.relationship,
        );
      });
    } on AppException {
      // The profile still has the button.
    }
  }

  @override
  void dispose() {
    unawaited(_cubit?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_cubit) {
    null => const SizedBox.shrink(),
    final cubit => BlocProvider<RelationshipCubit>.value(
      value: cubit,
      child: FollowButton(
        followedBy: _followsViewer,
        large: true,
        primary: true,
      ),
    ),
  };
}
