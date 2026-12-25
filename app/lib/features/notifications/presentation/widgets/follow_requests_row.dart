import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/shell/app_drawer.dart'
    show
        followRequestBadgeSpoken,
        followRequestBadgeText,
        followRequestsEntryVisible;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/user/requests_entry_row.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import 'follow_requests_card.dart';

/// "Follow requests" with its count at the top of the Notifications list:
/// the entry to `/follow-requests` that works at every width (the drawer is
/// a phone surface). Drawn only under the shared rule
/// (`followRequestsEntryVisible`) and with a pending count above 0; the count
/// is `GetMe.pending_follow_request_count` and nothing else (0 RPCs).
///
/// It steps aside while the follow-requests card (F16) shows beside the page
/// (the side column) or the list has a row of requests: one entry per place.
/// The same look as the card's heading: a teal tile, the title, the count
/// in a tint badge, and a chevron.
class FollowRequestsRow extends StatelessWidget {
  const FollowRequestsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final count = context.select(
      (OnboardingBloc bloc) => bloc.state.pendingFollowRequestCount,
    );
    if (count <= 0 ||
        !followRequestsEntryVisible(context) ||
        followRequestsCardBeside(context)) {
      return const SizedBox.shrink();
    }
    return KeyedSubtree(
      key: const ValueKey('notifications-follow-requests'),
      child: RequestsEntryRow(
        icon: DzIcons.personAdd,
        title: kFollowRequestsTitle,
        count: followRequestBadgeText(count),
        semanticsLabel:
            '$kFollowRequestsTitle, ${followRequestBadgeSpoken(count)}',
        onTap: () => context.push(AppRouter.followRequestsPath),
      ),
    );
  }
}

/// "Review requests" on the list's row of requests to follow: the way to
/// answer them. Nothing once none is waiting, or while the card beside the
/// page answers them.
class ReviewFollowRequests extends StatelessWidget {
  const ReviewFollowRequests({super.key});

  @override
  Widget build(BuildContext context) {
    final waiting = context.select(
      (OnboardingBloc bloc) => bloc.state.pendingFollowRequestCount,
    );
    if (waiting <= 0 ||
        !followRequestsEntryVisible(context) ||
        followRequestsCardBeside(context)) {
      return const SizedBox.shrink();
    }
    return AppPillButton(
      label: waiting == 1 ? 'Review request' : 'Review requests',
      variant: AppButtonVariant.outline,
      compact: true,
      onPressed: () => context.push(AppRouter.followRequestsPath),
    );
  }
}
