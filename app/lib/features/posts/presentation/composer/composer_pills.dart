part of 'composer_screen.dart';

// What a post is set to, above its words: who can reply, and its label.

/// The colours of a settings pill: outlined, or tinted when it holds a
/// choice other than the default.
({Color fill, Color ink, Color line}) _pillColors(
  BuildContext context, {
  required bool chosen,
}) {
  final theme = Theme.of(context);
  final light = theme.brightness == Brightness.light;
  if (chosen) {
    return (
      fill: light
          ? AppPostDetail.authorFillLight
          : theme.colorScheme.secondaryContainer,
      ink: light
          ? AppPostDetail.authorInkLight
          : theme.colorScheme.onSecondaryContainer,
      line: light ? AppPalette.teal : theme.colorScheme.secondary,
    );
  }
  return (
    fill: AppPostDetail.replyBarFill(context),
    ink: theme.colorScheme.onSurface,
    line: AppPostDetail.controlBorder(context),
  );
}

/// A 40 dp pill inside a 48 dp target: an icon and a label, one button.
class _SettingsPill extends StatelessWidget {
  const _SettingsPill({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.chosen = false,
    this.semanticsLabel,
    this.hint,
    this.trailingChevron = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onPressed;
  final bool chosen;
  final String? semanticsLabel;
  final String? hint;
  final bool trailingChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _pillColors(context, chosen: chosen);
    final enabled = onPressed != null;
    final ink = enabled ? c.ink : theme.disabledColor;
    final radius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel ?? label,
      hint: hint,
      excludeSemantics: true,
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.xxl),
        child: Center(
          widthFactor: 1,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: Ink(
                decoration: BoxDecoration(
                  color: c.fill,
                  borderRadius: radius,
                  border: Border.all(color: c.line),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconTheme.merge(
                          data: IconThemeData(color: ink, size: 18),
                          child: icon,
                        ),
                        if (label.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              // Two lines at large text, so it stays whole.
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: ink,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                        if (trailingChevron) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.arrow_drop_down, size: 20, color: ink),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Everyone can reply ▾": opens the "Who can reply?" sheet.
class _ReplyAudiencePill extends StatelessWidget {
  const _ReplyAudiencePill({
    required this.audience,
    required this.enabled,
    required this.onChanged,
  });

  final ReplyAudience audience;
  final bool enabled;
  final ValueChanged<ReplyAudience> onChanged;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (anchor) => _SettingsPill(
        icon: Icon(replyAudienceIcon(audience)),
        label: audience.linkLabel,
        chosen: audience != ReplyAudience.everyone,
        hint: 'Choose who can reply',
        trailingChevron: true,
        onPressed: enabled
            ? () async {
                final picked = await showReplyAudienceSheet(
                  anchor,
                  selected: audience,
                  anchor: anchor,
                );
                if (picked != null) onChanged(picked);
              }
            : null,
      ),
    );
  }
}

/// The label pill: a tag icon alone until a label is chosen, then its name.
class _ContentLabelPill extends StatelessWidget {
  const _ContentLabelPill({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final PostContentLabel selected;
  final bool enabled;
  final ValueChanged<PostContentLabel> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = selected != PostContentLabel.none;
    return _SettingsPill(
      icon: const Icon(Icons.sell_outlined),
      label: chosen ? selected.displayLabel : '',
      chosen: chosen,
      semanticsLabel: chosen
          ? 'Label: ${selected.displayLabel}'
          : 'Add a label',
      hint: 'Choose a label for this post',
      onPressed: enabled
          ? () async {
              final picked = await showAppSheet<PostContentLabel>(
                context: context,
                material: const MaterialSheetOptions(showDragHandle: true),
                builder: (_) => _ContentLabelSheet(selected: selected),
              );
              if (picked != null) onChanged(picked);
            }
          : null,
    );
  }
}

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
