part of 'profile_header.dart';

/// One icon + text item of the meta row under the bio ("Joined October 2026",
/// the location, the website host). The icon is decoration: the text alone is
/// spoken, or [semanticLabel] when the text needs a word before it ("Website:
/// example.com"). Wraps, so large text never overflows.
///
/// With [onTap] it is a link: accent text, one line, a 48dp target.
class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.text,
    this.semanticLabel,
    this.onTap,
    this.looksLikeLink = false,
    this.onDark = false,
  });

  /// On the navy hero: muted-on-dark text, teal links.
  final bool onDark;
  final IconData icon;
  final String text;
  final String? semanticLabel;
  final VoidCallback? onTap;

  /// Draws the link look (accent, one line, a 48dp row) without [onTap]: an
  /// inert link in a preview, read as plain text.
  final bool looksLikeLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = onDark
        ? AppPalette.mutedOnDark
        : theme.colorScheme.onSurfaceVariant;
    final link = onTap != null || looksLikeLink;
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: link
          ? (onDark ? AppPalette.tealElectric : context.appColors.accentText)
          : muted,
    );
    // The icon is centred on the first text line, however far the text wraps.
    final line = MediaQuery.textScalerOf(context)
        .scale((style?.fontSize ?? 14) * (style?.height ?? 1.4));
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: link
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: line,
            child: Icon(icon, size: AppIconSize.sm, color: muted),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            text,
            style: style,
            maxLines: link ? 1 : null,
            overflow: link ? TextOverflow.ellipsis : null,
          ),
        ),
      ],
    );
    if (link) {
      final box = ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTapTarget,
          minWidth: AppSpacing.minTapTarget,
        ),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          child: row,
        ),
      );
      final tap = onTap;
      if (tap == null) {
        return Semantics(
          label: semanticLabel ?? text,
          excludeSemantics: true,
          child: box,
        );
      }
      return Semantics(
        link: true,
        label: semanticLabel ?? text,
        onTap: tap,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: tap,
          // Over the navy hero the ink is pearl, not the theme's.
          focusColor: onDark ? AppProfileLayout.onDarkInk : null,
          hoverColor: onDark ? AppProfileLayout.onDarkInk : null,
          splashColor: onDark ? AppProfileLayout.onDarkInk : null,
          highlightColor: onDark ? AppProfileLayout.onDarkInk : null,
          child: box,
        ),
      );
    }
    final label = semanticLabel;
    if (label == null) return row;
    return Semantics(label: label, excludeSemantics: true, child: row);
  }
}
