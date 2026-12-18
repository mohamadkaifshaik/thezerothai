import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/inputs/lower_case_text_formatter.dart';
import '../../../shared/widgets/primitives/inputs/max_runes_text_formatter.dart';
import '../../account/presentation/widgets/delete_account_link.dart';
import '../../auth/presentation/request_sign_out.dart';
import '../../auth/domain/auth_failure.dart' show kAuthUnknownMessage;
import '../../auth/presentation/widgets/auth_page_layout.dart' show AuthFrame;
import '../../auth/presentation/widgets/verify_email_view.dart';
import '../../media/data/image/image_picker_service.dart';
import '../../profile/domain/profile_extras_rules.dart'
    show kMaxDisplayNameLength;
import '../domain/handle_rules.dart'
    show HandleCheckStatus, kHandleFormatMessage, kHandleTakenMessage;
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';
import 'bloc/onboarding_state.dart';
import 'profile_photo_step_screen.dart' show ProfilePhotoCircle;
import 'widgets/create_profile_phone_view.dart';
import 'widgets/handle_suggestion_chips.dart';

/// Shown as [OnboardingStatus.emailVerificationRequired]'s banner when the
/// server's error message is empty — kept friendly and specific to this
/// screen rather than a generic fallback (`_handleTakenMessage`-style
/// constant, see the `onboarding_bloc` file).
const _emailNotVerifiedBanner =
    "Verify your email before we can create your profile.";

class CreateProfileScreen extends StatefulWidget {
  const CreateProfileScreen({super.key});

  @override
  State<CreateProfileScreen> createState() => _CreateProfileScreenState();
}

class _CreateProfileScreenState extends State<CreateProfileScreen> {
  bool picking = false;
  Future<void> pickPhoto() async {
    final bloc = context.read<OnboardingBloc>();
    final uid = bloc.currentUid;
    setState(() => picking = true);
    try {
      final bytes = await context.read<ImagePickerService>().pickAvatar();
      if (mounted && uid == bloc.currentUid && bytes != null) {
        bloc.pendingAvatar = bytes;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open the photo picker. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  late final TextEditingController _handleController;
  late final TextEditingController _displayNameController;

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
    super.dispose();
  }

  void _changeName(String value) =>
      context.read<OnboardingBloc>().add(OnboardingDisplayNameChanged(value));

  void _changeHandle(String value) =>
      context.read<OnboardingBloc>().add(OnboardingHandleChanged(value));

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
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              // An error with no text still says something (onboarding
              // audit P3), with the copy the sign-in screens use.
              content: Text(
                error.message.isEmpty ? kAuthUnknownMessage : error.message,
              ),
            ),
          );
      },
      builder: (context, state) {
        final submit = !picking && state.canSubmit
            ? () => context.read<OnboardingBloc>().add(
                const OnboardingProfileSubmitted(),
              )
            : null;
        final suggestions =
            state.handleCheckStatus == HandleCheckStatus.unavailable
            ? state.handleSuggestions
            : const <String>[];
        if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
          return CreateProfilePhoneView(
            state: state,
            displayNameController: _displayNameController,
            handleController: _handleController,
            onNameChanged: _changeName,
            onHandleChanged: _changeHandle,
            onHandleChosen: _chooseHandle,
            suggestions: suggestions,
            onSubmit: submit,
            onSignOut: () => unawaited(requestSignOut(context)),
            onPickPhoto: context.read<ImagePickerService?>() == null
                ? null
                : pickPhoto,
            photo: context.read<OnboardingBloc>().pendingAvatar,
            pickingPhoto: picking,
          );
        }
        final colors = Theme.of(context).colorScheme;
        final signOut = TextButton(
          onPressed: () => unawaited(requestSignOut(context)),
          child: const Text('Sign out'),
        );
        return AuthFrame(
          eyebrow: 'Welcome to Dzeroth',
          headline: 'Create your ',
          accent: 'profile',
          heroEyebrow: 'Good things start with a plan',
          heroHeadline: 'Pick a handle.\nSay ',
          heroAccent: 'hello',
          actions: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppPillButton(
                label: 'Continue',
                size: AppButtonSize.large,
                busy: state.isSubmitting,
                onPressed: submit,
              ),
              const SizedBox(height: AppSpacing.sm),
              const DeleteAccountLink(),
            ],
          ),
          wideFooter: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Center(child: signOut),
          ),
          children: [
            // The phone's inline photo choice, on tablet and desktop too
            // (audit P3-14).
            if (context.read<ImagePickerService?>() != null)
              _WidePhotoRow(
                photo: context.read<OnboardingBloc>().pendingAvatar,
                busy: picking || state.isSubmitting,
                onPick: pickPhoto,
              ),
            TextField(
              controller: _displayNameController,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              textCapitalization: TextCapitalization.words,
              // Stops at the server's limit (audit P3-12).
              inputFormatters: const [
                MaxRunesTextFormatter(kMaxDisplayNameLength),
              ],
              // Both fields hold what Continue sends: locked while it is in
              // flight (onboarding audit P3).
              enabled: !state.isSubmitting,
              decoration: const InputDecoration(
                labelText: 'Display name',
                hintText: 'Your name',
              ),
              onChanged: _changeName,
            ),
            TextField(
              controller: _handleController,
              enabled: !state.isSubmitting,
              textInputAction: TextInputAction.done,
              // A handle is not prose (as on Change handle).
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.newUsername],
              // Handles are stored lower case: show what will be saved.
              inputFormatters: const [LowerCaseTextFormatter()],
              onSubmitted: (_) => submit?.call(),
              decoration: InputDecoration(
                labelText: 'Handle',
                prefixText: '@',
                helperText: state.handleCheckMessage.isEmpty
                    ? kHandleFormatMessage
                    : state.handleCheckMessage,
                helperMaxLines: 2,
                // The format rule is two lines on the desktop column; one
                // line cut it off mid-word ("unde...").
                errorMaxLines: 2,
                errorText:
                    state.handleCheckStatus == HandleCheckStatus.unavailable
                    ? (state.handleCheckMessage.isEmpty
                          ? kHandleTakenMessage
                          : state.handleCheckMessage)
                    : null,
                suffixIcon: switch (state.handleCheckStatus) {
                  HandleCheckStatus.checking => const Padding(
                    padding: EdgeInsets.all(AppSpacing.sm + AppSpacing.xs),
                    child: SizedBox(
                      width: AppIconSize.sm,
                      height: AppIconSize.sm,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  HandleCheckStatus.available => Icon(
                    Icons.check_circle,
                    color: colors.primary,
                  ),
                  HandleCheckStatus.unavailable => Icon(
                    Icons.error,
                    color: colors.error,
                  ),
                  HandleCheckStatus.unknown => const Icon(Icons.help_outline),
                  HandleCheckStatus.idle => null,
                },
              ),
              onChanged: _changeHandle,
            ),
            // After a TAKEN answer: free handles close to it. A tap fills
            // the field and checks that handle again.
            HandleSuggestionChips(
              handles: suggestions,
              onChosen: _chooseHandle,
              enabled: !state.isSubmitting,
            ),
          ],
        );
      },
    );
  }
}

/// "Add a photo" beside the photo circle, as on the phone layout.
class _WidePhotoRow extends StatelessWidget {
  const _WidePhotoRow({
    required this.photo,
    required this.busy,
    required this.onPick,
  });

  final Uint8List? photo;
  final bool busy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: AppSpacing.md,
      children: [
        ProfilePhotoCircle(preview: photo, busy: busy, onTap: onPick),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                photo == null ? 'Add a photo' : 'Change photo',
                style: theme.textTheme.titleSmall,
              ),
              Text(
                'Faces help people trust a plan.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
