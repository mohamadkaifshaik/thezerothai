import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/app_coming_soon_view.dart';

/// Calls launch preview, including the artboard's notification toggle.
class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  static const title = 'Calls';

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> {
  // The artboard models the toggle in memory.
  bool _notify = false;

  void _toggleNotification() => setState(() => _notify = !_notify);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final colors = theme.colorScheme;
    final ink = light ? AppPalette.navy : colors.onSurface;
    final fill = _notify
        ? (light ? AppPalette.white : colors.surface)
        : (light ? AppPalette.navy : colors.primary);
    final foreground = _notify
        ? ink
        : (light ? AppPalette.white : colors.onPrimary);
    final label = _notify ? 'You’ll be notified' : 'Notify me when it’s ready';

    return AppComingSoonView(
      title: CallsScreen.title,
      onBack: () =>
          context.canPop() ? context.pop() : context.go(AppRouter.homePath),
      icon: const CustomPaint(size: Size.square(32), painter: _Handset()),
      headline: 'Calls are on the way.',
      body: 'Voice and video with the people you make plans with, right inside Dzeroth.',
      features: const ['Voice', 'Video'],
      action: Semantics(
        button: true,
        toggled: _notify,
        label: label,
        onTap: _toggleNotification,
        excludeSemantics: true,
        child: TextButton(
          clipBehavior: Clip.antiAlias,
          onPressed: _toggleNotification,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 54),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(27),
            ),
            backgroundColor: fill,
            foregroundColor: foreground,
            side: BorderSide(
              color: _notify
                  ? (light ? AppPalette.uiBorderOnLight : colors.outline)
                  : fill,
            ),
            textStyle: const TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 20 / 16,
              letterSpacing: 0,
            ),
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
      note: _notify ? 'We’ll send one notification when Calls launch.' : 'The same layout works for Advertise and other features still in progress.',
    );
  }
}

/// The outlined handset from the Calls artboard, in its 24-unit viewport.
class _Handset extends CustomPainter {
  const _Handset();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(22, 16.9)
      ..lineTo(22, 19.9)
      ..arcToPoint(const Offset(19.8, 21.9), radius: const Radius.circular(2))
      ..arcToPoint(
        const Offset(11.2, 18.8),
        radius: const Radius.circular(19.8),
      )
      ..arcToPoint(const Offset(5.2, 12.8), radius: const Radius.circular(19.5))
      ..arcToPoint(const Offset(2.1, 4.2), radius: const Radius.circular(19.8))
      ..arcToPoint(const Offset(4.1, 2), radius: const Radius.circular(2))
      ..lineTo(7.1, 2)
      ..arcToPoint(const Offset(9.1, 3.7), radius: const Radius.circular(2))
      ..cubicTo(9.2, 4.6, 9.5, 5.5, 9.8, 6.4)
      ..arcToPoint(const Offset(9.3, 8.5), radius: const Radius.circular(2))
      ..lineTo(8, 9.8)
      ..arcToPoint(
        const Offset(14, 15.8),
        radius: const Radius.circular(16),
        clockwise: false,
      )
      ..lineTo(15.3, 14.5)
      ..arcToPoint(const Offset(17.4, 14.1), radius: const Radius.circular(2))
      ..cubicTo(18.3, 14.4, 19.2, 14.6, 20.1, 14.8)
      ..arcToPoint(const Offset(21.8, 16.8), radius: const Radius.circular(2))
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = AppPalette.navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Handset oldDelegate) => false;
}
