import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/buttons/app_focus_edge.dart';
import 'widgets/own_device_row.dart';
import '../../../shared/widgets/primitives/layout/app_form_column.dart';
import '../../../shared/format/calendar_day.dart';
import '../../auth/presentation/widgets/sign_in_provider_mark.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_more_button.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/device_sign_out_feature_flag.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/feature_flags/sign_in_methods_feature_flag.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../account/data/account_repository.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_failure.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import 'bloc/sign_in_methods_cubit.dart';
import 'settings_up.dart';
import 'widgets/confirm_its_you.dart';
import 'widgets/new_password_dialog.dart';
import 'widgets/signed_out_all_dialog.dart';

/// Title of Settings > Sign-in methods.
const kSignInMethodsTitle = 'Sign-in methods';

/// Confirmation copy for removing a sign-in method (pre-removal design §3(c), §8).
/// The removal ended this device's sign-in too.
const kSignInMethodRemovedThisDeviceToo =
    'Sign-in method removed. This device was signed out too. Sign in again to '
    'keep going.';

const kSignInMethodRemoveMessage =
    'Removing a sign-in method signs you out everywhere else. '
    "You'll need to sign in again on your other devices.";

/// Snackbar after a password change (Firebase ends the other sessions).
const kPasswordChangedMessage =
    "Password changed. You'll need to sign in again on your other devices.";

/// Before and after "Sign out everywhere else".
const kSignOutElsewhereTitle = 'Sign out everywhere else';
const kSignOutElsewhereMessage =
    'Every other phone, tablet and browser will need to sign in again. '
    'You stay signed in here.';
const kSignedOutElsewhere = 'Your other devices were signed out.';

/// Before and after "Sign out" beside one device.
const kSignOutSessionTitle = 'Sign out this device?';
const kSignedOutSession = 'That device was signed out.';

/// Settings > Sign-in methods (`/settings/sign-in-methods`).
///
/// Gated behind [kFeatureSignInMethods]: when off (e.g. a typed URL), shows
/// an unavailable message and makes no RPC call.
class SignInMethodsScreen extends StatelessWidget {
  const SignInMethodsScreen({super.key});

  /// Null while `device_sign_out` is off: the server would refuse the calls.
  static AccountRepository? _accounts(BuildContext context) =>
      featureEnabledSnapshot(context, kFeatureDeviceSignOut)
      ? context.read<AccountRepository?>()
      : null;

  @override
  Widget build(BuildContext context) {
    final enabled = isFeatureEnabled(context, kFeatureSignInMethods);
    final page = Scaffold(
      appBar: AppPageBar(
        title: kSignInMethodsTitle,
        onBack: () => leaveSettingsLeaf(context, AppRouter.signInMethodsPath),
        actions: [if (enabled) const _SignInMethodsMenu()],
      ),
      body: SafeArea(
        bottom: false,
        child: AppFormColumn(
          child: enabled
              ? const _SignInMethodsBody()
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
    );
    if (!enabled) return page;
    return BlocProvider<SignInMethodsCubit>(
      create: (context) => SignInMethodsCubit(
        identityRepository: context.read<IdentityRepository>(),
        onUnexpectedError: context.read<UnexpectedErrorReporter?>(),
        accounts: _accounts(context),
        onNeedReviewChanged: (needReview) {
          context.read<OnboardingBloc?>()?.add(
            OnboardingSignInMethodsNeedReviewChanged(needReview),
          );
        },
      )..load(),
      child: page,
    );
  }
}

/// What the page and its menu ask before a change, and say after it.
mixin _SignInMethodsActions on StatelessWidget {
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

  void _showResult(
    ScaffoldMessengerState messenger,
    SignInMethodActionResult result, {
    required String done,
  }) {
    if (result.outcome == SignInMethodActionOutcome.cancelled ||
        result.outcome == SignInMethodActionOutcome.notAttempted) {
      return;
    }
    final text = switch (result.outcome) {
      SignInMethodActionOutcome.succeeded => done,
      SignInMethodActionOutcome.needsReauth =>
        'Sign in again to finish this change.',
      SignInMethodActionOutcome.unconfirmedSession =>
        SignInMethodUnconfirmedException.userMessage,
      SignInMethodActionOutcome.failed =>
        switch (result.error) {
              StateConflictException(reason: 'current_method') =>
                "You can't remove the method you signed in with here.",
              StateConflictException(reason: 'only_method') =>
                "You can't remove your only sign-in method.",
              _ => null,
            } ??
            (result.error?.message.isNotEmpty == true
                ? result.error!.message
                : "Couldn't update your sign-in methods. Please try again."),
      SignInMethodActionOutcome.cancelled ||
      SignInMethodActionOutcome.notAttempted => '',
    };
    if (text.isEmpty) return;
    messenger.showAppSnack(text);
  }
}

/// The menu of the page: "Sign out everywhere else".
class _SignInMethodsMenu extends StatelessWidget with _SignInMethodsActions {
  const _SignInMethodsMenu();

  Future<void> _signOutElsewhere(
    BuildContext context,
    SignInMethodsCubit cubit,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showAppAlertConfirm(
      context,
      title: '$kSignOutElsewhereTitle?',
      message: kSignOutElsewhereMessage,
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final result = await cubit.signOutElsewhere(
      reauth: ({bool again = false}) => _reauth(
        context,
        cubit,
        again: again,
        body: 'Sign in again to sign out your other devices.',
      ),
    );
    if (!messenger.mounted) return;
    _showResult(messenger, result, done: kSignedOutElsewhere);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<SignInMethodsCubit>();
    if (cubit.accounts == null) return const SizedBox.shrink();
    return AppMoreButton<void>(
      tooltip: 'Sign-in options',
      enabled:
          cubit.state.status == SignInMethodsStatus.ready &&
          cubit.state.busyMethodRef == null,
      onSelected: (_) {},
      itemBuilder: (_) => [
        PopupMenuItem(
          onTap: () => unawaited(_signOutElsewhere(context, cubit)),
          child: const AppMenuItemRow(
            icon: DzIcons.out,
            label: kSignOutElsewhereTitle,
          ),
        ),
      ],
    );
  }
}

class _SignInMethodsBody extends StatelessWidget with _SignInMethodsActions {
  const _SignInMethodsBody();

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
    _showResult(messenger, result, done: 'Sign-in method confirmed.');
  }

  Future<void> _remove(
    BuildContext context,
    SignInMethodsCubit cubit,
    identity.SignInMethod method,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final auth = context.read<AuthRepository>();
    final uid = auth.currentUser?.uid;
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
    // Firebase ends every sign-in of the account at once, usually this one
    // too: said now, not when its token runs out within the hour.
    if (result.otherSessionsEnded && uid != null) {
      final probed = await auth.checkOwnRemoval(uid);
      if (probed != SignInProbe.alive) {
        if (context.mounted && auth.currentUser?.uid == uid) {
          await showSignedOutAllDialog(
            context,
            auth,
            uid: uid,
            probed: probed,
            body: kSignInMethodRemovedThisDeviceToo,
          );
        } else {
          auth.reportRemovalSignedOutAll(uid, probed: probed);
        }
        return;
      }
    }
    if (!messenger.mounted) return;
    _showResult(
      messenger,
      result,
      done: result.otherSessionsEnded
          ? 'Sign-in method removed. Your other devices were signed out.'
          : 'Sign-in method removed.',
    );
  }

  /// Change password: the current password first (a fresh sign-in, so
  /// Firebase accepts the change), then the new one twice. Firebase revokes
  /// the other sessions' refresh tokens, and [AuthRepository.updatePassword]
  /// ends them on the server too (EndOtherSessions).
  Future<void> _changePassword(BuildContext context) async {
    final cubit = context.read<SignInMethodsCubit>();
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
      await cubit.whilePasswordChanges(() => auth.updatePassword(newPassword));
      text = kPasswordChangedMessage;
    } on AuthCancelled {
      return;
    } on AuthFailure catch (failure) {
      text = failure.message.isNotEmpty
          ? failure.message
          : "Couldn't change your password. Please try again.";
    }
    if (!messenger.mounted) return;
    messenger.showAppSnack(text);
  }

  Future<void> _signOutOf(
    BuildContext context,
    SignInMethodsCubit cubit,
    identity.AccountSession session,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showAppAlertConfirm(
      context,
      title: kSignOutSessionTitle,
      message:
          '${_SessionRow.titleOf(context, session)}. '
          '${_SessionRow.subtitleOf(session, DateTime.now())}. '
          'It will need to sign in again.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final result = await cubit.signOutOf(
      session.id,
      reauth: ({bool again = false}) => _reauth(
        context,
        cubit,
        again: again,
        body: 'Sign in again to sign out another device.',
      ),
    );
    if (!messenger.mounted) return;
    _showResult(messenger, result, done: kSignedOutSession);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SignInMethodsCubit>();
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
                const EdgeInsets.only(
                  top: AppSpacing.md,
                  bottom: AppSpacing.lg,
                ) +
                shellBottomInsets(context),
            children: const [
              SettingsGroupPlaceholder(
                rows: 2,
                semanticsLabel: 'Loading your sign-in methods',
              ),
            ],
          );
        }
        final several = state.methods.length > 1;
        final busy = state.busyMethodRef != null;
        final password = state.methods.any(
          (m) => m.providerId == 'password' && _confirmed(m),
        );
        return ListView(
          padding:
              const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.lg) +
              shellBottomInsets(context),
          children: [
            SettingsGroup(
              title: 'Linked methods',
              rows: [
                if (state.methods.isEmpty)
                  const SettingsRow(
                    icon: DzIcons.key,
                    title: 'No sign-in methods found',
                  ),
                for (final method in state.methods)
                  _SignInMethodRow(
                    method: method,
                    busy: state.busyMethodRef == method.methodRef,
                    enabled: !busy,
                    onConfirm: _confirmed(method)
                        ? null
                        : () => unawaited(_confirm(context, cubit, method)),
                    // The server keeps the last one and the one in use.
                    onRemove: several && !method.current
                        ? () => unawaited(_remove(context, cubit, method))
                        : null,
                  ),
              ],
            ),
            if (password)
              SettingsGroup(
                title: 'Password',
                rows: [
                  SettingsRow(
                    icon: DzIcons.key,
                    title: 'Change password',
                    subtitle: 'Other devices will need to sign in again',
                    onTap: busy
                        ? null
                        : () => unawaited(_changePassword(context)),
                  ),
                ],
              ),
            SettingsGroup(
              title: "Where you're signed in",
              rows: [
                if (state.sessions.isEmpty)
                  _SessionRow(identity.AccountSession(current: true)),
                for (final session in state.sessions)
                  _SessionRow(
                    session,
                    busy: state.busyMethodRef == session.id,
                    onSignOut: busy
                        ? null
                        : () => unawaited(_signOutOf(context, cubit, session)),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

bool _confirmed(identity.SignInMethod method) =>
    method.state == identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED;

/// One linked method: what it is, whether it is confirmed, and Remove in its
/// menu, because removing one signs the account out elsewhere.
class _SignInMethodRow extends StatelessWidget {
  const _SignInMethodRow({
    required this.method,
    required this.busy,
    required this.enabled,
    required this.onConfirm,
    required this.onRemove,
  });

  final identity.SignInMethod method;
  final bool busy;
  final bool enabled;

  /// Null for a confirmed method.
  final VoidCallback? onConfirm;

  /// Null for a method that has to stay.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = signInProviderLabel(method.providerId);
    final onConfirm = this.onConfirm;
    final onRemove = this.onRemove;
    final status = onConfirm == null
        ? const AppTintBadge(label: 'Confirmed', icon: DzIcons.check)
        : AppPillButton(
            label: 'Confirm',
            variant: AppButtonVariant.navy,
            compact: true,
            onPressed: enabled ? onConfirm : null,
          );
    // Large text takes the status under the name, so neither is squeezed.
    final stacked =
        MediaQuery.textScalerOf(context).scale(1) >=
        SettingsRow.stackValueScale;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        14,
        AppSpacing.smd,
        AppSpacing.xs,
        AppSpacing.smd,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Center(child: SignInProviderMark(method.providerId)),
          ),
          const SizedBox(width: AppSpacing.smd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: SettingsRow.titleStyle(context)),
                if (method.email.isNotEmpty)
                  Text(
                    method.email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: AppTypeTokens.weightBody,
                    ),
                  ),
                if (stacked && !busy)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: status,
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (busy) const AppSpinner() else if (!stacked) status,
          if (onRemove == null)
            const SizedBox(width: 10)
          else
            PopupMenuButton<void>(
              tooltip: '$label options',
              enabled: enabled,
              icon: const DzIcon(DzIcons.more, size: AppIconButton.iconSize),
              itemBuilder: (_) => [
                PopupMenuItem<void>(
                  onTap: onRemove,
                  child: AppFocusEdge(
                    outset: AppFocusEdge.aroundText,
                    child: Text(
                      'Remove',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One device the account is signed in on: this one with its badge, another
/// one with "Sign out". Devices have no names here, only their kind and two
/// dates.
class _SessionRow extends StatelessWidget {
  const _SessionRow(this.session, {this.busy = false, this.onSignOut});

  final identity.AccountSession session;
  final bool busy;
  final VoidCallback? onSignOut;

  static String titleOf(
    BuildContext context,
    identity.AccountSession session,
  ) => session.current
      ? 'This ${deviceNoun(context)}'
      : switch (session.platform) {
          identity.SessionPlatform.SESSION_PLATFORM_ANDROID => 'Android device',
          identity.SessionPlatform.SESSION_PLATFORM_IOS => 'iPhone or iPad',
          identity.SessionPlatform.SESSION_PLATFORM_WEB => 'Web browser',
          _ => 'Another device',
        };

  static String subtitleOf(identity.AccountSession session, DateTime now) {
    if (session.current) return 'Active now';
    final seen = formatPastDay(session.lastSeenAt.toDateTime(), now);
    return 'Signed in ${formatDayNear(session.signedInAt.toDateTime(), now)}, '
        'active ${switch (seen) {
          'Today' || 'Yesterday' => seen.toLowerCase(),
          _ => 'on $seen',
        }}';
  }

  @override
  Widget build(BuildContext context) {
    final web =
        kIsWeb ||
        session.platform == identity.SessionPlatform.SESSION_PLATFORM_WEB;
    final title = titleOf(context, session);
    final row = SettingsRow(
      icon: web ? DzIcons.laptop : DzIcons.phoneDev,
      title: title,
      subtitle: subtitleOf(session, DateTime.now()),
      value: session.current ? const AppTintBadge(label: 'Current') : null,
      valueLabel: session.current ? 'Current' : null,
    );
    if (session.current) return row;
    return Row(
      children: [
        Expanded(child: row),
        if (busy)
          const AppSpinner()
        else
          AppPillButton(
            label: 'Sign out',
            semanticsLabel: 'Sign out, $title',
            variant: AppButtonVariant.text,
            compact: true,
            onPressed: onSignOut,
          ),
        const SizedBox(width: AppSpacing.md),
      ],
    );
  }
}
