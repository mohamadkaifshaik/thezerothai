import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../request_sign_out.dart';

/// Full-screen guidance shown when the server refuses this session with
/// `ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED` (after a device removal or removed
/// sign-in method, this session signed in with a method the account has not
/// confirmed).
///
/// Never auto-signs-out in a loop: the user reads the guidance and initiates
/// sign-out explicitly to switch to a confirmed sign-in method.
class SignInMethodUnconfirmedView extends StatelessWidget {
  const SignInMethodUnconfirmedView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.mobile),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: AppIconSize.xl,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Confirm this sign-in method',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: AppTypeTokens.weightDisplay,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      SignInMethodUnconfirmedException.userMessage,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppPillButton(
                      label: 'Sign out',
                      onPressed: () => unawaited(requestSignOut(context)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
