import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The circle at the end of a person who can be chosen.
class PickCheck extends StatelessWidget {
  const PickCheck({super.key, required this.picked});

  final bool picked;

  @override
  Widget build(BuildContext context) => Icon(
    picked ? Icons.check_circle : Icons.radio_button_unchecked,
    size: AppIconSize.lg,
    color: picked
        ? context.appColors.accentText
        : Theme.of(context).colorScheme.onSurfaceVariant,
  );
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
          AppSpacing.smd,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
