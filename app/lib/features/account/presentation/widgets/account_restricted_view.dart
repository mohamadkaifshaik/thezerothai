import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../auth/presentation/request_sign_out.dart';
import '../../../moderation/presentation/account_status_screen.dart';

/// Full-screen state for the signed-in account being suspended (or pending
/// deletion, which the note under the title explains): every RPC but DeleteAccount and the caller's own moderation
/// decisions (GetMyEnforcements, SubmitAppeal) answers ACCOUNT_RESTRICTED, so
/// the app has nothing else to show. Offers Account status (the account's own
/// decisions and their appeal, opened over this view: its route would show
/// this view again) and sign-out. It never names a reporter or a moderator,
/// and other people's suspended or hidden content keeps the ordinary "not
/// available" wording elsewhere.
/// Shown under the restriction: someone who just deleted their account and
/// signed in again sees this view until the erasure finishes.
const kAccountDeletionInProgressNote =
    'If you asked to delete this account, its data is being erased now. '
    "That can take a little while, and there's nothing more you need to do.";

class AccountRestrictedView extends StatelessWidget {
  const AccountRestrictedView({super.key});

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
                      Icons.block_outlined,
                      size: AppIconSize.xl,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'This account is restricted',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: AppTypeTokens.weightDisplay,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      "You can't use dZeroth with this account right now.",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    // A deletion in progress answers ACCOUNT_RESTRICTED too
                    // (the server sends no status), so the copy covers it.
                    Text(
                      kAccountDeletionInProgressNote,
                      key: const ValueKey('restricted-deletion-note'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // States-Account.dc.html: the gradient pill.
                    AppPillButton(
                      label: 'Sign out',
                      onPressed: () => unawaited(requestSignOut(context)),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppPillButton(
                      key: const ValueKey('restricted-account-status'),
                      label: kAccountStatusTitle,
                      variant: AppButtonVariant.outline,
                      onPressed: () => unawaited(
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AccountStatusScreen(),
                          ),
                        ),
                      ),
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
