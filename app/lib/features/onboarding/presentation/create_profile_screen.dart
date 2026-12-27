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
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../account/presentation/widgets/delete_account_link.dart';
import '../../auth/domain/auth_failure.dart' show kAuthUnknownMessage;
import '../../auth/presentation/request_sign_out.dart';
import '../../auth/presentation/widgets/verify_email_view.dart';
import '../../profile/domain/profile_extras_rules.dart'
    show kMaxBioLength, kMaxDisplayNameLength;
import '../domain/handle_rules.dart';
import '../domain/onboarding_steps.dart';
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';
import 'bloc/onboarding_state.dart';
import 'widgets/handle_suggestion_chips.dart';
import 'widgets/step_page.dart';

/// Shown as [OnboardingStatus.emailVerificationRequired]'s banner when the
/// server's error message is empty — kept friendly and specific to this
/// screen rather than a generic fallback (`_handleTakenMessage`-style
/// constant, see the `onboarding_bloc` file).
const _emailNotVerifiedBanner =
    "Verify your email before we can create your profile.";

/// The first step: a name, a handle and, for whoever wants one, a bio. On a
/// desktop the profile they make stands beside it.
class CreateProfileScreen extends StatefulWidget {
  const CreateProfileScreen({super.key});

  @override
  State<CreateProfileScreen> createState() => _CreateProfileScreenState();
}

class _CreateProfileScreenState extends State<CreateProfileScreen> {
  late final TextEditingController _handleController;
  late final TextEditingController _displayNameController;
  late final TextEditingController _bioController;

  @override
  void initState() {
    super.initState();
    final draft = context.read<OnboardingBloc>().state;
    _handleController = TextEditingController(text: draft.handle);
    _displayNameController = TextEditingController(text: draft.displayName);
    _bioController = TextEditingController(text: draft.bio);
  }

  @override
  void dispose() {
    _handleController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _changeName(String value) =>
      context.read<OnboardingBloc>().add(OnboardingDisplayNameChanged(value));

  void _changeHandle(String value) =>
      context.read<OnboardingBloc>().add(OnboardingHandleChanged(value));

  void _changeBio(String value) =>
      context.read<OnboardingBloc>().add(OnboardingBioChanged(value));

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
          current.error != null &&
          previous.error != current.error &&
          current.status != OnboardingStatus.emailVerificationRequired,
      listener: (context, state) {
        final error = state.error;
        if (error == null) return;
        showAppSnack(
          context,
          error.message.isEmpty ? kAuthUnknownMessage : error.message,
        );
      },
      builder: _step,
    );
  }

  Widget _step(BuildContext context, OnboardingState state) {
    final submit = state.canSubmit
        ? () => context.read<OnboardingBloc>().add(
            const OnboardingProfileSubmitted(),
          )
        : null;
    // The fields hold what Continue sends: locked while it is in flight
    // (onboarding audit P3).
    final editable = !state.isSubmitting;
    return StepPage(
      step: OnboardingStep.profile,
      title: 'Create your profile',
      message: 'This is how people nearby will know you.',
      topAction: AppTextAction(
        label: 'Sign out',
        muted: true,
        onPressed: () => unawaited(requestSignOut(context)),
      ),
      action: AppPillButton(
        label: 'Continue',
        size: AppButtonSize.large,
        busy: state.isSubmitting,
        onPressed: submit,
      ),
      after: const Padding(
        padding: EdgeInsets.only(top: AppSpacing.sm),
        child: Center(child: DeleteAccountLink()),
      ),
      aside: _Preview(
        name: state.displayName.trim(),
        handle: state.handle,
        bio: state.bio.trim(),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Display name',
            controller: _displayNameController,
            enabled: editable,
            hint: 'Your name',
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
          // After a TAKEN answer: free handles close to it. A tap fills the
          // field and checks that handle again.
          if (state.handleCheckStatus == HandleCheckStatus.unavailable &&
              state.handleSuggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            HandleSuggestionChips(
              handles: state.handleSuggestions,
              onChosen: _chooseHandle,
              enabled: editable,
            ),
          ],
          AppTextField(
            label: 'Bio',
            controller: _bioController,
            enabled: editable,
            helper: 'Optional',
            limit: kMaxBioLength,
            remaining: kMaxBioLength - state.bio.runes.length,
            minLines: 3,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: const [MaxRunesTextFormatter(kMaxBioLength)],
            onChanged: _changeBio,
            gapAbove: AppSpacing.md,
          ),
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
        (said != kHandleFormatMessage || handleHasBadCharacter(state.handle));
    return AppTextField(
      label: 'Handle',
      controller: _handleController,
      enabled: editable,
      prefixText: '@',
      kind: AppFieldKind.verbatim,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.newUsername],
      // Handles are stored lower case: show what will be saved.
      inputFormatters: [
        const LowerCaseTextFormatter(),
        LengthLimitingTextInputFormatter(kMaxHandleLength),
      ],
      error: refused ? (said.isEmpty ? kHandleTakenMessage : said) : null,
      helper: switch (status) {
        HandleCheckStatus.checking => 'Checking availability…',
        HandleCheckStatus.available => 'Handle is available',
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

/// The profile as others will see it, filled in as it is typed.
class _Preview extends StatelessWidget {
  const _Preview({required this.name, required this.handle, required this.bio});

  final String name;
  final String handle;
  final String bio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How others will see you',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          AppSurface(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(url: '', name: name, radius: 42),
                const SizedBox(height: AppSpacing.smd),
                Text(
                  name.isEmpty ? 'Your name' : name,
                  style: theme.textTheme.headlineMedium,
                ),
                Text('@${handle.isEmpty ? 'handle' : handle}', style: muted),
                if (bio.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(bio, style: AppTextStyles.dzBody(theme)),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: AppSpacing.md,
                  children: [
                    for (final what in const ['plans', 'followers'])
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '0',
                              style: TextStyle(
                                fontWeight: AppTypeTokens.weightUi,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            TextSpan(text: ' $what'),
                          ],
                        ),
                        style: muted,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
