import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../theme/app_theme.dart';
import '../states/app_tap_area.dart';

/// One box of the side column (and of the pages' own sections): a bold
/// [title] (a heading) with what stands at its end, over [child]. The box
/// owns the gap under it ([margin]).
class ContextPaneCard extends StatelessWidget {
  const ContextPaneCard({
    super.key,
    required this.title,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: AppSize.sideGap),
    this.rows,
    this.actionLabel,
    this.actionSemanticsLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final String title;
  final Widget child;
  final EdgeInsetsGeometry margin;

  /// The [child] is rows that reach the box's sides, each with this much room
  /// of its own above and below; null for anything else, which the box insets.
  final double? rows;

  /// The way to all of it, at the end of the title's line ("See all").
  final String? actionLabel;
  final String? actionSemanticsLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = this.rows;
    return AppSurface(
      margin: margin,
      radius: AppRadius.box,
      padding: EdgeInsets.only(
        top: AppSpacing.md,
        bottom: math.max(0, AppSpacing.md - (rows ?? 0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _headerHeight),
              child: Row(
                spacing: AppSpacing.smd,
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: AppTextStyles.dzHeadingS(theme),
                      ),
                    ),
                  ),
                  if (onAction case final onAction?) _action(context, onAction),
                ],
              ),
            ),
          ),
          SizedBox(height: math.max(0, AppSpacing.sm - (rows ?? 0))),
          if (rows == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: child,
            )
          else
            // The rows' ink, over the box's fill.
            Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }

  static const double _headerHeight = 32;

  Widget _action(BuildContext context, VoidCallback onAction) => AppTapArea(
    child: Semantics(
      button: true,
      label: actionSemanticsLabel,
      excludeSemantics: actionSemanticsLabel != null,
      onTap: actionSemanticsLabel == null ? null : onAction,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onAction,
          borderRadius: BorderRadius.circular(AppRadius.tag),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              actionLabel!,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: AppFontSize.label,
                fontWeight: FontWeight.w700,
                color: context.appColors.accentText,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
