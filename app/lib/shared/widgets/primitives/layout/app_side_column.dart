import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// One quick link in the [AppSideColumn]; only for destinations that exist.
class AppSideLink {
  const AppSideLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;
}

/// The right-hand column of the desktop shell: the [sections] a feature adds
/// and a list of [links]. No account card: the rail's account chip is the
/// viewer's own entry (roadmap P1-8). Purely presentational: it reads no state and
/// makes no call; the caller passes what is already loaded. Scrolls when it
/// does not fit.
class AppSideColumn extends StatelessWidget {
  const AppSideColumn({
    super.key,
    this.header,
    this.sections = const [],
    required this.links,
  });

  /// A widget above everything else: the search pill. Presentational
  /// like the rest; its own gating is the caller's (null draws nothing).
  final Widget? header;

  /// Self-contained cards between the header and the links, top to
  /// bottom ("You might like" today; W4 adds "Talked about today"). Each one owns
  /// its data, its gating and its bottom margin (the `AppSpacing.md` gap), and
  /// hides itself when it has nothing to show, so an empty section leaves no
  /// gap.
  final List<Widget> sections;
  final List<AppSideLink> links;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      primary: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) ...[
            header!,
            const SizedBox(height: AppSpacing.md),
          ],
          ...sections,
          if (links.isNotEmpty) AppSideLinks(links: links),
        ],
      ),
    );
  }
}

/// The quick links under the [AppSideColumn]'s cards: small muted words on
/// one line, wrapping when they do not fit (48 dp each).
class AppSideLinks extends StatelessWidget {
  const AppSideLinks({super.key, required this.links});

  final List<AppSideLink> links;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Material(
        type: MaterialType.transparency,
        child: Wrap(
          children: [
            for (final link in links)
              Semantics(
                button: true,
                child: InkWell(
                  onTap: link.onTap,
                  borderRadius: BorderRadius.circular(AppRadius.thumb),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSpacing.minTapTarget,
                      minWidth: AppSpacing.minTapTarget,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(link.label, style: style),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
