part of 'composer_screen.dart';

/// Who can reply: opens the "Who can reply?" sheet, which also leads to the
/// post's label ([onLabel]).
class _ReplyAudiencePill extends StatelessWidget {
  const _ReplyAudiencePill({
    required this.audience,
    required this.onChanged,
    required this.onLabel,
  });

  final ReplyAudience audience;

  /// Null while the post is being sent.
  final ValueChanged<ReplyAudience>? onChanged;
  final VoidCallback? onLabel;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final onChanged = this.onChanged;
    return Builder(
      builder: (anchor) => ComposerPill(
        icon: DzIcons.reply,
        label: phone ? audience.optionLabel : audience.linkLabel,
        semanticsLabel: audience.linkLabel,
        hint: 'Choose who can reply',
        onPressed: onChanged == null
            ? null
            : () async {
                final picked = await showReplyAudienceSheet(
                  anchor,
                  selected: audience,
                  anchor: anchor,
                  onLabel: onLabel,
                );
                if (picked != null) onChanged(picked);
              },
      ),
    );
  }
}

/// Asks for the label of the post; null keeps [selected].
Future<PostContentLabel?> _chooseContentLabel(
  BuildContext context,
  PostContentLabel selected,
) => showAppSheet<PostContentLabel>(
  context: context,
  material: const MaterialSheetOptions(showDragHandle: true),
  builder: (_) => _ContentLabelSheet(selected: selected),
);

class _ContentLabelSheet extends StatelessWidget {
  const _ContentLabelSheet({required this.selected});

  final PostContentLabel selected;

  static IconData _icon(PostContentLabel label) => switch (label) {
    PostContentLabel.none => Icons.label_off_outlined,
    PostContentLabel.fact => Icons.fact_check_outlined,
    PostContentLabel.opinion => Icons.chat_bubble_outline,
    PostContentLabel.rumor => Icons.hearing_outlined,
    PostContentLabel.humor => Icons.sentiment_satisfied_alt_outlined,
    PostContentLabel.question => Icons.help_outline,
  };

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
                  'Label this post',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ),
            for (final label in PostContentLabel.values)
              SheetOptionRow(
                icon: _icon(label),
                label: label.displayLabel,
                selected: label == selected,
                onTap: () => Navigator.of(context).pop(label),
                trailing: Icon(
                  label == selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: AppIconSize.lg,
                  color: label == selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
