import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/telemetry/telemetry_device_forget.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/inputs/app_form_page.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart'
    show AppButtonVariant;
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../shared/widgets/primitives/layout/settings_phone_style.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../auth/presentation/bloc/auth_event.dart';
import '../../auth/presentation/bloc/auth_state.dart';
import '../../notifications/data/push_opt_in_store.dart';
import '../../posts/data/drafts_repository.dart';
import '../../premium/presentation/bloc/subscription_cubit.dart';
import '../../settings/presentation/settings_up.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../data/account_repository.dart';
import 'bloc/account_cubit.dart';
import 'widgets/delete_account_phone.dart';

const _retainedBase =
    "What remains: mentions of you in other people's posts, "
    'and backups, which expire within 14 days.';

/// Shown on Delete account in builds that sell Plus: deleting the account does
/// not cancel a store subscription (terms section 6).
const kDeleteKeepsSubscriptionNote =
    'Deleting your account does not cancel a Plus subscription. If you have '
    'one, cancel it in Google Play or the App Store first, or it keeps '
    'renewing.';

/// Friendly text for a failed DeleteAccount (never the raw server message).
String deleteAccountErrorMessage(AppException error) {
  return switch (error) {
    ReauthRequiredException() =>
      "We couldn't confirm it's you. Please sign in again, then retry.",
    final RateLimitedException e => rateLimitedMessage(e),
    QuotaExceededException() =>
      "You've hit today's limit for this action. It resets tomorrow.",
    DegradedModeException() =>
      'Dzeroth is in a limited mode right now. Please try again shortly.',
    FeatureDisabledException() => "This feature isn't available yet.",
    NetworkException() => 'No connection. Check your network and try again.',
    AccountRestrictedException() =>
      "This account can't be changed right now. If you already asked to "
          'delete it, deletion is in progress; sign out and check back later.',
    UnauthenticatedException() =>
      'Your session expired. Please sign in again, then retry.',
    EmailNotVerifiedException() =>
      'Please verify your email address to continue.',
    // Unreachable in practice (the cubit maps every unexpected error to
    // UnknownApiException); kept so no raw server text can ever show.
    _ => 'Something went wrong. Please try again.',
  };
}

/// True when [typed] is the caller's handle (case-insensitive, optional
/// leading "@", surrounding spaces ignored). An empty [handle] never matches.
bool handleMatches(String typed, String handle) {
  final t = typed.trim().replaceFirst(RegExp('^@'), '').toLowerCase();
  return handle.isNotEmpty && t == handle.toLowerCase();
}

/// The word typed to confirm when the caller has no handle yet (no profile).
const deleteConfirmWord = 'DELETE';

/// True when [typed] is [deleteConfirmWord] (case-insensitive).
bool confirmWordMatches(String typed) =>
    typed.trim().toLowerCase() == deleteConfirmWord.toLowerCase();

/// Settings -> Delete account (`/settings/delete-account`, only reachable
/// with the `account_lifecycle` flag on). Explains the consequences, asks for
/// the handle, then re-authenticates and calls DeleteAccount through
/// [AccountCubit] (one request per completed intent).
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  late final AccountCubit _cubit;
  final _handleController = TextEditingController();
  final _passwordController = TextEditingController();

  // Password accounts type the password right here (it feeds the same
  // re-authentication); Google and Apple accounts have none and re-confirm
  // through their provider after the handle gate.
  late final bool _usesPassword;
  late final AuthRepository _auth;

  // The account being deleted, read before anything signs it out (the auth
  // listener below can fire after the user is already gone).
  late final String? _uid;
  late final PushOptInStore _optInStore;
  late final TelemetryDeviceForget _telemetryForget;
  late final DraftsRepository _drafts;
  late final UnexpectedErrorReporter _reportUnexpected;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthBloc>().state.user;
    _uid = user?.uid;
    _auth = context.read<AuthRepository>();
    // The same choice reauthenticate() makes (Google, then Apple, then the
    // password): an account with Google or Apple linked next to a password
    // re-confirms through that provider, so no password field here.
    _usesPassword = _auth.reauthUsesPassword;
    _optInStore = context.read<PushOptInStore>();
    _telemetryForget = TelemetryForgetScope.of(context);
    _drafts = context.read<DraftsRepository>();
    _reportUnexpected = context.read<UnexpectedErrorReporter>();
    _cubit = AccountCubit(
      accountRepository: context.read<AccountRepository>(),
      authRepository: _auth,
      onUnexpectedError: context.read<UnexpectedErrorReporter>(),
    );
  }

  @override
  void dispose() {
    // Abandon a flow stuck behind a provider UI (no-op once the RPC is sent).
    _cubit.reset();
    _cubit.close();
    _handleController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// The inline field's text; an empty field (never sendable: the button is
  /// disabled) reads as "cancelled".
  Future<String?> _typedPassword() async => _passwordController.text;

  void _delete() {
    // Straight from the tap: the web re-auth popup must open inside the user
    // gesture, so nothing is awaited before the cubit starts.
    _cubit.deleteAccount(
      promptPassword: _typedPassword,
      skipReauth: !_usesPassword && _auth.canSkipDeleteReauth,
    );
  }

  void _onState(BuildContext context, AccountState state) {
    if (state.status != AccountStatus.deleted) return;
    // Show the final page first (it is reachable signed out), then sign out;
    // the session-wiring listener wipes the drift caches.
    final router = GoRouter.of(context);
    final auth = context.read<AuthBloc>();
    unawaited(
      _forgetAccount().whenComplete(() {
        router.go(AppRouter.accountDeletedPath, extra: _uid);
        // Bound to the account this screen deleted (captured when it
        // opened), never to whoever is signed in when the event lands; with
        // no uid captured it arms nothing.
        final uid = _uid;
        auth.add(
          uid != null
              ? AuthSignOutRequested(
                  reason: SessionEnd.accountDeleted,
                  uid: uid,
                )
              : const AuthSignOutRequested(arm: false),
        );
      }),
    );
  }

  /// The deleted account's "Not now" record goes with it (L-6): the
  /// device setting survives a plain sign-out on purpose, but the uid of a
  /// deleted account must not. A storage failure never blocks the final page.
  Future<void> _forgetAccount() async {
    final uid = _uid;
    if (uid == null) return;
    // Drafts first and apart from the opt-in record, so one failing never
    // keeps the other (the unsent text of a deleted account must not stay).
    try {
      await _drafts.deleteAll(uid);
    } catch (error, stack) {
      _reportUnexpected.call(error, stack);
    }
    try {
      await _optInStore.forget(uid);
    } catch (error, stack) {
      _reportUnexpected.call(error, stack);
    }
    // Consent keys, unsent crash reports and the analytics ID of this
    // device go with the account (never throws).
    await _telemetryForget.call(uid);
  }

  @override
  Widget build(BuildContext context) {
    final handle = context.select(
      (OnboardingBloc b) => b.state.profile?.handle ?? '',
    );
    final theme = Theme.of(context);
    // No handle means no profile (L-5): confirm with a word instead.
    final hasProfile = handle.isNotEmpty;
    return BlocListener<AuthBloc, AuthState>(
      // The client-side Auth user delete signs the user out; Firebase can
      // report that before the cubit emits `deleted`, and the router would
      // then leave this screen with no confirmation page.
      listenWhen: (previous, current) =>
          current.status == AuthStatus.unauthenticated &&
          _cubit.state.status == AccountStatus.working,
      listener: (context, _) {
        final router = GoRouter.of(context);
        unawaited(
          _forgetAccount().whenComplete(
            () => router.go(AppRouter.accountDeletedPath, extra: _uid),
          ),
        );
      },
      child: BlocConsumer<AccountCubit, AccountState>(
        bloc: _cubit,
        listener: _onState,
        builder: (context, state) {
          final working = state.status == AccountStatus.working;
          final confirmed = hasProfile
              ? handleMatches(_handleController.text, handle)
              : confirmWordMatches(_handleController.text);
          final passwordOk =
              !_usesPassword || _passwordController.text.isNotEmpty;
          final enabled =
              !working &&
              confirmed &&
              passwordOk &&
              state.status != AccountStatus.deleted;
          // A wrong password belongs under the password field.
          final wrongPassword =
              _usesPassword && state.authFailure is AuthInvalidCredentials;
          final phone =
              hasProfile &&
              MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
          final VoidCallback? cancel = working ? null : () => _cancel(context);
          final VoidCallback? export = working
              ? null
              : () => context.push(AppRouter.exportDataPath);
          final submit = enabled ? _delete : null;
          final confirmation = _field(
            context,
            phone: phone,
            key: const ValueKey('delete-account-handle'),
            controller: _handleController,
            label: hasProfile
                ? 'Type your handle ($handle) to confirm'
                : 'Type $deleteConfirmWord to confirm',
            enabled: !working,
            onChanged: (_) => setState(() {}),
          );
          final password = _usesPassword
              ? _field(
                  context,
                  phone: phone,
                  key: const ValueKey('delete-account-password'),
                  controller: _passwordController,
                  label: 'Enter your password to confirm',
                  enabled: !working,
                  password: true,
                  error: wrongPassword
                      ? 'Incorrect password. Try again.'
                      : null,
                  onChanged: (_) {
                    _cubit.dismissMessage();
                    setState(() {});
                  },
                  onSubmitted: enabled ? (_) => _delete() : null,
                )
              : null;
          final message = _StatusMessage(
            state: state,
            hideAuthFailure: wrongPassword,
          );
          // Premium audit P1-4: a store subscription outlives the account
          // (App Store and Google Play deletion guidance), so builds that sell
          // Plus say so before the user deletes.
          final billing = context.select<SubscriptionCubit?, bool>(
            (cubit) => cubit != null,
          );
          final retained = billing
              ? '$_retainedBase $kDeleteKeepsSubscriptionNote'
              : _retainedBase;
          if (phone) {
            return DeleteAccountPhone(
              onCancel: cancel,
              onExport: export,
              onDelete: submit,
              working: working,
              confirmation: confirmation,
              password: password,
              retained: retained,
              status:
                  !wrongPassword &&
                      (state.status == AccountStatus.failed ||
                          state.status == AccountStatus.cancelled)
                  ? message
                  : null,
            );
          }
          return AppFormPage(
            title: 'Delete account',
            leading: settingsUpButton(
              context,
              settingsUpLocation(AppRouter.deleteAccountPath),
            ),
            eyebrow: "This can't be undone".toUpperCase(),
            eyebrowColor: theme.colorScheme.error,
            headlineLead: 'Leaving DZEROTH?',
            primary: AppFormAction(
              label: 'Delete my account',
              variant: AppButtonVariant.danger,
              busy: working,
              busySemanticsLabel: 'Deleting account',
              onPressed: submit,
            ),
            secondary: AppFormAction(label: 'Cancel', onPressed: cancel),
            children: [
              const Text(
                'This is permanent and cannot be undone. We delete your '
                'profile, your posts and media, and your follows, blocks and '
                'mutes.',
              ),
              const Text(retained),
              if (hasProfile)
                AppSurface(
                  padding: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.cardSmall),
                    child: SettingsRow(
                      icon: Icons.download_outlined,
                      title: 'Download my data first',
                      onTap: export,
                    ),
                  ),
                ),
              confirmation,
              ?password,
              message,
            ],
          );
        },
      ),
    );
  }

  Widget _field(
    BuildContext context, {
    required bool phone,
    required Key key,
    required TextEditingController controller,
    required String label,
    required bool enabled,
    required ValueChanged<String> onChanged,
    bool password = false,
    String? error,
    ValueChanged<String>? onSubmitted,
  }) {
    final dark = SettingsPhoneStyle.isDark(context);
    final colors = Theme.of(context).colorScheme;
    final ink = SettingsPhoneStyle.ink(context);
    final outline = dark ? colors.outline : AppPalette.uiBorderOnLight;
    final danger = dark ? colors.error : AppPalette.danger;
    OutlineInputBorder border(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );
    final field = TextField(
      key: key,
      controller: controller,
      enabled: enabled,
      obscureText: password,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: password ? TextInputAction.done : null,
      autofillHints: password ? const [AutofillHints.password] : null,
      style: phone
          ? TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 16,
              height: 20 / 16,
              color: ink,
              letterSpacing: password ? 0 : 2,
            )
          : null,
      decoration: phone
          ? InputDecoration(
              isDense: true,
              filled: true,
              fillColor: SettingsPhoneStyle.card(context),
              constraints: const BoxConstraints(minHeight: 52),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              border: border(outline),
              enabledBorder: border(outline),
              disabledBorder: border(outline),
              focusedBorder: border(danger, width: 2),
              errorBorder: border(danger),
              focusedErrorBorder: border(danger, width: 2),
              errorText: error,
            )
          : InputDecoration(labelText: label, errorText: error),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    );
    if (!phone) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppFonts.body,
              color: ink,
              fontSize: 14,
              height: 17 / 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(label: label, child: field),
      ],
    );
  }

  /// Back to where the page was opened from; with nothing to pop (a typed
  /// URL), to Settings, or its category on the tablet layout.
  void _cancel(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        settingsLeafExitLocation(context, AppRouter.deleteAccountPath),
      );
    }
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({required this.state, this.hideAuthFailure = false});

  final AccountState state;

  /// The failure is shown inline under a field instead.
  final bool hideAuthFailure;

  @override
  Widget build(BuildContext context) {
    if (hideAuthFailure) return const SizedBox.shrink();
    final text = switch (state.status) {
      AccountStatus.cancelled =>
        'Confirmation cancelled. Nothing was changed or deleted.',
      AccountStatus.failed =>
        state.authFailure != null
            ? state.authFailure!.message
            : deleteAccountErrorMessage(
                state.error ?? const UnknownApiException(''),
              ),
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final isError = state.status == AccountStatus.failed;
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(
          color: isError ? Theme.of(context).colorScheme.error : null,
        ),
      ),
    );
  }
}
