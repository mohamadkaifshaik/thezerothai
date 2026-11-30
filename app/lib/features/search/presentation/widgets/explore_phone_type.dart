import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

TextStyle explorePhoneText(
  double size,
  double lineHeight, {
  FontWeight weight = FontWeight.w400,
  Color? color,
}) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  letterSpacing: 0,
  color: color,
);

class ExplorePhoneHeading extends StatelessWidget {
  const ExplorePhoneHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: explorePhoneText(
            18,
            22,
            weight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
