import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../theme/app_theme.dart';

/// One titled card of the desktop side column (and the pages' inline
/// sections): an outlined `AppSurface` with a
/// bold [title] (a heading) over [child], as the "Talked about today" card.
/// The card owns its bottom gap ([margin]).
class ContextPaneCard extends StatelessWidget {
  const ContextPaneCard({
    super.key,
    required this.title,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: AppSpacing.md),
    this.titleTrailing,
    this.titleSemanticsLabel,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final String title;
  final Widget child;
  final EdgeInsetsGeometry margin;

  /// Drawn after the title on its line (a count badge); nothing when null.
  final Widget? titleTrailing;

  /// What the heading says instead of [title] (the title with its count).
  final String? titleSemanticsLabel;

  /// The way to all of it, at the end of the title's line ("See all").
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Semantics(
      header: true,
      label: titleSemanticsLabel,
      excludeSemantics: titleSemanticsLabel != null,
      child: _titleRow(theme),
    );
    return AppSurface(
      margin: margin,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onAction case final onAction?)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpacing.md,
                end: AppSpacing.xs,
                top: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(flex: 2, child: heading),
                  // Wraps inside its button instead of overflowing.
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: AppPillButton(
                        label: actionLabel!,
                        variant: AppButtonVariant.text,
                        onPressed: onAction,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: heading,
            ),
          child,
        ],
      ),
    );
  }

  Widget _titleRow(ThemeData theme) {
    final text = Text(title, style: AppTextStyles.cardTitle(theme));
    final trailing = titleTrailing;
    if (trailing == null) return text;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [text, trailing],
    );
  }
}
