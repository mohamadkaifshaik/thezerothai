import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// "translated by Google", beside every translation. Google's own picture, as
/// its rules ask (https://docs.cloud.google.com/translate/attribution): never
/// another text, colour or shape.
class GoogleTranslateBadge extends StatelessWidget {
  const GoogleTranslateBadge({super.key, required this.textColor});

  /// The colour of the text it stands beside: on a dark ground that is light,
  /// and so is the badge.
  final Color textColor;

  static const patchKey = ValueKey('google-translate-patch');
  static const _height = 16.0;
  static const _width = 122.0;

  @override
  Widget build(BuildContext context) {
    final onDark = textColor.computeLuminance() > 0.5;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    final badge = Image.asset(
      'assets/google_translate/${onDark ? 'white' : 'color'}.png',
      height: _height * scale,
      width: _width * scale,
      fit: BoxFit.contain,
      semanticLabel: 'Translated by Google',
    );
    // Dark text in the dark theme stands on a bright colour, on which the
    // colours of the badge cannot be read.
    if (onDark || Theme.of(context).brightness == Brightness.light) {
      return badge;
    }
    return DecoratedBox(
      key: patchKey,
      decoration: BoxDecoration(
        color: AppPalette.white,
        borderRadius: BorderRadius.circular(AppRadius.tag),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: badge,
      ),
    );
  }
}
