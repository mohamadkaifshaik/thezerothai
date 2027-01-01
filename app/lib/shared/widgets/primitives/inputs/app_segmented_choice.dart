import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// Two to four mutually exclusive choices side by side on a track: a setting
/// ("Off / Daily / Weekly") or the halves of one list ("Drafts, 2 /
/// Published, 3"). For the sections of a page, see `AppTabBar`.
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
    this.large = false,
    this.onBand = false,
  });

  /// The spoken name of the group.
  final String label;
  final List<(T value, String label)> choices;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool Function(T value)? isEnabled;

  /// The switch between two forms: taller, with larger words.
  final bool large;

  /// On the teal band: the choice is navy.
  final bool onBand;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Row(
          children: [
            for (final (value, text) in choices)
              Expanded(child: _segment(context, value, text)),
          ],
        ),
      ),
    ),
  );

  Widget _segment(BuildContext context, T value, String text) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSelected = value == selected;
    final onChanged = this.onChanged;
    final enabled = onChanged != null && (isEnabled?.call(value) ?? true);
    final radius = BorderRadius.circular(AppRadius.card - 4);
    final ink = !isSelected
        ? colors.onSurfaceVariant
        : onBand
        ? AppPalette.white
        : colors.onSurface;
    final fill = !isSelected
        ? Colors.transparent
        : onBand
        ? AppPalette.navy
        : colors.surfaceContainer;
    return Semantics(
      checked: isSelected,
      inMutuallyExclusiveGroup: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            if (isSelected)
              const BoxShadow(
                color: AppShadows.navy12,
                offset: Offset(0, 1),
                blurRadius: 3,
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
              disabledForegroundColor: isSelected
                  ? ink
                  : ink.withValues(alpha: .6),
              minimumSize: Size(0, large ? 40 : 36),
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: AppSpacing.xs,
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: radius),
              textStyle: theme.textTheme.labelMedium?.copyWith(
                fontSize: large ? 15 : null,
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
            child: Text(text, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
