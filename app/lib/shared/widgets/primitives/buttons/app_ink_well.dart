import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'app_focus_edge.dart';

export 'app_focus_edge.dart';

/// An [InkWell] whose keyboard focus can be seen ([AppFocusEdge]). Material's
/// own sign is a tint of 12 %, which is lost on a page and on a fill.
class AppInkWell extends StatelessWidget {
  const AppInkWell({
    super.key,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.customBorder,
    this.focusOutset = EdgeInsets.zero,
    this.hoverColor,
    this.mouseCursor,
    this.enableFeedback = true,
    this.excludeFromSemantics = false,
    this.child,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;

  /// How far the focus ring stands outside the child:
  /// [AppFocusEdge.aroundText] where that is only a text.
  final EdgeInsets focusOutset;
  final Color? hoverColor;
  final MouseCursor? mouseCursor;
  final bool enableFeedback;
  final bool excludeFromSemantics;
  final Widget? child;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    onLongPress: onLongPress,
    borderRadius: borderRadius,
    customBorder: customBorder,
    hoverColor: hoverColor,
    mouseCursor: mouseCursor,
    enableFeedback: enableFeedback,
    excludeFromSemantics: excludeFromSemantics,
    child: AppFocusEdge(
      shape:
          customBorder ??
          RoundedRectangleBorder(
            borderRadius:
                borderRadius ??
                (focusOutset == EdgeInsets.zero
                    ? BorderRadius.zero
                    : const BorderRadius.all(Radius.circular(AppRadius.tag))),
          ),
      outset: focusOutset,
      // An empty one fills what it lies over (a photo).
      child: child ?? const SizedBox.expand(),
    ),
  );
}

/// An [InkResponse] whose keyboard focus can be seen, as [AppInkWell].
class AppInkResponse extends StatelessWidget {
  const AppInkResponse({
    super.key,
    this.onTap,
    this.onHighlightChanged,
    this.radius,
    this.customBorder,
    this.focusOutset = EdgeInsets.zero,
    this.containedInkWell = false,
    this.highlightShape = BoxShape.circle,
    this.overlayColor,
    this.splashColor,
    this.highlightColor,
    this.canRequestFocus = true,
    this.child,
  });

  final VoidCallback? onTap;
  final ValueChanged<bool>? onHighlightChanged;
  final double? radius;
  final ShapeBorder? customBorder;

  /// See [AppInkWell.focusOutset].
  final EdgeInsets focusOutset;
  final bool containedInkWell;
  final BoxShape highlightShape;
  final WidgetStateProperty<Color?>? overlayColor;
  final Color? splashColor;
  final Color? highlightColor;
  final bool canRequestFocus;
  final Widget? child;

  @override
  Widget build(BuildContext context) => InkResponse(
    onTap: onTap,
    onHighlightChanged: onHighlightChanged,
    radius: radius,
    customBorder: customBorder,
    containedInkWell: containedInkWell,
    highlightShape: highlightShape,
    overlayColor: overlayColor,
    splashColor: splashColor,
    highlightColor: highlightColor,
    canRequestFocus: canRequestFocus,
    child: AppFocusEdge(
      shape: customBorder ?? const StadiumBorder(),
      outset: focusOutset,
      child: child ?? const SizedBox.expand(),
    ),
  );
}
