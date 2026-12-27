import 'package:material_ui/material_ui.dart';

import '../buttons/app_ink_well.dart';
import '../layout/settings_group.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../overlays/app_sheet.dart';
import '../overlays/sheet_option_row.dart';

/// One of a few answers on a form (who can see a plan, the rule a decision
/// cites): the answer in a field under its label, or on a row of a group on a
/// phone ([row]). A tap opens the answers; with a single one
/// there is nothing to open and no chevron.
class AppChoiceField<T extends Object> extends StatelessWidget {
  const AppChoiceField({
    super.key,
    required this.label,
    this.icon,
    required this.values,
    required this.selected,
    required this.text,
    required this.enabled,
    required this.onSelected,
    this.row = false,
    this.note,
  });

  final String label;

  /// Leads the [row].
  final DzIconData? icon;
  final List<T> values;
  final T selected;
  final String Function(T) text;
  final bool enabled;
  final ValueChanged<T> onSelected;
  final bool row;

  /// What limits the answers, over them in the sheet.
  final String? note;

  Future<void> _choose(BuildContext context) async {
    final picked = await chooseAnswer(
      context,
      label: label,
      values: values,
      selected: selected,
      text: text,
      note: note,
    );
    if (picked != null && picked != selected) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final onTap = enabled && values.length > 1 ? () => _choose(context) : null;
    final chevron = values.length > 1
        ? DzIcon(
            row ? DzIcons.chevronRight : DzIcons.chevronDown,
            size: AppIconSize.md,
            color: muted,
          )
        : null;
    return Semantics(
      button: values.length > 1,
      enabled: values.length > 1 ? enabled : null,
      label: '$label, ${text(selected)}',
      onTap: onTap,
      excludeSemantics: true,
      child: row
          ? AppInkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      if (icon case final icon?) ...[
                        DzIcon(icon, size: AppIconSize.md, color: muted),
                        const SizedBox(width: AppSpacing.smd),
                      ],
                      Expanded(
                        // At large text the answer goes under the label.
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          children: [
                            Text(
                              label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: AppTypeTokens.weightLabel,
                              ),
                            ),
                            Text(
                              text(selected),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (chevron != null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        chevron,
                      ],
                    ],
                  ),
                ),
              ),
            )
          : AppFieldButton(
              label: label,
              value: text(selected),
              onTap: onTap,
              trailing: chevron,
            ),
    );
  }
}

/// One of [values], picked in a sheet (a menu at [context] on a wide screen);
/// null when it was closed.
Future<T?> chooseAnswer<T extends Object>(
  BuildContext context, {
  required String label,
  required List<T> values,
  required T selected,
  required String Function(T) text,
  String? note,
}) => showAppSheet<T>(
  context: context,
  material: const MaterialSheetOptions(
    showDragHandle: true,
    isScrollControlled: true,
  ),
  onTablet: AppSheetOnTablet.menu,
  anchor: context,
  builder: (context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .75,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Semantics(
              header: true,
              child: Text(label, style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(note, style: AppTextStyles.dzMeta(Theme.of(context))),
            ),
          for (final value in values)
            SheetOptionRow(
              leading: SettingsRing(chosen: value == selected),
              label: text(value),
              selected: value == selected,
              onTap: () => Navigator.of(context).pop(value),
            ),
        ],
      ),
    ),
  ),
);

/// A field that is a button: [label] over an outlined box with its [value].
/// Its semantics are the caller's.
class AppFieldButton extends StatelessWidget {
  const AppFieldButton({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon,
    this.trailing,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final DzIconData? icon;
  final Widget? trailing;

  static const double _height = 52;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: appFieldLabelStyle(theme)),
        const SizedBox(height: 7),
        Material(
          color: theme.brightness == Brightness.light
              ? AppPalette.white
              : theme.colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.field),
            side: BorderSide(color: context.appColors.uiBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: AppInkWell(
            borderRadius: BorderRadius.circular(AppRadius.field),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _height),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    if (icon case final icon?) ...[
                      DzIcon(icon, size: AppIconSize.md, color: muted),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(value, style: appFieldTextStyle(theme)),
                    ),
                    if (trailing case final trailing?) ...[
                      const SizedBox(width: AppSpacing.xs),
                      trailing,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The label over a field of a form.
TextStyle? appFieldLabelStyle(ThemeData theme) =>
    theme.textTheme.labelLarge?.copyWith(height: 18 / 14);

/// What a field holds, and its placeholder.
TextStyle? appFieldTextStyle(ThemeData theme) => theme.textTheme.bodyLarge
    ?.copyWith(fontSize: AppFontSize.row, height: 23 / 16);
