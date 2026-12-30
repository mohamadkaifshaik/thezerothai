import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/telemetry/telemetry_device_forget.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/format/error_message_mapper.dart';
import '../../../shared/format/view_count.dart';
import '../../../shared/widgets/primitives/inputs/app_form_page.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_icon_disc.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../auth/presentation/bloc/auth_event.dart';
import '../../auth/presentation/bloc/auth_state.dart';
import '../../auth/presentation/widgets/entry_page.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../notifications/data/push_opt_in_store.dart';
import '../../posts/data/drafts_repository.dart';
import '../../premium/domain/subscription_models.dart';
import '../../premium/presentation/bloc/subscription_cubit.dart';
import '../../settings/presentation/settings_up.dart';
import '../../settings/presentation/widgets/confirm_its_you.dart'
    show signInProviderLabel;
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../data/account_repository.dart';
import 'account_feature_flags.dart';
import 'bloc/account_cubit.dart';

const kDeleteRetainedNote =
    "What remains: mentions of you in other people's posts, "
    'and backups, which expire within 14 days.';

/// Shown on Delete account in builds that sell Plus: deleting the account does
/// not cancel a store subscription (terms section 6).
const kDeleteKeepsSubscriptionNote =
    'Deleting does not cancel a Plus subscription. Cancel it in Google Play or '
    'the App Store first.';

/// What to type to confirm when the handle is not known.
const kDeleteConfirmWord = 'DELETE';

/// Friendly text for a failed DeleteAccount (never the raw server message).
String deleteAccountErrorMessage(AppException error) {
  return switch (error) {
    ReauthRequiredException() =>
      "We couldn't confirm it's you. Please sign in again, then retry.",
    QuotaExceededException() =>
      "You've hit today's limit for this action. It resets tomorrow.",
    FeatureDisabledException() => "This feature isn't available yet.",
    // Unreachable in practice (the cubit maps every unexpected error to
    // UnknownApiException); kept so no raw server text can ever show.
    _ => commonActionErrorMessage(
      error,
      accountRestrictedMessage:
          "This account can't be changed right now. If you already asked to "
          'delete it, deletion is in progress; sign out and check back later.',
      unauthenticatedMessage:
          'Your session expired. Please sign in again, then retry.',
      emailNotVerifiedMessage: 'Please verify your email address to continue.',
      fallback: 'Something went wrong. Please try again.',
    ),
  };
}

/// True when [typed] is the caller's handle (case-insensitive, optional
/// leading "@", surrounding spaces ignored). An empty [handle] never matches.
bool handleMatches(String typed, String handle) {
  final t = typed.trim().replaceFirst(RegExp('^@'), '').toLowerCase();
  return handle.isNotEmpty && t == handle.toLowerCase();
}

/// Settings -> Delete account (`/settings/delete-account`, only reachable
/// with the `account_lifecycle` flag on). Lists what goes, asks for the handle,
/// then re-authenticates and calls DeleteAccount through [AccountCubit] (one
/// request per completed intent).
///
/// During setup (`/onboarding/delete-account`, no profile yet) it is a shorter
/// page of its own: there is only an email and a sign-in method to remove.
///
/// `AccountRestrictedView` opens it over itself for a [suspended] account.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({
    super.key,
    this.homeIndicator = 0,
    this.suspended = false,
  });

  /// The room of the device's home indicator, during setup.
  final double homeIndicator;

  /// The server refuses GetMe for a suspended account, so its profile may be
  /// unknown here. That is no account without one: the whole page shows, and
  /// [kDeleteConfirmWord] stands in for the handle.
  final bool suspended;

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

  /// Plans the person hosted; null until known (or where plans are off).
  int? _hosted;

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
    unawaited(_countPlans());
  }

  /// Only for the line that says how many go; without an answer it goes
  /// without the number.
  Future<void> _countPlans() async {
    // The server's id for the account, not the Firebase uid ([_uid]): with
    // public_ids on it answers that one with a validation error.
    final userId = context.read<OnboardingBloc>().state.myUserId;
    if (userId == null || !featureEnabledSnapshot(context, kFeatureBeacons)) {
      return;
    }
    final plans = context.read<BeaconsRepository?>();
    try {
      final hosted = (await plans?.listHosted(userId))?.hosted;
      if (mounted) setState(() => _hosted = hosted);
    } catch (_) {
      // The page works without it.
    }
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
    final profile = context.select((OnboardingBloc b) => b.state.profile);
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
        // No handle means no profile (L-5): there is little to remove. Not so
        // for a suspended account, whose profile was not answered.
        builder: (context, state) =>
            !widget.suspended && (profile == null || profile.handle.isEmpty)
            ? _duringSetup(context, state)
            : _page(context, state, profile ?? identity.Profile()),
      ),
    );
  }

  /// "Delete my account", off until [confirmed] and, for a password account,
  /// until the password is typed.
  AppFormAction _deleteAction(AccountState state, {required bool confirmed}) {
    final working = state.status == AccountStatus.working;
    return AppFormAction(
      label: 'Delete my account',
      variant: AppButtonVariant.danger,
      busy: working,
      busySemanticsLabel: 'Deleting account',
      onPressed:
          !working &&
              confirmed &&
              (!_usesPassword || _passwordController.text.isNotEmpty) &&
              state.status != AccountStatus.deleted
          ? _delete
          : null,
    );
  }

  /// A wrong password belongs under the password field.
  bool _wrongPassword(AccountState state) =>
      _usesPassword && state.authFailure is AuthInvalidCredentials;

  Widget _password(AccountState state, AppFormAction delete) => AppTextField(
    key: const ValueKey('delete-account-password'),
    label: 'Enter your password to confirm',
    controller: _passwordController,
    enabled: state.status != AccountStatus.working,
    kind: AppFieldKind.currentPassword,
    textInputAction: TextInputAction.done,
    error: _wrongPassword(state) ? 'Incorrect password. Try again.' : null,
    onChanged: (_) {
      _cubit.dismissMessage();
      setState(() {});
    },
    onSubmitted: (_) => delete.onPressed?.call(),
    gapAbove: AppSpacing.md,
  );

  Widget _page(
    BuildContext context,
    AccountState state,
    identity.Profile profile,
  ) {
    final working = state.status == AccountStatus.working;
    final handle = profile.handle;
    final confirmed = handleMatches(
      _handleController.text,
      handle.isEmpty ? kDeleteConfirmWord : handle,
    );
    final delete = _deleteAction(state, confirmed: confirmed);
    // The export's route is closed while its feature is off, and to a
    // suspended account; the page under this one offers its own.
    final export = widget.suspended || !isAccountLifecycleEnabled(context)
        ? null
        : AppFormAction(
            label: 'Download my data first',
            onPressed: working
                ? null
                : () => context.push(AppRouter.exportDataPath),
          );
    // Premium audit P1-4: a store subscription outlives the account (App
    // Store and Google Play deletion guidance), so builds that sell Plus say
    // so before the user deletes.
    final billing = context.select<SubscriptionCubit?, bool>(
      (cubit) => cubit != null,
    );
    // The store's own page, for someone who has Plus as far as this device
    // knows: an old answer still leads to the right place.
    final manages = context.select<SubscriptionCubit?, bool>(
      (cubit) =>
          cubit != null &&
          cubit.hasStoreUi &&
          switch (cubit.state.access?.tier) {
            SubscriptionTier.plus || SubscriptionTier.premium => true,
            _ => false,
          },
    );
    final posts = profile.postsCount.toInt();
    return AppFormPage(
      title: 'Delete account',
      busy: working,
      onBack: () => leaveSettingsLeaf(context, AppRouter.deleteAccountPath),
      primary: delete,
      phoneSecondary: export,
      wideSecondary: export,
      children: [
        const AppFormInset(
          top: AppSpacing.md,
          bottom: 18,
          child: _Heading(
            title: 'Leaving DZEROTH?',
            message: 'This is permanent and cannot be undone.',
          ),
        ),
        SettingsGroup(
          rows: [
            SettingsRow(
              icon: DzIcons.person,
              title: 'Your profile and handle',
              subtitle: handle.isEmpty ? null : '@$handle',
            ),
            SettingsRow(
              icon: DzIcons.document,
              title: switch (posts) {
                0 => 'Your posts and articles',
                1 => '1 post and your articles',
                _ => '${formatFullCount(posts)} posts and your articles',
              },
              subtitle: 'With their photos and replies',
            ),
            SettingsRow(
              icon: DzIcons.plans,
              title: switch (_hosted) {
                null || 0 => 'The plans you host',
                1 => '1 plan you hosted',
                final hosted => '$hosted plans you hosted',
              },
              subtitle: 'People going will be told',
            ),
            const SettingsRow(
              icon: DzIcons.mail,
              title: 'The messages you sent',
              subtitle: 'Others see "Message deleted" in their place',
            ),
          ],
        ),
        if (billing)
          AppFormInset(
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [
                const AppNote(
                  kDeleteKeepsSubscriptionNote,
                  tone: AppNoteTone.warning,
                ),
                if (manages)
                  AppPillButton(
                    label: 'Manage subscription',
                    variant: AppButtonVariant.outline,
                    onPressed: working
                        ? null
                        : () => unawaited(
                            context
                                .read<SubscriptionCubit>()
                                .manageSubscription(),
                          ),
                  ),
              ],
            ),
          ),
        AppFormInset(
          child: Text(
            kDeleteRetainedNote,
            style: SettingsRow.valueStyle(context),
          ),
        ),
        AppFormInset(
          child: AppTextField(
            key: const ValueKey('delete-account-handle'),
            label: handle.isEmpty
                ? 'Type $kDeleteConfirmWord to confirm'
                : 'Type your handle, @$handle, to confirm',
            controller: _handleController,
            enabled: !working,
            kind: AppFieldKind.verbatim,
            suffixIcon: confirmed
                ? DzIcon(DzIcons.check, color: context.appColors.accentText)
                : null,
            onChanged: (_) => setState(() {}),
            gapAbove: AppSpacing.md,
          ),
        ),
        if (_usesPassword) AppFormInset(child: _password(state, delete)),
        AppFormInset(
          top: AppSpacing.md,
          child: _StatusMessage(
            state: state,
            hideAuthFailure: _wrongPassword(state),
          ),
        ),
      ],
    );
  }

  Widget _duringSetup(BuildContext context, AccountState state) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final working = state.status == AccountStatus.working;
    final email = context.select((AuthBloc b) => b.state.user?.email ?? '');
    final methods = _auth.linkedSignInProviders.map(signInProviderLabel);
    final delete = _deleteAction(state, confirmed: true);
    final VoidCallback? leave = working ? null : () => _keepSettingUp(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading(
          title: 'Delete this account?',
          message:
              "You haven't made a profile yet, so there is little to remove. "
              "This can't be undone.",
        ),
        const SizedBox(height: 18),
        SettingsCard(
          rows: [
            if (email.isNotEmpty)
              SettingsRow(
                icon: DzIcons.mail,
                title: 'Your email',
                subtitle: email,
              ),
            SettingsRow(
              icon: DzIcons.key,
              title: 'Your sign-in method',
              subtitle: methods.isEmpty ? null : methods.join(', '),
            ),
          ],
        ),
        if (_usesPassword) _password(state, delete),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: _StatusMessage(
            state: state,
            hideAuthFailure: _wrongPassword(state),
          ),
        ),
      ],
    );
    final deletePill = AppPillButton(
      label: delete.label,
      variant: delete.variant,
      size: AppButtonSize.large,
      busy: delete.busy,
      busySemanticsLabel: delete.busySemanticsLabel,
      onPressed: delete.onPressed,
    );
    final keepPill = AppPillButton(
      label: 'Keep setting up',
      variant: AppButtonVariant.outline,
      size: AppButtonSize.large,
      onPressed: leave,
    );
    if (phone) {
      return Scaffold(
        body: SafeArea(
          child: EntryFill(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              math.max(20, widget.homeIndicator),
            ),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Transform.translate(
                      offset: const Offset(-16, 0),
                      child: AppIconButton(
                        icon: DzIcons.back,
                        tooltip: 'Back',
                        onPressed: leave,
                      ),
                    ),
                  ),
                  content,
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.sm,
                children: [deletePill, keepPill],
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AppSurface(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    content,
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(child: keepPill),
                        Expanded(child: deletePill),
                      ],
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

  /// Back to the step the page was opened from.
  void _keepSettingUp(BuildContext context) =>
      context.canPop() ? context.pop() : context.go(AppRouter.onboardingPath);
}

/// What the page is about: a red disc, the question and what it means.
class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final red = theme.colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIconDisc(
          icon: DzIcons.trash,
          size: 56,
          iconSize: 26,
          fill: context.appColors.dangerTint,
          ink: red,
        ),
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.displaySmall?.copyWith(
              fontSize: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                  ? 26
                  : 28,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(message, style: AppTextStyles.dzLead(theme)),
      ],
    );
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
