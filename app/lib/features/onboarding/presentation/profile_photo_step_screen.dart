import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../media/data/image/image_picker_service.dart';
import '../../media/data/upload/media_repository.dart';
import '../../media/data/upload/media_uploader.dart';
import '../../media/domain/image_processor.dart';
import '../../media/domain/media_feature_flag.dart';
import '../../profile/presentation/bloc/edit_profile_cubit.dart';
import '../../profile/presentation/profile_edit_error_messages.dart';
import '../data/identity_repository.dart';
import '../domain/onboarding_steps.dart';
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';
import 'widgets/step_page.dart';

/// Right after this session's CreateProfile, with `media` on: an optional,
/// skippable "Put a face to the plan" step. It reuses [EditProfileCubit]'s avatar path (pick, resize on the
/// device, upload, UpdateProfile with the media id), so the gating and the
/// error copy are Edit profile's. Skip stores nothing.
class ProfilePhotoStepScreen extends StatelessWidget {
  const ProfilePhotoStepScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.read<OnboardingBloc>().state.profile;
    final mediaEnabled = featureEnabledSnapshot(context, kFeatureMedia);
    if (profile == null || !mediaEnabled) {
      // The router keeps this page for a media-on, profiled caller only.
      return const _LeaveOnBuild();
    }
    return BlocProvider<EditProfileCubit>(
      create: (context) {
        return EditProfileCubit(
          identityRepository: context.read<IdentityRepository>(),
          initial: profile,
          onUnexpectedError: context.read<UnexpectedErrorReporter>(),
          picker: context.read<ImagePickerService>(),
          processor: context.read<ImageProcessor>(),
          uploader: MediaUploader(
            repository: context.read<MediaRepository>(),
            onUnexpectedError: context.read<UnexpectedErrorReporter>(),
          ),
        );
      },
      child: const _PhotoStepView(),
    );
  }
}

/// Finishes the step as soon as it is built (media went off, or no profile).
class _LeaveOnBuild extends StatefulWidget {
  const _LeaveOnBuild();

  @override
  State<_LeaveOnBuild> createState() => _LeaveOnBuildState();
}

class _LeaveOnBuildState extends State<_LeaveOnBuild> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) {
        context.read<OnboardingBloc>().add(const OnboardingPhotoStepFinished());
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _PhotoStepView extends StatelessWidget {
  const _PhotoStepView();

  void _finish(BuildContext context) =>
      context.read<OnboardingBloc>().add(const OnboardingPhotoStepFinished());

  void _onState(BuildContext context, EditProfileState state) {
    final saved = state.saved;
    if (state.status == EditProfileStatus.saved && saved != null) {
      final bloc = context.read<OnboardingBloc>();
      bloc.add(OnboardingProfileUpdated(saved));
      bloc.add(const OnboardingPhotoStepFinished());
      return;
    }
    final message = editProfileErrorMessage(state);
    if (message == null) return;
    showAppSnack(context, message);
    context.read<EditProfileCubit>().errorShown();
  }

  Future<void> _takePhoto(BuildContext context) async {
    final cubit = context.read<EditProfileCubit>();
    try {
      final bytes = await context.read<CameraPhotoService?>()?.takePhoto();
      if (bytes != null && !cubit.isClosed) {
        await cubit.pickAvatar(initialBytes: bytes);
      }
    } catch (_) {
      if (context.mounted) {
        showAppSnack(context, 'Could not open the camera. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EditProfileCubit>();
    final bloc = context.read<OnboardingBloc>().state;
    final name = bloc.profile?.displayName ?? '';
    final camera = context.read<CameraPhotoService?>() != null;
    return BlocConsumer<EditProfileCubit, EditProfileState>(
      listener: _onState,
      builder: (context, state) {
        final chosen = state.avatarPreview != null;
        final busy = state.isSaving || state.isPreparingAvatar;
        void pick() => unawaited(cubit.pickAvatar());
        return StepPage(
          step: OnboardingStep.photo,
          enabledFeatures: bloc.enabledFeatures,
          title: 'Put a face to the plan',
          message: 'A friendly photo helps people nearby say hello.',
          topAction: AppTextAction(
            label: 'Skip',
            onPressed: state.isSaving ? null : () => _finish(context),
          ),
          action: AppPillButton(
            label: 'Save photo',
            size: AppButtonSize.large,
            busy: busy,
            onPressed: chosen && cubit.canSave
                ? () => unawaited(cubit.save())
                : null,
          ),
          body: Column(
            spacing: 24,
            children: [
              ProfilePhotoCircle(
                name: name,
                preview: state.avatarPreview,
                busy: busy,
                onTap: pick,
              ),
              _FirstSeat(name: name, photo: state.avatarPreview),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (camera)
                    AppPillButton(
                      label: 'Take a photo',
                      icon: DzIcons.camera,
                      variant: AppButtonVariant.outline,
                      onPressed: busy
                          ? null
                          : () => unawaited(_takePhoto(context)),
                    ),
                  AppPillButton(
                    label: camera
                        ? 'Library'
                        : chosen
                        ? 'Choose another photo'
                        : 'Choose a photo',
                    icon: DzIcons.image,
                    variant: AppButtonVariant.outline,
                    onPressed: busy ? null : pick,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Where the photo will be seen: in the first seat of the next plan.
class _FirstSeat extends StatelessWidget {
  const _FirstSeat({required this.name, required this.photo});

  final String name;
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: AppSurface(
        child: Row(
          spacing: 12,
          children: [
            Row(
              spacing: 5,
              children: [
                AppAvatar(url: '', name: name, radius: 15, bytes: photo),
                const AppSeats(total: 4, taken: 2, size: 30),
              ],
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your next plan', style: theme.textTheme.titleSmall),
                  Text(
                    'You take the first seat',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The photo, large, with a camera on it; before there is one, the account's
/// initials. One tap target: it opens the library.
class ProfilePhotoCircle extends StatelessWidget {
  const ProfilePhotoCircle({
    super.key,
    required this.name,
    required this.preview,
    required this.busy,
    required this.onTap,
  });

  final String name;
  final Uint8List? preview;
  final bool busy;
  final VoidCallback onTap;

  /// Its side on a phone and in the card.
  static double sizeOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile ? 168 : 132;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      button: true,
      enabled: !busy,
      label: preview == null ? 'Add a photo' : 'Change photo',
      excludeSemantics: true,
      onTap: busy ? null : onTap,
      child: SizedBox.square(
        dimension: sizeOf(context),
        child: AppInkResponse(
          key: const ValueKey('photo-step-circle'),
          onTap: busy ? null : onTap,
          customBorder: const CircleBorder(),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: busy ? 0.5 : 1,
                child: AppAvatar(
                  url: '',
                  name: name,
                  radius: sizeOf(context) / 2,
                  bytes: preview,
                ),
              ),
              if (busy) const AppSpinner(size: AppIconSize.lg),
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: dark ? AppPalette.pearl : AppPalette.navy,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.surface,
                      width: 4,
                    ),
                  ),
                  child: DzIcon(
                    DzIcons.camera,
                    size: 21,
                    color: dark ? AppPalette.navy : AppPalette.pearl,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
