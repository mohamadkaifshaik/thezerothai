import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/feature_flags/sign_in_methods_feature_flag.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/layout/app_section_header.dart';
import '../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_failure.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import 'bloc/sign_in_methods_cubit.dart';
import 'settings_up.dart';
import 'widgets/confirm_its_you.dart';
import 'widgets/new_password_dialog.dart';

/// Title of Settings > Sign-in methods.
const kSignInMethodsTitle = 'Sign-in methods';

/// Confirmation copy for removing a sign-in method (pre-removal design §3(c), §8).
const kSignInMethodRemoveMessage =
    'Removing a sign-in method signs you out everywhere else. '
    "You'll need to sign in again on your other devices.";

/// Snackbar after a password change (Firebase ends the other sessions).
const kPasswordChangedMessage =
    "Password changed. You'll need to sign in again on your other devices.";

/// Settings > Sign-in methods (`/settings/sign-in-methods`).
///
/// Gated behind [kFeatureSignInMethods]: when off (e.g. a typed URL), shows
/// an unavailable message and makes no RPC call.
class SignInMethodsScreen extends StatelessWidget {
  const SignInMethodsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final enabled = isFeatureEnabled(context, kFeatureSignInMethods);
    return Scaffold(
      appBar: phone
          ? AppTopBar.of(
              context,
              style: AppTopBarStyle.back,
              title: kSignInMethodsTitle,
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRouter.settingsPath),
            )
          : AppBar(
              leading: settingsUpButton(
                context,
                settingsUpLocation(AppRouter.signInMethodsPath),
              ),
              title: const Text(kSignInMethodsTitle),
            ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
            child: enabled
                ? BlocProvider<SignInMethodsCubit>(
                    create: (context) => SignInMethodsCubit(
                      identityRepository: context.read<IdentityRepository>(),
                      onUnexpectedError: context
                          .read<UnexpectedErrorReporter?>(),
                      onNeedReviewChanged: (needReview) {
                        context.read<OnboardingBloc?>()?.add(
                          OnboardingSignInMethodsNeedReviewChanged(needReview),
                        );
                      },
                    )..load(),
                    child: const _SignInMethodsBody(),
                  )
                : ListView(
                    padding:
                        const EdgeInsets.all(AppSpacing.md) +
                        shellBottomInsets(context),
                    children: const [
                      HeadlineMessage(
                        title: "Sign-in methods aren't available",
                        body: 'There is nothing to manage here right now.',
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _SignInMethodsBody extends StatelessWidget {
  const _SignInMethodsBody();

  Future<bool> _reauth(
    BuildContext context,
    SignInMethodsCubit cubit, {
    required bool again,
    required String body,
  }) {
    if (!context.mounted) return Future.value(false);
    final auth = context.read<AuthRepository>();
    // Prefer confirmed methods if any are listed so a thief-linked provider
    // cannot hijack re-auth; otherwise let the user pick from all linked ones.
    final confirmed = cubit.state.confirmedProviderIds;
    final allowed = confirmed.isNotEmpty
        ? confirmed
        : cubit.state.methods.map((m) => m.providerId).toList();
    return confirmItsYou(
      context,
      auth,
      again: again,
      body: body,
      allowedProviders: allowed.isNotEmpty ? allowed : null,
    );
  }

  Future<void> _confirm(
    BuildContext context,
    SignInMethodsCubit cubit,
    identity.SignInMethod method,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await cubit.confirm(
      method.methodRef,
      reauth: ({bool again = false}) => _reauth(
        context,
        cubit,
        again: again,
        body: 'Sign in again with a confirmed method to confirm this sign-in method.',
      ),
    );
    if (!messenger.mounted) return;
    _showResult(messenger, result, confirmed: true);
  }

  Future<void> _remove(
    BuildContext context,
    SignInMethodsCubit cubit,
    identity.SignInMethod method,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final label = signInProviderLabel(method.providerId);
    final ok = await showAppAlertConfirm(
      context,
      title: 'Remove $label?',
      message: kSignInMethodRemoveMessage,
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final result = await cubit.remove(
      method.methodRef,
      reauth: ({bool again = false}) => _reauth(
        context,
        cubit,
        again: again,
        body: 'Sign in again to remove this sign-in method.',
      ),
    );
    if (!messenger.mounted) return;
    _showResult(messenger, result, confirmed: false);
  }

  /// Change password: the current password first (a fresh sign-in, so
  /// Firebase accepts the change), then the new one twice. Firebase revokes
  /// the other sessions' refresh tokens, and [AuthRepository.updatePassword]
  /// ends them on the server too (EndOtherSessions).
  Future<void> _changePassword(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final auth = context.read<AuthRepository>();
    final confirmed = await confirmItsYou(
      context,
      auth,
      body: 'Enter your current password to change it.',
      allowedProviders: const ['password'],
    );
    if (!confirmed || !context.mounted) return;
    final newPassword = await showNewPasswordDialog(context);
    if (newPassword == null) return;
    String text;
    try {
      await auth.updatePassword(newPassword);
      text = kPasswordChangedMessage;
    } on AuthCancelled {
      return;
    } on AuthFailure catch (failure) {
      text = failure.message.isNotEmpty
          ? failure.message
          : "Couldn't change your password. Please try again.";
    }
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _showResult(
    ScaffoldMessengerState messenger,
    SignInMethodActionResult result, {
    required bool confirmed,
  }) {
    if (result.outcome == SignInMethodActionOutcome.cancelled ||
        result.outcome == SignInMethodActionOutcome.notAttempted) {
      return;
    }
    final text = switch (result.outcome) {
      SignInMethodActionOutcome.succeeded =>
        confirmed
            ? 'Sign-in method confirmed.'
            : result.otherSessionsEnded
            ? 'Sign-in method removed. Your other devices were signed out.'
            : 'Sign-in method removed.',
      SignInMethodActionOutcome.needsReauth =>
        'Sign in again to finish this change.',
      SignInMethodActionOutcome.unconfirmedSession =>
        SignInMethodUnconfirmedException.userMessage,
      SignInMethodActionOutcome.failed =>
        result.error?.message.isNotEmpty == true
            ? result.error!.message
            : "Couldn't update your sign-in methods. Please try again.",
      SignInMethodActionOutcome.cancelled ||
      SignInMethodActionOutcome.notAttempted => '',
    };
    if (text.isEmpty) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SignInMethodsCubit>();
    final theme = Theme.of(context);
    return BlocBuilder<SignInMethodsCubit, SignInMethodsState>(
      builder: (context, state) {
        if (state.status == SignInMethodsStatus.failed) {
          return AppErrorView(
            error: state.error ?? const UnknownApiException(''),
            onRetry: cubit.load,
          );
        }
        if (state.status == SignInMethodsStatus.loading) {
          return ListView(
            padding:
                const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.lg) +
                shellBottomInsets(context),
            children: const [
              SettingsGroupPlaceholder(
                rows: 2,
                semanticsLabel: 'Loading your sign-in methods',
              ),
            ],
          );
        }
        final canRemoveAny = state.methods.length > 1;
        return ListView(
          padding:
              const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.lg) +
              shellBottomInsets(context),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Text(
                'Check how your account can be signed in. Confirm methods you '
                "recognise, and remove anything you don't.",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const AppSectionHeader(title: 'Linked methods'),
            SettingsGroup(
              rows: [
                if (state.methods.isEmpty)
                  const SettingsRow(
                    icon: Icons.key_outlined,
                    title: 'No sign-in methods found',
                  )
                else
                  for (final method in state.methods)
                    _SignInMethodRow(
                      method: method,
                      busy: state.busyMethodRef == method.methodRef,
                      anyBusy: state.busyMethodRef != null,
                      canRemove: canRemoveAny && !method.current,
                      onConfirm: () => unawaited(_confirm(context, cubit, method)),
                      onRemove: () => unawaited(_remove(context, cubit, method)),
                      onChangePassword:
                          method.providerId == 'password' &&
                              method.state ==
                                  identity
                                      .SignInMethodState
                                      .SIGN_IN_METHOD_STATE_CONFIRMED
                          ? () => unawaited(_changePassword(context))
                          : null,
                    ),
              ],
            ),
            if (canRemoveAny)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Text(
                  'Removing a sign-in method signs you out everywhere else.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SignInMethodRow extends StatelessWidget {
  const _SignInMethodRow({
    required this.method,
    required this.busy,
    required this.anyBusy,
    required this.canRemove,
    required this.onConfirm,
    required this.onRemove,
    this.onChangePassword,
  });

  final identity.SignInMethod method;
  final bool busy;
  final bool anyBusy;
  final bool canRemove;
  final VoidCallback onConfirm;
  final VoidCallback onRemove;

  /// Set on a confirmed email-and-password method only.
  final VoidCallback? onChangePassword;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = signInProviderLabel(method.providerId);
    final isConfirmed =
        method.state ==
        identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED;
    final isUnconfirmed =
        method.state ==
        identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  signInProviderIcon(method.providerId),
                  size: AppIconSize.md,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (method.email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        method.email,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _StatusChip(
                          label: isConfirmed ? 'Confirmed' : 'Unconfirmed',
                          color: isConfirmed
                              ? colors.primary
                              : colors.error,
                          background: isConfirmed
                              ? colors.primaryContainer
                              : colors.errorContainer,
                        ),
                        if (method.current)
                          _StatusChip(
                            label: 'Current session',
                            color: colors.onSecondaryContainer,
                            background: colors.secondaryContainer,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (busy)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.xs),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
          if (!busy &&
              (isUnconfirmed || canRemove || onChangePassword != null)) ...[
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppIconSize.md + AppSpacing.md,
              ),
              child: Wrap(
                spacing: AppSpacing.sm,
                children: [
                  if (isUnconfirmed)
                    FilledButton.tonal(
                      onPressed: anyBusy ? null : onConfirm,
                      child: const Text('Confirm'),
                    ),
                  if (onChangePassword != null)
                    TextButton(
                      onPressed: anyBusy ? null : onChangePassword,
                      child: const Text('Change password'),
                    ),
                  if (canRemove)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: colors.error,
                      ),
                      onPressed: anyBusy ? null : onRemove,
                      child: const Text('Remove'),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
