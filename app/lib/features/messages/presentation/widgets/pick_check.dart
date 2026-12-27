import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';

/// The circle at the end of a person who can be chosen.
class PickCheck extends StatelessWidget {
  const PickCheck({super.key, required this.picked});

  final bool picked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: picked ? context.appColors.accentText : null,
        border: picked ? null : Border.all(color: colors.outline, width: 2),
      ),
      child: picked
          ? DzIcon(
              DzIcons.check,
              size: 16,
              strokeWidth: 3,
              color: colors.surfaceContainer,
            )
          : null,
    );
  }
}

/// The title over a part of a list of people, announced as a header.
class PickHeading extends StatelessWidget {
  const PickHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          10,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: AppTypeTokens.weightUi,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
