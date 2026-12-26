import 'package:material_ui/material_ui.dart';

import 'app_focus_ring.dart';

/// A picture that does something when it is pressed (opens, plays): by a tap
/// anywhere on it, and by Enter or Space while it has the keyboard focus,
/// which draws an [AppFocusRing] on it. No ink: it would dim the picture.
///
/// It does not announce itself: wrap it in the caller's own [Semantics]. With
/// a null [onPressed] it is only the picture.
class AppPictureButton extends StatelessWidget {
  const AppPictureButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.radius = 0,
  });

  final VoidCallback? onPressed;
  final Widget child;

  /// The picture's corners, which the ring follows.
  final double radius;

  @override
  Widget build(BuildContext context) {
    void press(Intent _) => onPressed?.call();
    return AppFocusRing(
      onPicture: true,
      radius: radius,
      child: FocusableActionDetector(
        enabled: onPressed != null,
        mouseCursor: onPressed == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: press),
          // Enter in a browser.
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: press,
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: child,
        ),
      ),
    );
  }
}
