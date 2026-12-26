import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The column of a Settings page or a form: centred, at most [maxWidth] wide,
/// its cards 24 from the edge where the window has room (they bring 16).
class AppFormColumn extends StatelessWidget {
  const AppFormColumn({super.key, required this.child});

  static const double maxWidth = 640;

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
          ? child
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.sm,
                0,
              ),
              child: child,
            ),
    ),
  );
}
