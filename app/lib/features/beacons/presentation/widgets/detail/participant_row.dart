import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/user/person_row.dart';
import '../../../../../shared/widgets/user/verified_badge.dart';
import '../../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../cards/plan_card_frame.dart';

/// One person of a plan: their picture, name and [detail] (the handle, or
/// "Organiser"). The text is the tap target and speaks as one label;
/// [trailing] holds the organiser's menu.
class ParticipantRow extends StatelessWidget {
  const ParticipantRow({
    super.key,
    required this.participant,
    this.detail,
    this.onTap,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(vertical: AppSpacing.sm),
  });

  final pb.Participant participant;

  /// The line under the name; null: the handle.
  final String? detail;
  final VoidCallback? onTap;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final u = applyUserSummaryOverlay(
      participant.user,
      watchUserSummary(context, participant.user.userId),
    );
    final name = u.displayName.isEmpty ? u.handle : u.displayName;
    final detail = this.detail ?? '@${u.handle}';
    final note = participant.note;
    final verified = verifiedKindOf(
      brand: u.verified,
      subscriber: u.subscriptionVerified,
    );
    return PersonRow(
      name: name,
      avatarUrl: u.avatarUrl,
      avatarName: name,
      detail: detail,
      verified: verified,
      nameMaxLines: 2,
      // The tick's own node is excluded with the rest: it is said here.
      semanticsLabel: [
        name,
        ?verified?.label,
        detail,
        if (note.isNotEmpty) note,
      ].join(', '),
      onTap: onTap,
      padding: padding,
      trailing: trailing,
    );
  }
}

/// A request to join: the person, their note in full, and [actions].
class PlanRequestCard extends StatelessWidget {
  const PlanRequestCard({
    super.key,
    required this.participant,
    required this.actions,
    this.onTap,
    this.menu,
  });

  final pb.Participant participant;
  final Widget actions;
  final VoidCallback? onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) => PlanCardFrame(
    onTap: null,
    radius: AppRadius.box,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ParticipantRow(
            participant: participant,
            onTap: onTap,
            trailing: menu,
            padding: EdgeInsets.zero,
          ),
          if (participant.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            ExcludeSemantics(
              child: Text(
                '“${participant.note}”',
                style: AppTextStyles.dzBody(Theme.of(context)).copyWith(
                  fontSize: AppFontSize.body,
                  height: 22 / 15,
                  color: context.appColors.text2,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.smd),
          actions,
        ],
      ),
    ),
  );
}
