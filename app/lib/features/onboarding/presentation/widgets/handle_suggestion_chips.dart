import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';

/// Up to five tappable free handles under a taken one (sign-up and Change
/// handle). Tapping one fills the field and asks for it to be checked again
/// (the caller does both in [onChosen]). The look is built from the theme's
/// chips; the design mocks have no suggestion chips.
class HandleSuggestionChips extends StatelessWidget {
  const HandleSuggestionChips({
    super.key,
    required this.handles,
    required this.onChosen,
    this.enabled = true,
  });

  final List<String> handles;
  final ValueChanged<String> onChosen;

  /// False while the form is being sent: the chips show but do nothing.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (handles.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Try one of these',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          key: const ValueKey('handle-suggestions'),
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final h in handles)
              AppFilterPill(
                label: '@$h',
                semanticsLabel: 'Use @$h',
                selected: false,
                onPressed: enabled ? () => onChosen(h) : null,
              ),
          ],
        ),
      ],
    );
  }
}
