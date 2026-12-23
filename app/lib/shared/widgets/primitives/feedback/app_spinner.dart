import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The app's spinner: something small is under way (a save, the next page, a
/// file). A page that is loading shows an [AppLoadingView] instead.
///
/// [value] draws the ring filled that far (an upload). Without one it turns,
/// or, under reduced motion, stays a still arc.
class AppSpinner extends StatelessWidget {
  const AppSpinner({
    super.key,
    this.size = AppIconSize.md,
    this.color,
    this.value,
    this.semanticsLabel,
  });

  /// The ring's diameter. [AppIconSize.md] sits in a button or a row; a video
  /// that is starting uses [AppIconSize.xl].
  final double size;
  final Color? color;
  final double? value;

  /// Spoken; leave it out where the text beside the ring already says it.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        // The ring keeps its weight as it grows: 2 up to 24 dp, then 3.
        strokeWidth: size > AppIconSize.lg ? 3 : 2,
        color: color,
        value: value ?? (still ? 0.75 : null),
        semanticsLabel: semanticsLabel,
      ),
    );
  }
}
