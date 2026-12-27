import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../domain/beacon_labels.dart';

/// What a [PlanLine] says after the time: the viewer's part in the plan, or
/// the spots left when they have none. A plan that is off says that instead.
String planLineNote(pb.BeaconView view) {
  final b = view.beacon;
  if (b.status == pb.BeaconStatus.BEACON_STATUS_CANCELLED ||
      b.status == pb.BeaconStatus.BEACON_STATUS_ENDED) {
    return statusLabel(b.status).toLowerCase();
  }
  final viewer = view.viewer;
  if (viewer.canManage || viewer.role == pb.ViewerRole.VIEWER_ROLE_ORGANISER) {
    return "you're hosting";
  }
  return switch (viewer.participantState) {
    pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED => "you're going",
    pb.ParticipantState.PARTICIPANT_STATE_REQUESTED =>
      'waiting for ${b.organiser.displayName.isEmpty ? '@${b.organiser.handle}' : b.organiser.displayName}',
    _ => planSpotsText(b).toLowerCase(),
  };
}

/// One plan in a box of the side column: the day on a mint tile, the title,
/// and the time with [planLineNote].
class PlanLine extends StatelessWidget {
  const PlanLine({
    super.key,
    required this.view,
    required this.onTap,
    this.note,
    this.trailing,
  });

  final pb.BeaconView view;
  final VoidCallback onTap;

  /// Said after the time in place of [planLineNote].
  final String? note;

  /// At the end of the line (the seats); under it at large text.
  final Widget? trailing;

  static const _tile = Size(48, 52);

  /// The room above and below each line of a box.
  static const double gap = 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = view.beacon;
    final start = b.startAt.toDateTime().toLocal();
    final note = this.note ?? planLineNote(view);
    // At large text what stands at the end goes under the words.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Semantics(
      button: true,
      label: '${b.title}, ${formatScheduledTime(start)}, $note',
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: gap,
          ),
          child: Row(
            spacing: AppSpacing.smd,
            children: [
              _day(context, start),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                    Text(
                      '${formatScheduledClock(start)}, $note',
                      maxLines: large ? 3 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (large) ?trailing,
                  ],
                ),
              ),
              if (!large) ?trailing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _day(BuildContext context, DateTime start) {
    final colors = context.appColors;
    final locale = Localizations.localeOf(context).toString();
    TextStyle line(double size, FontWeight weight) => TextStyle(
      fontFamily: AppFonts.body,
      color: colors.accentText,
      fontSize: size,
      fontWeight: weight,
      height: 1.16,
    );
    return Container(
      constraints: BoxConstraints(
        minWidth: _tile.width,
        minHeight: _tile.height,
      ),
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: context.appColors.tealTint,
        borderRadius: BorderRadius.circular(AppRadius.thumb),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            DateFormat.E(locale).format(start),
            style: line(AppFontSize.badge, AppTypeTokens.weightUi),
          ),
          Text(
            DateFormat.d(locale).format(start),
            style: line(AppFontSize.heading, AppTypeTokens.weightDisplay),
          ),
        ],
      ),
    );
  }
}
