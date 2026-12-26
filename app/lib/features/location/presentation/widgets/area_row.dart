import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';

/// An area to pick: its name and about how many plans it has, ticked when it
/// is the [chosen] one.
class AreaRow extends StatelessWidget {
  const AreaRow({
    super.key,
    required this.label,
    required this.plans,
    required this.chosen,
    required this.onTap,
    this.card = false,
  });

  final String label;
  final String? plans;
  final bool chosen;

  /// A card of its own, in place of a row of a list.
  final bool card;

  /// Null while the choice is being saved.
  final VoidCallback? onTap;

  /// Two lines, also before the second is known: a number that arrives late
  /// moves nothing.
  static const double _height = 60;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = theme.colorScheme.onSurfaceVariant;
    final radius = card ? BorderRadius.circular(AppRadius.field) : null;
    return Semantics(
      button: true,
      selected: chosen,
      label: plans == null ? label : '$label, $plans',
      excludeSemantics: true,
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          color: chosen
              ? colors.tealTint
              : card
              ? theme.colorScheme.surfaceContainer
              : null,
          borderRadius: radius,
          border: !card
              ? null
              : chosen
              ? Border.all(color: colors.accentText, width: 2)
              : Border.all(color: colors.hairline),
        ),
        child: AppInkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _height),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: card ? 14 : AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                spacing: AppSpacing.smd,
                children: [
                  DzIcon(
                    DzIcons.mapPin,
                    size: 22,
                    color: chosen ? colors.accentText : muted,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: AppTextStyles.dzRowTitle(theme)
                              .copyWith(height: 21 / 16),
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
                    DzIcon(DzIcons.check, size: 20, color: colors.accentText),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
