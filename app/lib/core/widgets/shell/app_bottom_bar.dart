import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../icons/dz_icon.dart';
import '../../theme/app_theme.dart';
import 'app_nav_destination.dart';

/// The floating bottom bar of the phone chrome (ADR-0034), drawn as the Dz artboards do: a navy pill, 64 tall (radius 32),
/// inset 16 from the sides and 14 above the bottom safe area, with
/// [AppShadows.navBar]. Navy in both themes.
///
/// Cells are equal width, each a 23 dp icon over its name; the selected one is
/// teal, and [AppNavDestination.dzFilledWhenSelected] icons turn solid. A
/// destination's `dzIcon` draws the design's stroke icon. News shows as a red
/// dot on the icon and is spoken with the name ("Messages, 3 unread
/// conversations").
///
/// Only the pill takes pointer events: the transparent area around it lets
/// taps through to the page below.
class AppFloatingBottomBar extends StatelessWidget {
  const AppFloatingBottomBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;

  /// The filled glyph's change of state (reduce-motion: none).
  static const Duration fadeTime = Duration(milliseconds: 160);

  /// Horizontal padding inside the pill, on each side of the cells.
  static const double pillPadding = AppSpacing.sm;

  /// The space the bar takes at the bottom of the screen, above the safe
  /// area: the pill and its bottom margin.
  static const double reservedHeight =
      AppSize.floatingNavHeight + AppSize.floatingNavBottom;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.symmetric(horizontal: AppSize.floatingNavInset),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSize.floatingNavBottom),
        child: DecoratedBox(
          decoration: const ShapeDecoration(
            shape: StadiumBorder(),
            shadows: AppShadows.navBar,
          ),
          child: Material(
            color: colors.navBarSurface,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: AppSize.floatingNavHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: pillPadding),
                child: Row(
                  children: [
                    for (var i = 0; i < destinations.length; i++)
                      Expanded(
                        child: _FloatingCell(
                          destination: destinations[i],
                          selected: i == selectedIndex,
                          onTap: () => onSelected(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingCell extends StatelessWidget {
  const _FloatingCell({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final color = selected ? colors.navBarSelected : colors.navBarUnselected;
    final name = destination.barLabel ?? destination.label;
    final news = destination.badgeLabel.isNotEmpty;
    final dz = destination.dzIcon;
    final Widget glyph = dz == null
        ? Icon(
            selected ? destination.selectedIcon : destination.icon,
            color: color,
            size: AppSize.floatingNavIcon,
          )
        : DzIcon(
            dz,
            color: color,
            fill: selected && destination.dzFilledWhenSelected ? 1 : 0,
            fillDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppFloatingBottomBar.fadeTime,
            size: AppSize.floatingNavIcon,
          );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: news
          ? '$name, ${destination.badgeSemanticLabel ?? destination.badgeLabel}'
          : name,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: destination.tooltipText,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: onTap,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          customBorder: const StadiumBorder(),
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => colors.navBarSelected.withValues(
              alpha: states.contains(WidgetState.focused) ? 0.24 : 0.12,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  glyph,
                  if (news)
                    const Positioned(
                      top: -AppSpacing.xs,
                      right: -AppSpacing.xs,
                      child: _NewsDot(),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              // The bar keeps its height: a larger text size gets the tooltip
              // and the spoken name instead.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  name,
                  maxLines: 1,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.2),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontSize: 11,
                    height: 13 / 11,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The unread dot of a cell; the cell speaks it.
class _NewsDot extends StatelessWidget {
  const _NewsDot();

  @override
  Widget build(BuildContext context) => AppUnreadDot(
    semanticsLabel: 'New',
    color: AppPalette.phoneNavDot,
    ringColor: context.appColors.navBarSurface,
  );
}
