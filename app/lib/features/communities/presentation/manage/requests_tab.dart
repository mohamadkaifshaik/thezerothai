import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/user/person_row.dart';
import '../../../graph/presentation/bloc/common_ground_cubit.dart';
import '../../../graph/presentation/widgets/common_ground_line.dart';
import '../../../graph/presentation/widgets/shared_line_builder.dart';
import '../bloc/community_requests_cubit.dart';
import '../communities_error_messages.dart';
import 'manage_list.dart';

/// Who asked to join a private community, oldest first, each with what the
/// moderator shares with them. The person is told of an approval, not of a
/// decline.
class RequestsTab extends StatefulWidget {
  const RequestsTab({super.key, required this.requests, this.now});

  final CommunityRequestsCubit requests;

  /// Reference time of the relative times; the clock when null (tests pass one).
  final DateTime? now;

  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  CommonGroundCubit? _common;

  @override
  void initState() {
    super.initState();
    _common = commonGroundOf(context);
  }

  @override
  void dispose() {
    unawaited(_common?.close());
    super.dispose();
  }

  Future<void> _answer(pb.CommunityMember request, {required bool ok}) async {
    final user = request.user.user;
    final error = ok
        ? await widget.requests.approve(user.userId)
        : await widget.requests.decline(user.userId);
    if (!mounted) return;
    showAppSnack(
      context,
      error != null
          ? communitiesErrorMessage(error)
          : ok
          ? '${_nameOf(request)} is now a member.'
          : 'Request declined.',
    );
  }

  static String _nameOf(pb.CommunityMember request) {
    final user = request.user.user;
    return user.displayName.isNotEmpty ? user.displayName : user.handle;
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<CommunityRequestsCubit, CommunityRequestsState>(
        bloc: widget.requests,
        builder: (context, state) {
          final now = widget.now ?? DateTime.now();
          unawaited(
            _common?.look([for (final r in state.requests) r.user.user.userId]),
          );
          return ManageList(
            loading: state.status == CommunityRequestsStatus.loading,
            loadingLabel: 'Loading join requests',
            error: state.status == CommunityRequestsStatus.error
                ? state.error
                : null,
            empty: const AppEmptyView(
              icon: DzIcons.personAdd,
              title: 'No requests',
              subtitle:
                  'When someone asks to join this private community, they '
                  'show up here.',
            ),
            onLoad: widget.requests.load,
            onMore: () => unawaited(widget.requests.loadMore()),
            hasMore: state.hasMore,
            loadingMore: state.status == CommunityRequestsStatus.loadingMore,
            moreFailed: state.loadMoreFailed,
            rows: [
              for (final request in state.requests)
                CommonGroundLine(
                  key: ValueKey('request-${request.user.user.userId}'),
                  cubit: _common,
                  userId: request.user.user.userId,
                  builder: (context, line) => _row(
                    request,
                    line,
                    now,
                    busy: state.busy.contains(request.user.user.userId),
                  ),
                ),
            ],
            tail: const ManageNote(
              'If you decline, they can ask again after a week.',
            ),
          );
        },
      );

  Widget _row(
    pb.CommunityMember request,
    String? line,
    DateTime now, {
    required bool busy,
  }) {
    final user = request.user.user;
    final name = _nameOf(request);
    final at = request.user.hasSince() ? request.user.since.toDateTime() : null;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PersonRow(
            name: name,
            avatarUrl: user.avatarUrl,
            avatarSize: 48,
            detail: '@${user.handle}',
            trailing: at == null
                ? null
                : Text(
                    formatRelativeTime(at, now),
                    style: AppTextStyles.dzMeta(Theme.of(context)),
                  ),
            below: [
              if (line != null)
                Text(line, style: PersonRow.detailStyle(Theme.of(context))),
            ],
            onTap: () => context.push(AppRouter.profilePath(user.handle)),
            semanticsLabel: [
              name,
              '@${user.handle}',
              if (at != null) 'asked ${formatRelativeTimeSpoken(at, now)}',
              ?line,
            ].join(', '),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: PersonRow.textInset,
              bottom: AppSpacing.xs,
            ),
            child: ManageAnswers(
              of: name,
              busy: busy,
              onApprove: () => _answer(request, ok: true),
              onDecline: () => _answer(request, ok: false),
            ),
          ),
        ],
      ),
    );
  }
}
