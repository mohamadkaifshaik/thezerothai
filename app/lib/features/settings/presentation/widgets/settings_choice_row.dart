import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/display/app_tile_icon.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';

/// One option of a [SettingsChoiceRow].
class SettingsChoice<T> {
  const SettingsChoice(this.value, this.label);

  final T value;
  final String label;
}

/// A Settings row with its choices inline (the design's Appearance row): the
/// tile icon, the [title] and the current choice's label, then one pill per
/// choice. The pills wrap onto more lines when they do not fit (narrow
/// widths, large text), and a label wraps rather than ellipsizing.
///
/// The pills are a group named [title]; each is a selected / not selected
/// button with a 48 dp hit area ([AppFilterPill]). [onSelected] null (a save
/// running) disables them. [selected] is what the pills show as chosen: for a
/// server setting, the server's value, never the one being saved. A
/// [selected] value that is not among [choices] (null, or a value this app
/// does not know) selects no pill and draws no second line. [busy] shows a
/// small progress indicator, announced as "Saving".
class SettingsChoiceRow<T> extends StatelessWidget {
  const SettingsChoiceRow({
    super.key,
    required this.icon,
    required this.title,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.note,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final List<SettingsChoice<T>> choices;
  final T? selected;
  final ValueChanged<T>? onSelected;

  /// A line under the pills; null draws nothing.
  final String? note;

  /// A save is running.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    String? current;
    for (final choice in choices) {
      if (selected != null && choice.value == selected) current = choice.label;
    }
    final onSelected = this.onSelected;
    // The pills stand at the end of the row when they fit, else below.
    final heading = ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTileIcon(icon: icon, size: SettingsRow.tile),
          const SizedBox(width: SettingsRow.gap),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (current != null)
                  Text(
                    current,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final pills = Semantics(
      container: true,
      label: title,
      explicitChildNodes: true,
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final choice in choices)
            AppFilterPill(
              label: choice.label,
              selected: selected != null && choice.value == selected,
              // A choice is never cut: at large text it wraps.
              maxLines: null,
              onPressed: onSelected == null
                  ? null
                  : () => onSelected(choice.value),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SettingsRow.inset,
        vertical: 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) => Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: AppSpacing.xs,
              spacing: AppSpacing.sm,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth),
                  child: heading,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: pills),
                    if (busy) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Semantics(
                        label: title,
                        value: 'Saving',
                        child: const AppSpinner(),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
