import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../beacons/presentation/widgets/cards/plan_view_builder.dart';
import '../../../beacons/presentation/widgets/cards/small_plan_card.dart';
import 'message_bubble.dart' show BubbleAttachment;

/// Said where a shared plan cannot be shown: not for this person, or gone.
const kSharedPlanUnseen = "This plan isn't available";

/// The plan [beaconId] shared in a message, as a bubble carries it.
BubbleAttachment planAttachment(BuildContext context, String beaconId) =>
    BubbleAttachment(
      said: 'a plan',
      framed: true,
      bare: true,
      actionLabel: 'View plan',
      onAction: () => openPlan(context, beaconId),
      child: PlanMessageCard(
        key: ValueKey('plan-card-$beaconId'),
        beaconId: beaconId,
      ),
    );

/// A shared plan in a chat: the card Explore has, with its seats as they are
/// now. It is read when it is shown, as this person may see it.
class PlanMessageCard extends StatelessWidget {
  const PlanMessageCard({super.key, required this.beaconId});

  final String beaconId;

  @override
  Widget build(BuildContext context) => PlanViewBuilder(
    beaconId: beaconId,
    builder: (context, plan, {required loading}) => plan != null
        ? SmallPlanCard(
            view: plan,
            width: _width(context),
            fixedHeight: false,
            onTap: () => openPlan(context, beaconId),
          )
        : Container(
            width: _width(context),
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTapTarget,
            ),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.all(AppSpacing.smd),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              border: Border.all(color: context.appColors.controlBorder),
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Text(
              loading ? 'Loading the plan…' : kSharedPlanUnseen,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
  );

  static double _width(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile ? 270 : 320;
}
