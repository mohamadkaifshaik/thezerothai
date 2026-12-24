import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../domain/beacon_labels.dart';
import '../detail/plan_overview.dart' show PlanCover;
import 'beacon_row.dart' show planSpoken;
import 'plan_card_frame.dart';
import 'plan_seats.dart';

/// A plan in a row that scrolls sideways: the drawing, when, what and the
/// seats. Joining and the rest are one tap further, on its page.
class SmallPlanCard extends StatelessWidget {
  const SmallPlanCard({super.key, required this.view, required this.onTap});

  final pb.BeaconView view;
  final VoidCallback onTap;

  static const double width = 200;
  static const double _cover = 84;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = view.beacon;
    return Semantics(
      button: true,
      label: planSpoken(context, view),
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: PlanCardFrame(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlanCover(activity: plan.activity, height: _cover),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          planWhenText(
                            plan.startAt.toDateTime().toLocal(),
                            use24Hour: MediaQuery.alwaysUse24HourFormatOf(
                              context,
                            ),
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.appColors.accentText,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            height: 18 / 13,
                          ),
                        ),
                        Text(
                          plan.title,
                          // Large text takes more lines.
                          maxLines:
                              MediaQuery.textScalerOf(context).scale(1) >= 1.5
                              ? 4
                              : 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.dzCardTitle(theme)
                              .copyWith(fontSize: 15, height: 20 / 15),
                        ),
                        const Spacer(),
                        const SizedBox(height: 7),
                        PlanSeats(view: view, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
