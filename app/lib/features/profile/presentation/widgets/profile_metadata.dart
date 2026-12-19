part of 'profile_header.dart';

/// One icon + text item of the meta row under the bio ("Joined October 2026",
/// the location). The icon is decoration: the text alone is spoken, or
/// [semanticLabel] when the text needs a word before it. Wraps, so large text
/// never overflows.
class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.text,
    this.semanticLabel,
    this.onDark = false,
  });

  /// On the navy hero: muted-on-dark text.
  final bool onDark;
  final IconData icon;
  final String text;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = onDark
        ? AppPalette.mutedOnDark
        : theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodyMedium?.copyWith(color: muted);
    // The icon is centred on the first text line, however far the text wraps.
    final line = MediaQuery.textScalerOf(context)
        .scale((style?.fontSize ?? 14) * (style?.height ?? 1.4));
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: line,
            child: Icon(icon, size: AppIconSize.sm, color: muted),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(child: Text(text, style: style)),
      ],
    );
    final label = semanticLabel;
    if (label == null) return row;
    return Semantics(label: label, excludeSemantics: true, child: row);
  }
}
