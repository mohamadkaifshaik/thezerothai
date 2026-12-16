import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The note's heading: names no method and no provider (auth audit P2-1).
const kLinkPendingTitle = 'This email already uses another sign-in method.';

/// What happens next.
const kLinkPendingBody =
    "Sign in the way you did before, and we'll add the new method to your "
    'account.';

/// Shown on the sign-in screens while `AuthState.linkPending` is set (auth
/// audit P2-2): a sign-in was refused because the email already belongs to an
/// account with another method, and the app links the refused method after
/// the next sign-in with that email. Announced once (live region). On the
/// sign-up screen it also offers the way to sign in.
class LinkPendingNotice extends StatelessWidget {
  const LinkPendingNotice({super.key, this.onSignIn, required this.onDismiss});

  /// Goes to sign-in (sign-up screen only); null hides the action.
  final VoidCallback? onSignIn;

  /// Drops the refused method; nothing is linked.
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final actionStyle = TextButton.styleFrom(
      foregroundColor: colors.accentText,
      // 48 dp targets on every platform (the mobile layout is the reference).
      minimumSize: const Size(48, 48),
      tapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    );
    return Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: ExcludeSemantics(
                  child: Icon(
                    Icons.link,
                    size: AppIconSize.sm,
                    color: colors.accentText,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kLinkPendingTitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: AppTypeTokens.weightLabel,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      kLinkPendingBody,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              if (onSignIn != null)
                TextButton(
                  style: actionStyle,
                  onPressed: onSignIn,
                  child: const Text('Sign in instead'),
                ),
              TextButton(
                style: actionStyle,
                onPressed: onDismiss,
                child: const Text('Not now'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
