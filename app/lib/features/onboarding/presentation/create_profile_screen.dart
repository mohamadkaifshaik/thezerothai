import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/app_pill_button.dart';
import '../../account/presentation/widgets/delete_account_link.dart';
import '../../auth/presentation/request_sign_out.dart';
import '../../auth/presentation/widgets/auth_page_layout.dart' show AuthFrame;
import '../../auth/presentation/widgets/verify_email_view.dart';
import '../../media/data/image_picker_service.dart';
import 'profile_photo_step_screen.dart' show ProfilePhotoCircle;
import '../domain/handle_rules.dart' show HandleCheckStatus;
import 'bloc/onboarding_bloc.dart';
import 'widgets/handle_suggestion_chips.dart';
import 'bloc/onboarding_event.dart';
import 'bloc/onboarding_state.dart';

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
          ..showSnackBar(SnackBar(content: Text(error.message)));
      },
      builder: (context, state) {
        final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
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
          phoneHeader: Row(
            children: [
              for (var step = 0; step < 3; step++)
                Expanded(
                  child: Container(
                    height: 5,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: step == 0 ? colors.primary : colors.outlineVariant,
                    ),
                  ),
                ),
              const Text('1 of 3'),
            ],
          ),

          actions: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppPillButton(
                label: 'Continue',
                variant: phone
                    ? AppButtonVariant.navy
                    : AppButtonVariant.primary,
                size: AppButtonSize.large,
                busy: state.isSubmitting,
                onPressed: !picking && state.canSubmit
                    ? () => context.read<OnboardingBloc>().add(
                        const OnboardingProfileSubmitted(),
                      )
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (phone) signOut,
              const DeleteAccountLink(),
            ],
          ),
          wideFooter: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Center(child: signOut),
          ),
          children: [
            if (phone)
              Text(
                'Pick a handle. Say who you are. You can change both later.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            if (phone && context.read<ImagePickerService?>() != null)
              Row(
                children: [
                  ProfilePhotoCircle(
                    preview: context.read<OnboardingBloc>().pendingAvatar,
                    busy: picking || state.isSubmitting,
                    onTap: pickPhoto,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add a photo',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const Text('Faces help people trust a plan.'),
                      ],
                    ),
                  ),
                ],
              ),
            TextField(
              controller: _displayNameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Display name',
                hintText: 'Your name',
              ),
              onChanged: (value) => context.read<OnboardingBloc>().add(
                OnboardingDisplayNameChanged(value),
              ),
            ),
            TextField(
              controller: _handleController,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Handle',
                prefixText: '@',
                helperText: state.handleCheckMessage.isEmpty
                    ? '3-20 characters: lowercase letters, numbers, underscore.'
                    : state.handleCheckMessage,
                helperMaxLines: 2,
                errorText:
                    state.handleCheckStatus == HandleCheckStatus.unavailable
                    ? (state.handleCheckMessage.isEmpty
                          ? 'That handle is taken.'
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
              onChanged: (value) => context.read<OnboardingBloc>().add(
                OnboardingHandleChanged(value),
              ),
            ),
            // After a TAKEN answer: free handles close to it. A tap fills
            // the field and checks that handle again.
            HandleSuggestionChips(
              handles: state.handleCheckStatus == HandleCheckStatus.unavailable
                  ? state.handleSuggestions
                  : const [],
              onChosen: (handle) {
                _handleController.value = TextEditingValue(
                  text: handle,
                  selection: TextSelection.collapsed(offset: handle.length),
                );
                context.read<OnboardingBloc>().add(
                  OnboardingHandleChanged(handle),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
