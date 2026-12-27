import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// Banner shown in Settings when `sign_in_methods` is enabled and
/// `GetMe.sign_in_methods_need_review` is true.
class SignInMethodsReviewBanner extends StatelessWidget {
  const SignInMethodsReviewBanner({super.key, required this.onReview});

  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Material(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DzIcon(
                    DzIcons.shield,
                    size: AppIconSize.md,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Review your sign-in methods',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.onSecondaryContainer,
                            fontWeight: AppTypeTokens.weightUi,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Check how your account can be signed in. Confirm '
                          "methods you recognise, or remove anything you don't.",
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AppPillButton(
                  label: 'Review sign-in methods',
                  variant: AppButtonVariant.outline,
                  onPressed: onReview,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
