import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_board_page.dart';
import '../../domain/onboarding_steps.dart';

/// One of the first steps after signing up: how far along it is and a title on
/// the teal band, the [body] on the card and one [action].
///
/// On a phone the action is pinned at the bottom, above the keyboard, unless
/// the window is too low for that. Otherwise it is under the body, and a
/// desktop has room for [aside] beside the card.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.step,
    required this.title,
    this.message,
    required this.body,
    required this.action,
    this.enabledFeatures,
    this.topAction,
    this.below,
    this.aside,
    this.width = 560,
  });

  final OnboardingStep step;

  /// Which steps this account gets; null while that is not known.
  final Set<String>? enabledFeatures;
  final String title;

  /// The sentence the card opens with.
  final String? message;
  final Widget body;
  final Widget action;

  /// Skip, or Sign out on the first step.
  final Widget? topAction;

  /// Under the card.
  final Widget? below;

  /// Beside the card, on a desktop only.
  final Widget? aside;
  final double width;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final pinned =
        media.size.width < AppBreakpoints.mobile &&
        media.size.height - media.viewInsets.bottom >=
            360 * media.textScaler.scale(1);
    return AppBoardPage(
      top: Row(
        children: [
          Expanded(
            child: StepProgress(step: step, enabledFeatures: enabledFeatures),
          ),
          ?topAction,
        ],
      ),
      title: title,
      width: width,
      card: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message case final message?) ...[
            Text(message, style: AppTextStyles.dzLead(Theme.of(context))),
            const SizedBox(height: 18),
          ],
          body,
          if (!pinned) ...[const SizedBox(height: AppSpacing.lg), action],
        ],
      ),
      below: below,
      aside: media.size.width >= AppBreakpoints.desktop ? aside : null,
      footer: pinned ? action : null,
    );
  }
}

/// The steps as the seats of a plan, taken up to this one, and which it is.
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, this.enabledFeatures});

  final OnboardingStep step;
  final Set<String>? enabledFeatures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final (:position, :total) = onboardingStepPosition(
      step,
      enabledFeatures: enabledFeatures,
    );
    final text = 'Step $position of $total';
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        spacing: 5,
        children: [
          for (var i = 1; i <= total; i++)
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= position ? ink : null,
                border: Border.all(color: ink, width: 1.5),
              ),
            ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              text,
              style: theme.textTheme.labelLarge?.copyWith(
                fontSize: AppFontSize.label,
                fontWeight: AppTypeTokens.weightUi,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
