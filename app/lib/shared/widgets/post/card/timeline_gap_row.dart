import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../primitives/buttons/app_ink_well.dart';
import '../../primitives/feedback/app_spinner.dart';

/// A gap marker between two runs of cached posts: tap to load the posts in
/// between with the gap's page token.
class TimelineGapRow extends StatelessWidget {
  const TimelineGapRow({
    super.key,
    required this.loading,
    required this.onTap,
    this.noun = 'posts',
  });

  final bool loading;
  final VoidCallback onTap;

  /// What the gap holds (`posts`, `notifications`), for the label.
  final String noun;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: loading ? 'Loading more $noun' : 'Show more $noun',
      onTap: loading ? null : onTap,
      excludeSemantics: true,
      child: AppInkWell(
        onTap: loading ? null : onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Center(
            child: loading
                ? const AppSpinner()
                : Text(
                    'Show more $noun',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: context.appColors.accentText),
                  ),
          ),
        ),
      ),
    );
  }
}
