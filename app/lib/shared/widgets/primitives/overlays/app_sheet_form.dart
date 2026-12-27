import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/layout/dialog_layout.dart';
import '../buttons/app_pill_button.dart';

/// The content of a `showAppSheet` that asks for something: a [title] over a
/// muted [note], the [children] scrolling under them, and the actions always in
/// view above the keyboard.
///
/// In a sheet the [action] has the whole width, and there is a [secondary] only
/// when the caller gives one (a sheet is swiped away). In the dialog of the
/// wider layouts the two stand side by side, with Cancel for a missing
/// [secondary] unless [cancel] is false.
class AppSheetForm extends StatelessWidget {
  const AppSheetForm({
    super.key,
    required this.title,
    this.note,
    this.children = const [],
    required this.action,
    this.secondary,
    this.cancel = true,
    this.large = false,
  });

  final String title;
  final String? note;
  final List<Widget> children;
  final AppPillButton action;
  final AppPillButton? secondary;
  final bool cancel;

  /// Before sign-in: a larger title over a larger note.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dialog = opensAsDialog(context);
    final side = dialog ? 28.0 : 20.0;
    final beside =
        secondary ??
        (dialog && cancel
            ? AppPillButton(
                label: 'Cancel',
                variant: AppButtonVariant.outline,
                size: AppButtonSize.large,
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null);
    // Side by side the labels need room: at large text they stack.
    final row =
        dialog &&
        beside != null &&
        MediaQuery.textScalerOf(context).scale(1) < 1.3;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        dialog ? AppSpacing.sm : 0,
        side,
        (dialog ? AppSpacing.lg : 20) + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: large
                          ? theme.textTheme.headlineLarge
                          : theme.textTheme.headlineSmall?.copyWith(
                              fontSize: AppFontSize.pageTitle,
                            ),
                    ),
                  ),
                  if (note case final note?) ...[
                    SizedBox(height: large ? AppSpacing.sm : AppSpacing.xs),
                    Text(
                      note,
                      style:
                          (large
                                  ? AppTextStyles.dzBody(theme)
                                  : theme.textTheme.bodySmall)
                              ?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                    ),
                  ],
                  ...children,
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (row)
            Row(
              spacing: 10,
              children: [
                Expanded(child: beside),
                Expanded(child: action),
              ],
            )
          else ...[
            action,
            if (beside != null) ...[
              const SizedBox(height: AppSpacing.sm),
              beside,
            ],
          ],
        ],
      ),
    );
  }
}
