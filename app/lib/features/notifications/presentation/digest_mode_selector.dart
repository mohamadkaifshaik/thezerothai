import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart'
    as notif_proto;

/// Opt-in calm digest selector (Off / Daily / Weekly) for notification settings
/// (Phase 5, FEATURE_ETHICAL_ENGAGEMENT).
class DigestModeSelector extends StatelessWidget {
  const DigestModeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final notif_proto.DigestMode value;
  final ValueChanged<notif_proto.DigestMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effective = value == notif_proto.DigestMode.DIGEST_MODE_UNSPECIFIED
        ? notif_proto.DigestMode.DIGEST_MODE_OFF
        : value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Calm digest',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Optional summary of followed activity. Never sends trending or outrage alerts.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<notif_proto.DigestMode>(
          segments: const [
            ButtonSegment(
              value: notif_proto.DigestMode.DIGEST_MODE_OFF,
              label: Text('Off'),
            ),
            ButtonSegment(
              value: notif_proto.DigestMode.DIGEST_MODE_DAILY,
              label: Text('Daily'),
            ),
            ButtonSegment(
              value: notif_proto.DigestMode.DIGEST_MODE_WEEKLY,
              label: Text('Weekly'),
            ),
          ],
          selected: {effective},
          onSelectionChanged: (selection) {
            if (selection.isNotEmpty) {
              onChanged(selection.first);
            }
          },
        ),
      ],
    );
  }
}
