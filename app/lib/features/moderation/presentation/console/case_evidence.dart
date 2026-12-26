import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_note.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';

/// What was reported, as it was at the newest report: who wrote it, their
/// words, and whatever else the report carries.
class CaseEvidenceCard extends StatelessWidget {
  const CaseEvidenceCard(this.evidence, {super.key, required this.target});

  final pb.CaseEvidence evidence;
  final pb.ModerationCase target;

  static const _handled = {
    'author_handle',
    'display_name',
    'text',
    'created_at',
    'avatar_url',
  };

  /// `beacon_title` -> `Plan title`, `poll_choice` -> `Poll choice`.
  static String _label(String key) {
    final words = key.replaceAll('beacon', 'plan').replaceAll('_', ' ');
    return words.isEmpty ? '' : words[0].toUpperCase() + words.substring(1);
  }

  String _field(String label) => evidence.fields
      .where((f) => f.label == label)
      .map((f) => f.value)
      .join('\n');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final e = evidence;
    final handle = _field('author_handle');
    final name = _field('display_name');
    final text = _field('text');
    final at = DateTime.tryParse(_field('created_at'));
    final who = name.isNotEmpty ? name : (handle.isEmpty ? '' : '@$handle');
    final media = e.mediaIds.length;
    return AppSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (e.messageEncrypted)
            AppNote(
              e.messageVerified
                  ? 'Encrypted message disclosed by the reporter. It matches '
                        "the sender's commitment."
                  : 'Encrypted message disclosed by the reporter. NOT '
                        "verified: it does not match the sender's commitment.",
              icon: e.messageVerified ? DzIcons.shield : null,
              tone: e.messageVerified ? AppNoteTone.info : AppNoteTone.danger,
            ),
          if (who.isNotEmpty)
            Row(
              spacing: 12,
              children: [
                AppAvatar(url: '', name: who),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(who, style: theme.textTheme.titleSmall),
                      if (name.isNotEmpty && handle.isNotEmpty)
                        Text('@$handle', style: muted),
                    ],
                  ),
                ),
              ],
            ),
          if (e.textExpired)
            Text('The copied message text has expired.', style: muted),
          if (text.isNotEmpty)
            SelectableText(text, style: theme.textTheme.bodyLarge),
          for (final f in e.fields)
            if (!_handled.contains(f.label) && f.value.isNotEmpty)
              _More(_label(f.label), f.value),
          for (final (i, m) in e.messageEdits.indexed)
            _More(
              'Edit ${i + 1} (${m.verified ? 'verified' : 'NOT verified'})',
              m.text,
            ),
          if (media > 0)
            _More(
              media == 1 ? '1 photo or video' : '$media photos or videos',
              e.mediaIds.join(', '),
            ),
          Divider(height: 1, color: context.appColors.hairline),
          if (at != null)
            Text('Written ${formatScheduledTime(at)}', style: muted),
          SelectableText('ID ${target.targetId}', style: muted),
        ],
      ),
    );
  }
}

/// One more fact under its name.
class _More extends StatelessWidget {
  const _More(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        SelectableText(value, style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
