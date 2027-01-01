import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../domain/location_copy.dart';

/// The tick, as a card of its own: the whole of it takes the tap.
class LocationAdultTick extends StatelessWidget {
  const LocationAdultTick({
    super.key,
    required this.ticked,
    required this.onTap,
  });

  final bool ticked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Semantics(
      container: true,
      checked: ticked,
      label: kLocationAdultTick,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          side: BorderSide(color: colors.uiBorder),
        ),
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.field),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 13,
            ),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: ticked ? colors.accentText : null,
                    border: ticked
                        ? null
                        : Border.all(color: colors.uiBorder, width: 2),
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                  ),
                  child: ticked
                      ? DzIcon(
                          DzIcons.check,
                          size: 18,
                          color: theme.colorScheme.surface,
                        )
                      : null,
                ),
                Expanded(
                  child: Text(
                    kLocationAdultTick,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: AppTypeTokens.weightLabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
