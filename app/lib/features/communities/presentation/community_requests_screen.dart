import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/format/relative_time.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../data/communities_repository.dart';
import 'bloc/community_requests_cubit.dart';
import 'communities_error_messages.dart';
import 'widgets/community_unavailable_view.dart';

/// `/communities/:id/requests`: the people asking to join a private
/// community, oldest first, for its owner and moderators (the server answers
/// FORBIDDEN `not_moderator` to anyone else, shown as a sentence). Approve
/// makes them a member (they get a notification); Decline is silent and they
/// may ask again in a week. A tap on a person opens their profile.
class CommunityRequestsScreen extends StatefulWidget {
  const CommunityRequestsScreen({
    super.key,
    required this.communityId,
    this.now,
  });

  final String communityId;

  /// Reference time of the relative times; the clock when null (tests pass one).
  final DateTime? now;

  @override
  State<CommunityRequestsScreen> createState() =>
      _CommunityRequestsScreenState();
}

class _CommunityRequestsScreenState extends State<CommunityRequestsScreen> {
  late final CommunityRequestsCubit _requests = CommunityRequestsCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
  )..load();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.maxScrollExtent > 0 &&
          p.pixels >= p.maxScrollExtent * kPrefetchFraction) {
        _requests.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _requests.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communityPath(widget.communityId));
    }
  }

  Future<void> _answer(pb.CommunityMember request, {required bool ok}) async {
    final user = request.user.user;
    final error = ok
        ? await _requests.approve(user.userId)
        : await _requests.decline(user.userId);
    if (!mounted) return;
    final name = user.displayName.isNotEmpty ? user.displayName : user.handle;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            error != null
                ? communitiesErrorMessage(error)
                : ok
                ? '$name is now a member.'
                : 'Request declined.',
          ),
        ),
      );
  }

  Widget _centered(Widget child) =>
      Center(child: SingleChildScrollView(child: child));

  Widget _body(CommunityRequestsState state) {
    final error = state.error;
    if (state.status == CommunityRequestsStatus.loading) {
      return const UserListSkeleton(semanticsLabel: 'Loading join requests');
    }
    if (state.status == CommunityRequestsStatus.error && error != null) {
      if (error is NotFoundException) {
        return _centered(const CommunityUnavailableView());
      }
      if (error is CommunityForbiddenException ||
          error is FeatureDisabledException) {
        return _centered(
          AppEmptyView(
            icon: Icons.lock_outline,
            title: communitiesErrorMessage(error),
          ),
        );
      }
      return _centered(AppErrorView(error: error, onRetry: _requests.load));
    }
    if (state.requests.isEmpty && !state.hasMore) {
      return RefreshIndicator(
        onRefresh: _requests.load,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: const Center(
                child: AppEmptyView(
                  icon: Icons.how_to_reg_outlined,
                  title: 'No requests',
                  subtitle:
                      'When someone asks to join this private community, '
                      'they show up here.',
                ),
              ),
            ),
          ),
        ),
      );
    }
    final now = widget.now ?? DateTime.now();
    final footer =
        state.status == CommunityRequestsStatus.loadingMore ||
        state.loadMoreFailed ||
        (state.hasMore && state.requests.isEmpty);
    return RefreshIndicator(
      onRefresh: _requests.load,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.requests.length + (footer ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == state.requests.length) {
            if (state.loadMoreFailed) {
              return TextButton(
                onPressed: _requests.loadMore,
                child: const Text("Couldn't load more. Retry"),
              );
            }
            if (state.status != CommunityRequestsStatus.loadingMore) {
              return TextButton(
                onPressed: _requests.loadMore,
                child: const Text('Load more'),
              );
            }
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final request = state.requests[i];
          final user = request.user.user;
          return JoinRequestRow(
            key: ValueKey('request-${user.userId}'),
            request: request,
            now: now,
            busy: state.busy.contains(user.userId),
            onOpen: () => context.push(AppRouter.profilePath(user.handle)),
            onApprove: () => _answer(request, ok: true),
            onDecline: () => _answer(request, ok: false),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(title: 'Join requests', onBack: _back),
              Expanded(
                child:
                    BlocBuilder<CommunityRequestsCubit, CommunityRequestsState>(
                      bloc: _requests,
                      builder: (context, state) => _body(state),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One join request: the person (avatar, name, @handle, when they asked)
/// and the two answers, Approve (strong) and Decline (outlined), each a
/// 48 dp pill. On a narrow width the answers wrap under the person.
class JoinRequestRow extends StatelessWidget {
  const JoinRequestRow({
    super.key,
    required this.request,
    required this.now,
    required this.busy,
    required this.onOpen,
    required this.onApprove,
    required this.onDecline,
  });

  final pb.CommunityMember request;
  final DateTime now;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final user = request.user.user;
    final name = user.displayName.isNotEmpty ? user.displayName : user.handle;
    final at = request.user.hasSince() ? request.user.since.toDateTime() : null;
    final asked = at == null ? '' : 'Asked ${formatRelativeTime(at, now)}';
    final spokenAsked = at == null
        ? ''
        : 'asked ${formatRelativeTimeSpoken(at, now)}';
    final person = Semantics(
      button: true,
      label: [
        name,
        '@${user.handle}',
        if (spokenAsked.isNotEmpty) spokenAsked,
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onOpen,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            children: [
              AppAvatar(url: user.avatarUrl, name: name, radius: 20),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [
                        '@${user.handle}',
                        if (asked.isNotEmpty) asked,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final answers = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Decline $name',
          excludeSemantics: true,
          onTap: busy ? null : onDecline,
          child: AppPillButton(
            label: 'Decline',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: busy ? null : onDecline,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Semantics(
          button: true,
          label: 'Approve $name',
          excludeSemantics: true,
          onTap: busy ? null : onApprove,
          child: AppPillButton(
            label: 'Approve',
            compact: true,
            variant: AppButtonVariant.navy,
            onPressed: busy ? null : onApprove,
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: LayoutBuilder(
          builder: (context, c) => c.maxWidth < 420
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    person,
                    const SizedBox(height: AppSpacing.xs),
                    Align(alignment: Alignment.centerRight, child: answers),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: person),
                    const SizedBox(width: AppSpacing.sm),
                    answers,
                  ],
                ),
        ),
      ),
    );
  }
}
