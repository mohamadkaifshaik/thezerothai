import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import 'app_focus_ring.dart';

/// The way on at the end of a heading's line ("See all"): accent words with
/// nothing around them, their end on the text's edge, in a 48 dp tap area.
class AppTextAction extends StatelessWidget {
  const AppTextAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
    this.muted = false,
    this.tall = false,
  });

  final String label;

  /// Null dims it.
  final VoidCallback? onPressed;
  final String? semanticsLabel;

  /// A way out that is not the way on (Sign out of the first step).
  final bool muted;

  /// Takes its whole tap area up in the layout: a line of its own, with
  /// nothing around it that would hold the rest of the area.
  final bool tall;

  @override
  Widget build(BuildContext context) => tall
      ? ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: _action(context),
          ),
        )
      : _action(context);

  Widget _action(BuildContext context) => AppTapArea(
    child: Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      onTap: onPressed,
      child: AppFocusRing(
        radius: AppRadius.tag,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(AppRadius.tag),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: AppFontSize.label,
                  fontWeight: muted
                      ? AppTypeTokens.weightLabel
                      : AppTypeTokens.weightUi,
                  color: onPressed == null
                      ? context.appColors.disabledPillLabel
                      : muted
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : context.appColors.accentText,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
