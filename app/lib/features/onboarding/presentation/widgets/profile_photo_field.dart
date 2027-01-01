import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../media/data/image/image_picker_service.dart';
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/processed_image.dart';
import '../bloc/onboarding_bloc.dart';
import '../bloc/onboarding_event.dart';

/// The optional photo of the first step: an open seat that takes one. The
/// photo is cut and sized on the device; nothing is sent before Continue.
class ProfilePhotoField extends StatefulWidget {
  const ProfilePhotoField({
    super.key,
    required this.photo,
    required this.enabled,
  });

  final ProcessedImage? photo;
  final bool enabled;

  @override
  State<ProfilePhotoField> createState() => _ProfilePhotoFieldState();
}

class _ProfilePhotoFieldState extends State<ProfilePhotoField> {
  static const double _size = 84;

  bool _preparing = false;

  Future<void> _choose(
    Future<Uint8List?> Function() pick,
    String pickFailed,
  ) async {
    final bloc = context.read<OnboardingBloc>();
    final processor = context.read<ImageProcessor>();
    setState(() => _preparing = true);
    var problem = pickFailed;
    try {
      final bytes = await pick();
      if (bytes == null) return;
      problem = "That file can't be used as a photo. Choose a different image.";
      final photo = await processor.process(bytes, ImagePurpose.avatar);
      if (mounted) bloc.add(OnboardingPhotoChanged(photo));
    } catch (_) {
      if (mounted) showAppSnack(context, problem);
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final picker = context.read<ImagePickerService?>();
    if (picker == null) return const SizedBox.shrink();
    final camera = context.read<CameraPhotoService?>();
    final photo = widget.photo;
    final on = widget.enabled && !_preparing;
    void library() => unawaited(
      _choose(picker.pickAvatar, "Couldn't open your photos. Try again."),
    );
    return Row(
      spacing: 16,
      children: [
        Semantics(
          button: true,
          enabled: on,
          label: photo == null ? 'Add a photo' : 'Change photo',
          excludeSemantics: true,
          onTap: on ? library : null,
          child: SizedBox.square(
            key: const ValueKey('profile-photo'),
            dimension: _size,
            child: AppInkResponse(
              onTap: on ? library : null,
              customBorder: const CircleBorder(),
              child: photo == null || _preparing
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.tealTint,
                        shape: BoxShape.circle,
                      ),
                      child: CustomPaint(
                        painter: DashedRingPainter(
                          color: colors.uiBorder,
                          stroke: 1.5,
                        ),
                        child: Center(
                          child: _preparing
                              ? const AppSpinner()
                              : DzIcon(
                                  DzIcons.camera,
                                  size: 26,
                                  color: theme.colorScheme.onSurface,
                                ),
                        ),
                      ),
                    )
                  : AppAvatar(
                      url: '',
                      name: '',
                      radius: _size / 2,
                      bytes: photo.thumbBytes,
                    ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The button beside it says it already.
              ExcludeSemantics(
                child: Text(
                  photo == null ? 'Add a photo' : 'Looking good',
                  style: AppTextStyles.dzRowTitle(theme),
                ),
              ),
              Text(
                'Optional. It helps people find you at the table.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 18,
                children: [
                  if (photo != null)
                    AppTextAction(
                      label: 'Remove',
                      tall: true,
                      muted: true,
                      onPressed: on
                          ? () => context.read<OnboardingBloc>().add(
                              const OnboardingPhotoChanged(null),
                            )
                          : null,
                    )
                  else if (camera != null)
                    AppTextAction(
                      label: 'Take one now',
                      tall: true,
                      onPressed: on
                          ? () => unawaited(
                              _choose(
                                camera.takePhoto,
                                "Couldn't open the camera. Try again.",
                              ),
                            )
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
