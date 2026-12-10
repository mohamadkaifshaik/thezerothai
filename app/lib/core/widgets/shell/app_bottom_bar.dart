import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../icons/dz_icon.dart';
import '../../theme/app_theme.dart';
import 'app_nav_destination.dart';

/// The floating bottom bar of the phone chrome (ADR-0034), drawn as the Dz artboards do: a navy pill, 64 tall (radius 32),
/// inset 16 from the sides and 14 above the bottom safe area, with
/// [AppShadows.navBar]. Navy in both themes.
///
/// Cells are equal width and five 50 dp round items sit in them. The selected
/// one has the teal glyph on a tinted pill ([activePill]); a destination's
/// `dzIcon` draws the design's stroke icon.
/// The bar is icon-only: each cell carries a tooltip and is announced with
/// the full label of its destination, as selected or not, and its badge
/// ("Messages, 3 unread conversations").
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

  /// The selected item's pill (artboards: #123B44; the drawer's dark teal
  /// tile is the nearest token).
  static const Color activePill = AppPalette.drawerTileTealDark;

  /// The pill's and the filled glyph's change of state (reduce-motion: none).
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

  /// The unread dot's offset from the item's top and end edges (DzHome).
  static const double _dotInset = 12;

  /// Where the 24 dp glyph sits inside the 50 dp item.
  static const double _glyphInset =
      (AppSize.floatingNavItem - AppIconSize.lg) / 2;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final color = selected ? colors.navBarSelected : colors.navBarUnselected;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final dz = destination.dzIcon;
    final Widget glyph = dz == null
        ? Icon(
            selected ? destination.selectedIcon : destination.icon,
            color: color,
            size: AppIconSize.lg,
          )
        : DzIcon(
            dz,
            color: color,
            fill: selected && destination.dzFilledWhenSelected ? 1 : 0,
            fillDuration: reduce
                ? Duration.zero
                : AppFloatingBottomBar.fadeTime,
            size: AppIconSize.lg,
          );
    final counted =
        destination.badgeCount != null && destination.badgeCount! > 0;
    final disc = AnimatedContainer(
      duration: reduce ? Duration.zero : AppFloatingBottomBar.fadeTime,
      width: AppSize.floatingNavItem,
      height: AppSize.floatingNavItem,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        shape: const CircleBorder(),
        // The active pill is #123B44 in the artboards; the drawer's dark
        // teal tile (#123A3C) is the nearest token.
        color: selected
            ? destination.floatingSelectedColor ??
                  AppFloatingBottomBar.activePill
            : null,
      ),
      child: destination.badgeLabel.isEmpty
          ? glyph
          : SizedBox.square(
              dimension: AppSize.floatingNavItem,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  glyph,
                  // The unread dot: `top: 12px; right: 12px` of the 50 dp
                  // item (DzHome). A count badge rides the glyph's corner,
                  // 4 dp outside it.
                  PositionedDirectional(
                    top: counted ? _glyphInset - AppSpacing.xs : _dotInset,
                    end: counted ? _glyphInset - AppSpacing.xs : _dotInset,
                    child: _FloatingBadge(destination: destination),
                  ),
                ],
              ),
            ),
    );
    // The 50 dp round item sits in a cell that is at least 48 dp wide.
    final Widget content = Center(child: disc);
    final overlay = colors.navBarSelected;
    final cell = InkResponse(
      onTap: onTap,
      containedInkWell: true,
      highlightShape: BoxShape.rectangle,
      customBorder: const CircleBorder(),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) => overlay.withValues(
          alpha: states.contains(WidgetState.focused) ? 0.24 : 0.12,
        ),
      ),
      child: content,
    );
    // The cell excludes its children from semantics, so the badge is spoken
    // here: "Messages, 3 unread conversations".
    final badge = destination.badgeLabel.isEmpty
        ? null
        : (destination.badgeSemanticLabel ?? destination.badgeLabel);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: badge == null ? destination.label : '${destination.label}, $badge',
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: destination.tooltipText,
        excludeFromSemantics: true,
        child: cell,
      ),
    );
  }
}

/// The badge of a floating-bar cell: the count when the destination carries
/// one (messages), the unread dot otherwise (activity). The bar is navy in
/// both themes, so the badge reads the dark colour set.
class _FloatingBadge extends StatelessWidget {
  const _FloatingBadge({required this.destination});

  final AppNavDestination destination;

  @override
  Widget build(BuildContext context) {
    final spoken = destination.badgeSemanticLabel ?? destination.badgeLabel;
    final count = destination.badgeCount;
    return Theme(
      data: Theme.of(context).copyWith(extensions: const [AppColors.dark]),
      child: count != null && count > 0
          ? AppCountBadge(count: count, semanticsLabel: spoken, onNavy: true)
          : AppUnreadDot(semanticsLabel: spoken, showRing: false),
    );
  }
}
