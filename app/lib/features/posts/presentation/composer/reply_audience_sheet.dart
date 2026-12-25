import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../domain/reply_audience.dart';

/// The leading icon of an audience: globe, person with a check, "@".
IconData replyAudienceIcon(ReplyAudience audience) => switch (audience) {
  ReplyAudience.everyone => Icons.public,
  ReplyAudience.following => Icons.how_to_reg_outlined,
  ReplyAudience.mentionedOnly => Icons.alternate_email,
};

/// The "Who can reply?" sheet of the composer: the three launch
/// options, each with a leading icon and a radio on the right, [selected]
/// checked. Picking one closes the sheet and returns it; dismissing returns
/// null. A bottom sheet on phones and desktop, like the app's other pickers
/// (Material caps its width on wide screens); on the tablet layout
/// (600-1199 dp) a menu hung from [anchor] (the "Everyone can reply" link).
Future<ReplyAudience?> showReplyAudienceSheet(
  BuildContext context, {
  required ReplyAudience selected,
  BuildContext? anchor,
  VoidCallback? onLabel,
}) {
  return showAppSheet<ReplyAudience>(
    context: context,
    material: const MaterialSheetOptions(showDragHandle: true),
    onTablet: AppSheetOnTablet.menu,
    anchor: anchor,
    builder: (_) => ReplyAudienceSheet(selected: selected, onLabel: onLabel),
  );
}

/// The way from a sheet of the composer to the post's label.
class PostLabelRow extends StatelessWidget {
  const PostLabelRow({super.key, required this.onTap, this.role});

  final VoidCallback onTap;
  final SemanticsRole? role;

  @override
  Widget build(BuildContext context) => SheetOptionRow(
    icon: Icons.sell_outlined,
    label: 'Label this post',
    role: role,
    onTap: () {
      Navigator.of(context).pop();
      onTap();
    },
  );
}

class ReplyAudienceSheet extends StatelessWidget {
  const ReplyAudienceSheet({super.key, required this.selected, this.onLabel});

  final ReplyAudience selected;

  /// Opens the post's label instead; null: this post takes none.
  final VoidCallback? onLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  'Who can reply?',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ),
            for (final audience in ReplyAudience.values)
              SheetOptionRow(
                icon: replyAudienceIcon(audience),
                label: audience.optionLabel,
                selected: audience == selected,
                onTap: () => Navigator.of(context).pop(audience),
                trailing: Icon(
                  audience == selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: AppIconSize.lg,
                  color: audience == selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (onLabel case final onLabel?) ...[
              const Divider(),
              PostLabelRow(onTap: onLabel),
            ],
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
