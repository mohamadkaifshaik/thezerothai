import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../buttons/app_ink_well.dart';

/// One quick link in the [AppSideColumn]; only for destinations that exist.
class AppSideLink {
  const AppSideLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;
}

/// The column beside a page: the [sections] of that page and, under them, the
/// app's [links] (none on pages whose design has none). Purely
/// presentational. Scrolls when it does not fit.
class AppSideColumn extends StatelessWidget {
  const AppSideColumn({
    super.key,
    this.sections = const [],
    required this.links,
  });

  /// Boxes, top to bottom. Each one owns its data, its gating and the gap
  /// under it (`AppSize.sideGap`), and hides itself when it has nothing to
  /// show, so an empty section leaves no gap.
  final List<Widget> sections;
  final List<AppSideLink> links;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...sections,
        if (links.isNotEmpty) AppSideLinks(links: links),
      ],
    ),
  );
}

/// The links at the foot of the [AppSideColumn]: small muted words on one
/// line, wrapping when they do not fit.
class AppSideLinks extends StatelessWidget {
  const AppSideLinks({super.key, required this.links});

  final List<AppSideLink> links;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.dzMeta(Theme.of(context));
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 2,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Wrap(
          spacing: 14,
          // Two lines of them stay a touch apart.
          runSpacing: 28,
          children: [
            for (final link in links)
              AppTapArea(
                minSize: const Size(0, AppSpacing.minTapTarget),
                child: Semantics(
                  link: true,
                  child: AppInkWell(
                    focusOutset: AppFocusEdge.aroundText,
                    onTap: link.onTap,
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                    child: Text(link.label, style: style),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
