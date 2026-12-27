import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_facepile.dart'
    show AppFacepileItem;
import '../../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../domain/beacon_labels.dart';
import '../cards/plan_card_frame.dart';

/// How a plan's page speaks of its organiser after naming them once.
String planOrganiserFirstName(pb.Beacon beacon) =>
    planOrganiserName(beacon).split(' ').first;

/// The organiser as the page names them.
String planOrganiserName(pb.Beacon beacon) =>
    beacon.organiser.displayName.isEmpty
    ? '@${beacon.organiser.handle}'
    : beacon.organiser.displayName;

/// Someone going, as the page names them.
String participantName(pb.Participant p) =>
    p.user.displayName.isEmpty ? '@${p.user.handle}' : p.user.displayName;

/// The seats of a plan, the largest thing on its page, and how many are left.
class PlanSeatsCard extends StatelessWidget {
  const PlanSeatsCard({
    super.key,
    required this.beacon,
    this.faces = const [],
    this.asked,
    this.lines = const [],
    this.onTap,
  });

  final pb.Beacon beacon;

  /// The people going this viewer may see.
  final List<pb.Participant> faces;

  /// "2 people asked", in place of the plan's size.
  final String? asked;

  /// Quiet lines under it.
  final List<String> lines;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    // The organiser's seat is not one of the plan's open spots.
    final total = beacon.openSpots + 1;
    final left = planSpotsText(beacon);
    final rest = asked == null ? ' of $total' : ', $asked';
    return Semantics(
      key: const ValueKey('plan-people-card'),
      container: true,
      button: onTap != null,
      label: ['$left$rest', ...lines].join('. '),
      onTap: onTap,
      excludeSemantics: true,
      child: PlanCardFrame(
        onTap: onTap,
        radius: AppRadius.box,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSeats(
                      total: total,
                      taken: beacon.acceptedCount + 1,
                      size: phone ? 38 : 44,
                      faces: [
                        AppFacepileItem(
                          url: beacon.organiser.avatarUrl,
                          name: planOrganiserName(beacon),
                        ),
                        for (final p in faces)
                          AppFacepileItem(
                            url: p.user.avatarUrl,
                            name: participantName(p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text.rich(
                      TextSpan(
                        text: left,
                        children: [
                          TextSpan(
                            text: rest,
                            style: asked != null
                                ? null
                                : TextStyle(
                                    fontWeight: AppTypeTokens.weightBody,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                          ),
                        ],
                      ),
                      style: AppTextStyles.dzCardTitle(theme),
                    ),
                    for (final line in lines)
                      Text(line, style: AppTextStyles.dzMeta(theme)),
                  ],
                ),
              ),
              if (onTap != null)
                DzIcon(
                  DzIcons.chevronRight,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
