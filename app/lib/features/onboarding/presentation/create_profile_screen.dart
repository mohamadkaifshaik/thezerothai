import 'package:flutter/services.dart';

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/inputs/lower_case_text_formatter.dart';
import '../../../shared/widgets/primitives/inputs/max_runes_text_formatter.dart';
import '../../account/presentation/widgets/delete_account_link.dart';
import '../../auth/domain/auth_failure.dart' show kAuthUnknownMessage;
import '../../auth/presentation/request_sign_out.dart';
import '../../auth/presentation/widgets/verify_email_view.dart';
import '../../profile/domain/profile_extras_rules.dart'
    show kMaxDisplayNameLength;
import '../domain/handle_rules.dart';
import '../domain/onboarding_steps.dart';
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';
import 'bloc/onboarding_state.dart';
import 'widgets/handle_suggestion_chips.dart';
import 'widgets/profile_photo_field.dart';
import 'widgets/step_page.dart';

/// Shown as [OnboardingStatus.emailVerificationRequired]'s banner when the
/// server's error message is empty — kept friendly and specific to this
/// screen rather than a generic fallback (`_handleTakenMessage`-style
/// constant, see the `onboarding_bloc` file).
const _emailNotVerifiedBanner =
    "Verify your email before we can create your profile.";

/// The first step: a name, a handle and, for whoever wants one, a photo. What a
/// host will see of them fills in as they type.
class CreateProfileScreen extends StatefulWidget {
  const CreateProfileScreen({super.key});

  @override
  State<CreateProfileScreen> createState() => _CreateProfileScreenState();
}

class _CreateProfileScreenState extends State<CreateProfileScreen> {
  late final TextEditingController _handleController;
  late final TextEditingController _displayNameController;

  final _nameFocus = FocusNode();
  final _handleFocus = FocusNode();

  /// Continue was pressed with something missing: the fields say what.
  bool _tried = false;

  /// The last error that was shown.
  Object? _said;

  @override
  void initState() {
    super.initState();
    final draft = context.read<OnboardingBloc>().state;
    _handleController = TextEditingController(text: draft.handle);
    _displayNameController = TextEditingController(text: draft.displayName);
  }

  @override
  void dispose() {
    _handleController.dispose();
    _displayNameController.dispose();
    _nameFocus.dispose();
    _handleFocus.dispose();
    super.dispose();
  }

  void _changeName(String value) =>
      context.read<OnboardingBloc>().add(OnboardingDisplayNameChanged(value));

  void _changeHandle(String value) =>
      context.read<OnboardingBloc>().add(OnboardingHandleChanged(value));

  /// The handle follows the name until the person writes their own. Never in
  /// the field they are writing in.
  void _showHandle(String handle) {
    if (!_handleFocus.hasFocus && _handleController.text != handle) {
      _handleController.text = handle;
    }
  }

  static bool _noName(OnboardingState state) =>
      state.displayName.trim().isEmpty;

  void _continue(OnboardingState state) {
    if (state.canSubmit) {
      context.read<OnboardingBloc>().add(const OnboardingProfileSubmitted());
      return;
    }
    setState(() => _tried = true);
    (_noName(state) ? _nameFocus : _handleFocus).requestFocus();
  }

  void _chooseHandle(String handle) {
    _handleController.value = TextEditingValue(
      text: handle,
      selection: TextSelection.collapsed(offset: handle.length),
    );
    _changeHandle(handle);
  }

  @override
  Widget build(BuildContext context) {
    final onboardingStatus = context.select(
      (OnboardingBloc bloc) => bloc.state.status,
    );
    if (onboardingStatus == OnboardingStatus.emailVerificationRequired) {
      final message = context.select(
        (OnboardingBloc bloc) => bloc.state.error?.message,
      );
      return VerifyEmailView(
        banner: (message == null || message.isEmpty)
            ? _emailNotVerifiedBanner
            : message,
        onBack: () => context.read<OnboardingBloc>().add(
          const OnboardingEmailVerificationDismissed(),
        ),
      );
    }
    return BlocConsumer<OnboardingBloc, OnboardingState>(
      // Excludes emailVerificationRequired: that error is already shown as
      // VerifyEmailView's banner (see the early return above) rather than
      // a redundant snackbar.
      listenWhen: (previous, current) =>
          previous.handle != current.handle ||
          (current.error != null &&
              previous.error != current.error &&
              current.status != OnboardingStatus.emailVerificationRequired),
      listener: (context, state) {
        _showHandle(state.handle);
        final error = state.error;
        if (error == null || identical(error, _said)) return;
        _said = error;
        showAppSnack(
          context,
          error.message.isEmpty ? kAuthUnknownMessage : error.message,
        );
      },
      builder: _step,
    );
  }

  Widget _step(BuildContext context, OnboardingState state) {
    // The fields hold what Continue sends: locked while it is in flight
    // (onboarding audit P3).
    final editable = !state.isSubmitting;
    final preview = _Preview(
      name: state.displayName.trim(),
      handle: state.handle,
      photo: state.photo?.thumbBytes,
    );
    final desktop = MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    return StepPage(
      step: OnboardingStep.profile,
      title: "Who's coming?",
      topAction: AppTextAction(
        label: 'Sign out',
        muted: true,
        onPressed: () => unawaited(requestSignOut(context)),
      ),
      action: AppPillButton(
        label: 'Continue',
        size: AppButtonSize.large,
        busy: state.isSubmitting,
        // Off only while there is an answer to wait for.
        onPressed:
            state.isSubmitting ||
                (state.handleCheckStatus == HandleCheckStatus.checking &&
                    !_noName(state))
            ? null
            : () => _continue(state),
      ),
      aside: preview,
      below: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!desktop) ...[preview, const SizedBox(height: AppSpacing.xs)],
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: DeleteAccountLink(),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProfilePhotoField(photo: state.photo, enabled: editable),
          AppTextField(
            label: 'Your name',
            controller: _displayNameController,
            focusNode: _nameFocus,
            enabled: editable,
            hint: 'What people call you',
            error: _tried && _noName(state) ? 'Enter your name' : null,
            limit: kMaxDisplayNameLength,
            remaining: kMaxDisplayNameLength - state.displayName.runes.length,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            // Stops at the server's limit (audit P3-12).
            inputFormatters: const [
              MaxRunesTextFormatter(kMaxDisplayNameLength),
            ],
            onChanged: _changeName,
            gapAbove: AppSpacing.md,
          ),
          _handleField(context, state, editable: editable),
          // Free handles close to a taken one, or beside the one made from the
          // name. A tap fills the field and checks that handle again.
          if (state.handleSuggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            HandleSuggestionChips(
              handles: state.handleSuggestions,
              onChosen: _chooseHandle,
              enabled: editable,
            ),
          ],
        ],
      ),
    );
  }

  Widget _handleField(
    BuildContext context,
    OnboardingState state, {
    required bool editable,
  }) {
    final colors = Theme.of(context).colorScheme;
    final accent = context.appColors.accentText;
    final status = state.handleCheckStatus;
    final said = state.handleCheckMessage;
    // Half a handle is not a mistake yet: the rule stays a hint.
    final refused =
        status == HandleCheckStatus.unavailable &&
        (_tried ||
            said != kHandleFormatMessage ||
            handleHasBadCharacter(state.handle));
    return AppTextField(
      label: 'Handle',
      controller: _handleController,
      focusNode: _handleFocus,
      enabled: editable,
      prefixText: '@',
      kind: AppFieldKind.verbatim,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.newUsername],
      // Handles are stored lower case: show what will be saved.
      inputFormatters: [
        const LowerCaseTextFormatter(),
        LengthLimitingTextInputFormatter(kMaxHandleLength),
      ],
      error: _tried && state.handle.isEmpty
          ? 'Choose a handle'
          : refused
          ? (said.isEmpty ? kHandleTakenMessage : said)
          : null,
      helper: switch (status) {
        HandleCheckStatus.checking => 'Checking availability…',
        HandleCheckStatus.available =>
          'This one is free. You can change it later.',
        HandleCheckStatus.unknown => said,
        _ => kHandleFormatHint,
      },
      helperColor: status == HandleCheckStatus.available ? accent : null,
      suffixIcon: switch (status) {
        HandleCheckStatus.checking => const Padding(
          padding: EdgeInsets.all(14),
          child: AppSpinner(size: AppIconSize.sm),
        ),
        HandleCheckStatus.available => Padding(
          padding: const EdgeInsets.all(14),
          child: DzIcon(DzIcons.check, size: 20, color: accent),
        ),
        HandleCheckStatus.unavailable when refused => DzIcon(
          DzIcons.warning,
          color: colors.error,
        ),
        _ => null,
      },
      onChanged: _changeHandle,
      gapAbove: AppSpacing.md,
    );
  }
}

/// Who a host sees when this person asks to join, filled in as it is typed.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.name,
    required this.handle,
    required this.photo,
  });

  final String name;
  final String handle;
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ExcludeSemantics(
      child: Row(
        spacing: 12,
        children: [
          AppAvatar(url: '', name: name, radius: 20, bytes: photo),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: name.isEmpty ? 'Your name' : name,
                        style: AppTextStyles.dzRowTitle(theme),
                      ),
                      TextSpan(
                        text: ' @${handle.isEmpty ? 'handle' : handle}',
                        style: muted,
                      ),
                    ],
                  ),
                ),
                Text('How a host sees you', style: muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
