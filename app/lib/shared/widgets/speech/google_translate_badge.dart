import 'package:material_ui/material_ui.dart';

/// "translated by Google", beside every translation. Google's own picture, as
/// its rules ask (https://docs.cloud.google.com/translate/attribution): never
/// another text, colour or shape.
class GoogleTranslateBadge extends StatelessWidget {
  const GoogleTranslateBadge({super.key, required this.textColor});

  /// The colour of the text it stands beside: on a dark ground that is light,
  /// and so is the badge.
  final Color textColor;

  static const _height = 16.0;
  static const _width = 122.0;

  @override
  Widget build(BuildContext context) {
    final dark = textColor.computeLuminance() > 0.5;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return Image.asset(
      'assets/google_translate/${dark ? 'white' : 'color'}.png',
      height: _height * scale,
      width: _width * scale,
      semanticLabel: 'Translated by Google',
    );
  }
}
