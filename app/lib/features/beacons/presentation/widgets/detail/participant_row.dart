import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/user/person_row.dart';
import '../../../../../shared/widgets/user/verified_badge.dart';
import '../../../../profile/presentation/bloc/user_summary_cubit.dart';

/// One participant (R12, the designs' PlanPeople): a 44 dp avatar, name,
/// @handle and, on a request row for the organiser, the note. The text area
/// is the tap target (>= 48dp) and speaks name, handle and note as one
/// label; [trailing] holds the organiser's menu and [footer] (a request's
/// Decline and Accept) sits under the row. Rows are split by a hairline.
class ParticipantRow extends StatelessWidget {
  const ParticipantRow({
    super.key,
    required this.participant,
    this.showNote = false,
    this.onTap,
    this.trailing,
    this.footer,
    this.phoneRequest = false,
    this.rosterRole,
  });

  final pb.Participant participant;
  final bool showNote;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? footer;
  final bool phoneRequest;
  final String? rosterRole;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phoneRoster = rosterRole != null;
    final phoneStyle = phoneRequest || phoneRoster;
    final light = theme.brightness == Brightness.light;
    final divider = phoneStyle && light
        ? AppPalette.lightContainerHighest
        : context.appColors.hairline;
    final u = applyUserSummaryOverlay(
      participant.user,
      watchUserSummary(context, participant.user.userId),
    );
    final name = u.displayName.isEmpty ? u.handle : u.displayName;
    final title = rosterRole == 'Organiser' ? '$name (you)' : name;
    final detail = rosterRole ?? '@${u.handle}';
    final note = showNote ? participant.note : '';
    final verified = verifiedKindOf(
      brand: u.verified,
      subscriber: u.subscriptionVerified,
    );
    // The tick's own node is excluded with the rest: it is said here.
    final spoken = [
      title,
      ?verified?.label,
      detail,
      if (note.isNotEmpty) note,
    ].join(', ');
    final row = PersonRow(
      name: title,
      avatarUrl: u.avatarUrl,
      avatarName: name,
      detail: detail,
      verified: verified,
      nameMaxLines: 2,
      semanticsLabel: spoken,
      onTap: onTap,
      padding: EdgeInsets.symmetric(
        horizontal: phoneStyle ? 0 : AppSpacing.md,
        vertical: phoneRequest ? 0 : AppSpacing.sm,
      ),
      below: [
        if (note.isNotEmpty && !phoneRequest)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              note,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.appColors.text2,
              ),
            ),
          ),
      ],
      trailing: trailing,
    );
    if (phoneRequest) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Material(
          color: light ? AppPalette.white : theme.colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
            side: BorderSide(color: divider),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row,
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: light
                            ? AppPalette.lightContainerHigh
                            : theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(AppRadius.tile),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Text(
                          '“$note”',
                          style: TextStyle(
                            fontFamily: AppFonts.body,
                            fontSize: AppFontSize.label,
                            height: 20 / 14,
                            color: context.appColors.text2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                SizedBox(height: note.isEmpty ? 8 : 10),
                ?footer,
              ],
            ),
          ),
        ),
      );
    }
    final listRow = DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: divider)),
      ),
      child: footer == null
          ? (phoneRoster
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: row,
                  )
                : row)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row,
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.smd,
                  ),
                  child: footer,
                ),
              ],
            ),
    );
    return phoneRoster
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: listRow,
          )
        : listRow;
  }
}
