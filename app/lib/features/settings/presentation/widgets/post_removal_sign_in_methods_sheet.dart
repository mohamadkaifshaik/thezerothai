import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';

/// Copy for the post-removal sign-in methods prompt (pre-removal design §3(c)).
const kPostRemovalSignInMethodsTitle = 'Check your sign-in methods';
const kPostRemovalSignInMethodsBody =
    "Check how your account can be signed in. Remove anything you don't "
    'recognise.';
const kPostRemovalSignInMethodsAction = 'Review sign-in methods';

/// Offers a post-removal sheet after a REMOTE device removal when
/// `sign_in_methods` is enabled, linking to Settings > Sign-in methods.
Future<void> showPostRemovalSignInMethodsSheet(
  BuildContext context, {
  VoidCallback? onReview,
}) async {
  final shouldReview = await showAppSheet<bool>(
    context: context,
    material: const MaterialSheetOptions(showDragHandle: true),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                kPostRemovalSignInMethodsTitle,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                kPostRemovalSignInMethodsBody,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppPillButton(
                label: kPostRemovalSignInMethodsAction,
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: AppSpacing.xs),
              AppPillButton(
                label: 'Not now',
                variant: AppButtonVariant.text,
                onPressed: () => Navigator.of(sheetContext).pop(false),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (shouldReview != true || !context.mounted) return;
  if (onReview != null) {
    onReview();
    return;
  }
  final router = GoRouter.maybeOf(context);
  if (router == null) return;
  final masterDetail =
      MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
  if (masterDetail) {
    router.go(AppRouter.signInMethodsPath);
  } else {
    await router.push(AppRouter.signInMethodsPath);
  }
}
