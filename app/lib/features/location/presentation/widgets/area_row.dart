import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// An area to pick: its name and about how many plans it has, ticked when it
/// is the [chosen] one.
class AreaRow extends StatelessWidget {
  const AreaRow({
    super.key,
    required this.label,
    required this.plans,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final String? plans;
  final bool chosen;

  /// Null while the choice is being saved.
  final VoidCallback? onTap;

  /// Two lines, also before the second is known: a number that arrives late
  /// moves nothing.
  static const double _height = 58;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: chosen,
      label: plans == null ? label : '$label, $plans',
      excludeSemantics: true,
      onTap: onTap,
      child: Ink(
        color: chosen ? colors.tealTint : null,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _height),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                spacing: AppSpacing.smd,
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: AppIconSize.md,
                    color: chosen ? colors.accentText : muted,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (plans case final plans?)
                          Text(
                            plans,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (chosen)
                    Icon(
                      Icons.check,
                      size: AppIconSize.md,
                      color: colors.accentText,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
