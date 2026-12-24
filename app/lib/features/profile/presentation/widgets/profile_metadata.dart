part of 'profile_header.dart';

/// One icon and text of the meta row under the bio: the location, "Joined Mar
/// 2026". The icon is decoration: the text alone is spoken, or
/// [semanticLabel] when the text needs a word before it. Wraps, so large text
/// never overflows.
class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text, this.semanticLabel});

  final IconData icon;
  final String text;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: semanticLabel ?? text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.xs,
        children: [
          Icon(icon, size: AppIconSize.sm, color: muted),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: muted),
            ),
          ),
        ],
      ),
    );
  }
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
    return Semantics(
      link: onTap != null,
      label: 'Website \u00B7 ${website.host}',
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: '${website.uri}',
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.tag),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTapTarget,
              minWidth: AppSpacing.minTapTarget,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                Icon(Icons.link_rounded, size: AppIconSize.sm, color: accent),
                // A long address must not take over the row: the whole one is
                // in the tooltip.
                Flexible(
                  child: Text(
                    website.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: accent, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
