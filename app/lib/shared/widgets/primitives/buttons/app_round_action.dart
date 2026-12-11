import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// The one header action of every primary screen: a 44 dp white disc with
/// the soft shadow ([AppShadows.softRaised]) and a 20 dp icon in navy
/// ([AppHeaderTokens]). Used at the end of a screen header (My plans,
/// Notification settings, the Home bell...). [AppRoundAction.material] takes a
/// Material [IconData] instead of a Dz glyph; [badgeCount] draws the unread
/// badge on its top end corner.
///
/// A [tooltip] is required: it is the semantics label and the long-press hint.
/// In dark mode the disc is the raised surface and carries no shadow (a white
/// disc glares). Pressing shrinks it a little (not under reduce-motion). A
/// null [onPressed] dims it.
class AppRoundAction extends StatefulWidget {
  const AppRoundAction({
    super.key,
    required DzIconData this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = AppHeaderTokens.action,
    this.iconSize = AppHeaderTokens.actionIcon,
    this.badgeCount = 0,
  }) : materialIcon = null;

  /// The same disc with a Material icon.
  const AppRoundAction.material({
    super.key,
    required IconData icon,
    required this.tooltip,
    required this.onPressed,
    this.size = AppHeaderTokens.action,
    this.iconSize = AppHeaderTokens.actionIcon,
    this.badgeCount = 0,
  }) : icon = null,
       materialIcon = icon;

  final DzIconData? icon;
  final IconData? materialIcon;

  /// Unread count drawn as a badge (none when 0; "99+" past 99).
  final int badgeCount;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Disc diameter (the artboards use 44).
  final double size;
  final double iconSize;

  @override
  State<AppRoundAction> createState() => _AppRoundActionState();
}

class _AppRoundActionState extends State<AppRoundAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null;
    final fill = light
        ? AppPalette.white
        : theme.colorScheme.surfaceContainerHigh;
    final ink = light ? AppPalette.navy : theme.colorScheme.onSurface;
    // The disc stays at the drawn 44 dp; its tap area (and accessibility
    // node) is 48 dp around it.
    return AppTapArea(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        onTap: widget.onPressed,
        excludeSemantics: true,
        child: Tooltip(
          message: widget.tooltip,
          excludeFromSemantics: true,
          child: _withBadge(
            context,
            AnimatedScale(
              scale: _pressed && enabled ? 0.92 : 1,
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 80),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const CircleBorder(),
                  shadows: light && enabled ? AppShadows.softRaised : null,
                ),
                child: Material(
                  color: fill,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkResponse(
                    onTap: widget.onPressed,
                    onHighlightChanged: (down) {
                      if (down != _pressed) setState(() => _pressed = down);
                    },
                    containedInkWell: true,
                    highlightShape: BoxShape.circle,
                    child: SizedBox.square(
                      dimension: widget.size,
                      child: Center(
                        child: widget.icon != null
                            ? DzIcon(
                                widget.icon!,
                                size: widget.iconSize,
                                color: enabled
                                    ? ink
                                    : ink.withValues(alpha: 0.4),
                              )
                            : Icon(
                                widget.materialIcon,
                                size: widget.iconSize,
                                color: enabled
                                    ? ink
                                    : ink.withValues(alpha: 0.4),
                              ),
                      ),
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

  Widget _withBadge(BuildContext context, Widget disc) {
    final count = widget.badgeCount;
    if (count <= 0) return disc;
    final theme = Theme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        disc,
        PositionedDirectional(
          top: 2,
          end: 2,
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.error,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: Text(
                count > 99 ? '99+' : '$count',
                style: AppTextStyles.dzBadge(theme).copyWith(
                  color: theme.colorScheme.onError,
                  fontSize: 10,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
