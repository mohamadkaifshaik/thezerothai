import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../domain/onboarding_steps.dart';

/// One of the first steps after signing up: how far along it is, a title, a
/// sentence, the [body] and one [action].
///
/// On a phone the action is pinned at the bottom, above the keyboard, unless
/// the window is too low for that. From [AppBreakpoints.mobile] up the step is
/// a card in the middle, [width] wide, with [aside] beside it on a desktop.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.step,
    required this.title,
    required this.message,
    required this.body,
    required this.action,
    this.enabledFeatures,
    this.topAction,
    this.after,
    this.aside,
    this.width = 560,
  });

  final OnboardingStep step;

  /// Which steps this account gets; null while that is not known.
  final Set<String>? enabledFeatures;
  final String title;
  final String message;
  final Widget body;
  final Widget action;

  /// Skip, or Sign out on the first step.
  final Widget? topAction;

  /// Under everything else (Delete account).
  final Widget? after;
  final Widget? aside;
  final double width;

  static const double _asideWidth = 340;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final phone = media.size.width < AppBreakpoints.mobile;
    final pinned =
        phone &&
        media.size.height - media.viewInsets.bottom >=
            360 * media.textScaler.scale(1);
    final top = Row(
      children: [
        Expanded(
          child: StepProgress(step: step, enabledFeatures: enabledFeatures),
        ),
        ?topAction,
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: AppTextStyles.dzEntryTitle(context)),
        ),
        const SizedBox(height: 6),
        Text(message, style: AppTextStyles.dzLead(theme)),
        const SizedBox(height: 22),
        body,
        if (!pinned) ...[const SizedBox(height: AppSpacing.lg), action],
        ?after,
      ],
    );
    if (phone) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, AppSpacing.smd, 20, 0),
                child: top,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, AppSpacing.md),
                  child: content,
                ),
              ),
              if (pinned)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 20),
                  child: action,
                ),
            ],
          ),
        ),
      );
    }
    final card = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: context.appColors.hairline),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              28,
              AppSpacing.xl,
              28,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [top, const SizedBox(height: 22), content],
            ),
          ),
        ),
      ),
    );
    final beside = media.size.width >= AppBreakpoints.desktop ? aside : null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: beside == null
                ? card
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 56,
                    children: [
                      Flexible(child: card),
                      SizedBox(width: _asideWidth, child: beside),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The steps as seats: one taken for each step done, the name of this one,
/// and an open seat for each still to come.
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, this.enabledFeatures});

  final OnboardingStep step;
  final Set<String>? enabledFeatures;

  static const double _size = 26;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final (:position, :total) = onboardingStepPosition(
      step,
      enabledFeatures: enabledFeatures,
    );
    Widget seat(int i) {
      if (i < position) {
        return Container(
          width: _size,
          height: _size,
          decoration: BoxDecoration(
            color: colors.accentText,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: DzIcon(
            DzIcons.check,
            size: 15,
            strokeWidth: 3,
            color: theme.colorScheme.surfaceContainer,
          ),
        );
      }
      if (i == position) {
        return Container(
          constraints: const BoxConstraints(minHeight: _size),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.smd,
            vertical: AppSpacing.xs,
          ),
          decoration: ShapeDecoration(
            color: colors.tealTint,
            shape: const StadiumBorder(),
          ),
          child: Text(
            step.label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.accentText,
              fontWeight: AppTypeTokens.weightUi,
            ),
          ),
        );
      }
      return SizedBox.square(
        dimension: _size,
        child: CustomPaint(
          painter: DashedRingPainter(color: colors.uiBorder, stroke: 2),
        ),
      );
    }

    return Semantics(
      label: 'Step $position of $total',
      excludeSemantics: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [for (var i = 1; i <= total; i++) seat(i)],
      ),
    );
  }
}
