import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';

/// The day a plan starts, on every plan card: the month over the day ("JUN",
/// "5") on a tint. [past] greys it. Decorative: the card speaks the date.
class PlanDateTile extends StatelessWidget {
  const PlanDateTile({super.key, required this.start, this.past = false});

  /// Local time.
  final DateTime start;
  final bool past;

  static const Size size = Size(52, 56);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final ink = past
        ? theme.colorScheme.onSurfaceVariant
        : context.appColors.accentText;
    final fill = past
        ? theme.colorScheme.surfaceContainerHighest
        : theme.brightness == Brightness.dark
        ? AppPalette.drawerTileTealDark
        : AppPalette.drawerTileTeal;
    TextStyle line(double size, FontWeight weight) => TextStyle(
      fontFamily: AppFonts.body,
      color: ink,
      fontSize: size,
      fontWeight: weight,
      height: 1,
    );
    return ExcludeSemantics(
      child: Container(
        key: const ValueKey('plans-date-tile'),
        constraints: BoxConstraints(
          minWidth: size.width,
          minHeight: size.height,
        ),
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.thumb),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 2,
          children: [
            Text(
              DateFormat.MMM(locale).format(start).toUpperCase(),
              style: line(AppFontSize.badge, FontWeight.w700),
            ),
            Text(
              DateFormat.d(locale).format(start),
              style: line(AppFontSize.heading, FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}
