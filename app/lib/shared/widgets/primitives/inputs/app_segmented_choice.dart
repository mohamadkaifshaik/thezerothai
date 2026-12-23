import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// Two or three mutually exclusive choices side by side on a track, for a
/// setting or a form ("Off / Daily / Weekly"). To switch what a page shows,
/// use `AppTabBar` with `segmented: true`, which draws the same look.
///
/// Labels wrap instead of clipping, so it holds at large text. Each choice is
/// announced as checked or not in one group named [label]. Null [onChanged]
/// (or a choice [isEnabled] turns off) cannot be picked now.
class AppSegmentedChoice<T> extends StatelessWidget {
  const AppSegmentedChoice({
    super.key,
    required this.label,
    required this.choices,
    required this.selected,
    required this.onChanged,
    this.isEnabled,
  });

  /// The spoken name of the group.
  final String label;
  final List<(T value, String label)> choices;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool Function(T value)? isEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          color: dark
              ? colors.surfaceContainerHighest
              : AppPalette.segmentedTrackLight,
        ),
        child: Row(
          children: [
            for (final (i, (value, text)) in choices.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: _segment(context, value, text, dark: dark)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    T value,
    String text, {
    required bool dark,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isSelected = value == selected;
    final onChanged = this.onChanged;
    final enabled = onChanged != null && (isEnabled?.call(value) ?? true);
    final radius = BorderRadius.circular(AppRadius.field);
    final ink = isSelected ? colors.onSurface : colors.onSurfaceVariant;
    final fill = !isSelected
        ? Colors.transparent
        : dark
        ? colors.surfaceContainerHigh
        : AppPalette.white;
    return Semantics(
      checked: isSelected,
      inMutuallyExclusiveGroup: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            if (isSelected && !dark)
              const BoxShadow(
                color: AppShadows.navy12,
                offset: Offset(0, 1),
                blurRadius: 4,
              ),
          ],
        ),
        child: AppTapArea(
          child: TextButton(
            onPressed: enabled ? () => onChanged(value) : null,
            style: TextButton.styleFrom(
              backgroundColor: fill,
              disabledBackgroundColor: fill,
              foregroundColor: ink,
              disabledForegroundColor: isSelected || dark
                  ? ink
                  : AppPalette.mutedOnDark,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.all(4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: radius),
              textStyle: const TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppFontSize.small,
                height: 16 / 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(text, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
