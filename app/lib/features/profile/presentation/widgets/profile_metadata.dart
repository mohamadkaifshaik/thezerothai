part of 'profile_header.dart';

/// Where the person is. Wraps, so large text never overflows.
class _Location extends StatelessWidget {
  const _Location(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Location: $text',
    excludeSemantics: true,
    child: _MetaRow(
      icon: DzIcons.mapPin,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      child: Text(text),
    ),
  );
}

/// A small glyph and the line it stands for.
class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.color,
    required this.child,
    this.weight,
  });

  final DzIconData icon;
  final Color color;
  final Widget child;
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 5,
    children: [
      DzIcon(icon, size: 16, color: color),
      Flexible(
        child: DefaultTextStyle.merge(
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(height: 20 / 14, color: color, fontWeight: weight),
          child: child,
        ),
      ),
    ],
  );
}

/// The profile's website, as its host. Null [onTap]: the same look, but not a
/// link (a preview).
class _WebsiteLink extends StatelessWidget {
  const _WebsiteLink({required this.website, required this.onTap});

  final ProfileWebsite website;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.appColors.accentText;
    return AppTapArea(
      child: Semantics(
        link: onTap != null,
        label: 'Website \u00B7 ${website.host}',
        onTap: onTap,
        excludeSemantics: true,
        child: Tooltip(
          message: '${website.uri}',
          child: AppInkWell(
            focusOutset: AppFocusEdge.aroundText,
            borderRadius: BorderRadius.circular(AppRadius.tag),
            onTap: onTap,
            child: _MetaRow(
              icon: DzIcons.link,
              color: accent,
              weight: AppTypeTokens.weightLabel,
              // A long address must not take over the row: the whole one is
              // in the tooltip.
              child: Text(
                website.host,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
