import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../bloc/create_community_cubit.dart';
import 'community_avatar.dart';

/// The Edit community form's avatar control: the picture as it will be saved
/// (a just-picked photo, the stored avatar, or the default tile once removed
/// or when there is none), "Choose photo" / "Change photo", and "Remove" while
/// there is a picture to remove. Nothing is sent until Save.
class CommunityAvatarEditor extends StatelessWidget {
  const CommunityAvatarEditor({
    super.key,
    required this.url,
    required this.state,
    required this.onPick,
    required this.onRemove,
  });

  /// The stored avatar ("" for none).
  final String url;
  final CreateCommunityState state;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  static const double size = 84;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = state.avatarPreview;
    final shownUrl = state.avatarRemoved ? '' : url;
    final hasPicture = preview != null || shownUrl.isNotEmpty;
    final locked = state.busy || state.preparingAvatar;
    return Row(
      children: [
        SizedBox.square(
          dimension: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CommunityAvatar(
                key: const ValueKey('community-avatar-editor-image'),
                url: shownUrl,
                bytes: preview,
                size: size,
              ),
              if (state.preparingAvatar)
                const Center(
                  child: AppSpinner(
                    size: AppIconSize.lg,
                    semanticsLabel: 'Preparing photo',
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppPillButton(
                    label: hasPicture ? 'Change photo' : 'Choose photo',
                    icon: DzIcons.image,
                    variant: AppButtonVariant.outline,
                    compact: true,
                    onPressed: locked ? null : onPick,
                  ),
                  if (hasPicture)
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.minTapTarget,
                      ),
                      child: AppPillButton(
                        label: 'Remove',
                        variant: AppButtonVariant.text,
                        onPressed: locked ? null : onRemove,
                      ),
                    ),
                ],
              ),
              Text(
                'The drawing on the page follows the category.',
                style: theme.textTheme.bodySmall?.copyWith(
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
