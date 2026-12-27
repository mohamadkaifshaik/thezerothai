import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../beacons/presentation/beacons_error_messages.dart';
import '../../../beacons/presentation/bloc/plans_session.dart';
import '../bloc/join_requests_cubit.dart';

/// Decline and Accept on a request to join the viewer's plan, answered from
/// the row. Once sent it says what the answer was; a request it knows nothing
/// about links to the plan's People page.
class JoinRequestAnswer extends StatelessWidget {
  const JoinRequestAnswer({
    super.key,
    required this.requests,
    required this.requestKey,
    required this.handle,
  });

  final JoinRequestsCubit requests;
  final JoinRequestKey requestKey;
  final String handle;

  Future<void> _answer(BuildContext context, {required bool accept}) async {
    final messenger = ScaffoldMessenger.of(context);
    final plans = context.read<PlansSession?>();
    if (!accept) {
      final sure = await showAppAlertConfirm(
        context,
        title: "Decline @$handle's request?",
        message: 'They can ask again later.',
        confirmLabel: 'Decline',
        destructive: true,
      );
      if (!sure) return;
    }
    final error = await requests.answer(requestKey, accept: accept);
    if (error != null) {
      messenger.showAppSnack(beaconsErrorMessage(error));
    } else {
      plans?.refreshAfterWrite();
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocSelector<
        JoinRequestsCubit,
        Map<JoinRequestKey, JoinRequest>,
        JoinRequestStatus?
      >(
        bloc: requests,
        selector: (state) => state[requestKey]?.status,
        builder: (context, status) => switch (status) {
          JoinRequestStatus.closed => const SizedBox.shrink(),
          JoinRequestStatus.accepted => const _Answered('Accepted'),
          JoinRequestStatus.declined => const _Answered('Declined'),
          JoinRequestStatus.unknown => AppPillButton(
            label: 'Review request',
            variant: AppButtonVariant.outline,
            compact: true,
            onPressed: () =>
                context.push(AppRouter.planPeoplePath(requestKey.$1)),
          ),
          JoinRequestStatus.open || JoinRequestStatus.answering => Wrap(
            spacing: AppSpacing.sm,
            children: [
              AppPillButton(
                label: 'Decline',
                semanticsLabel: "Decline @$handle's request",
                variant: AppButtonVariant.outline,
                compact: true,
                onPressed: status == JoinRequestStatus.answering
                    ? null
                    : () => unawaited(_answer(context, accept: false)),
              ),
              AppPillButton(
                label: 'Accept',
                semanticsLabel: "Accept @$handle's request",
                variant: AppButtonVariant.navy,
                compact: true,
                busy: status == JoinRequestStatus.answering,
                busySemanticsLabel: 'Answering',
                onPressed: () => unawaited(_answer(context, accept: true)),
              ),
            ],
          ),
          null => const _Waiting(),
        },
      );
}

class _Answered extends StatelessWidget {
  const _Answered(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: AppTextStyles.dzSubtitle(Theme.of(context))
          .copyWith(fontWeight: AppTypeTokens.weightUi),
    ),
  );
}

/// The buttons' line while it is not known whether the request is open.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: AppSpacing.minTapTarget,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: AppSkeletonScope(
        semanticsLabel: 'Loading the request',
        child: AppSkeletonBlock(
          width: 2 * AppSpacing.minButtonWidth,
          height: AppSize.pillCompact,
          radius: AppRadius.pill,
        ),
      ),
    ),
  );
}
