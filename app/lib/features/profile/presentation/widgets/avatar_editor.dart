import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';

/// The profile photo on Edit profile and "Change photo" beside it, which opens
/// the picker with [onChange]; without it (media flag off) the photo stands
/// alone. A freshly chosen, not yet saved photo is shown from [previewBytes]
/// (the on-device thumbnail), never re-downloaded.
class AvatarEditor extends StatelessWidget {
  const AvatarEditor({
    super.key,
    required this.url,
    this.previewBytes,
    this.onChange,
    this.busy = false,
    this.preparing = false,
    this.name = '',
  });

  /// The display name, for the initials shown while there is no photo.
  final String name;

  /// The current (saved) avatar URL.
  final String url;

  /// The new, unsaved photo, if any.
  final Uint8List? previewBytes;

  /// Opens the photo picker; null when the photo cannot be changed.
  final VoidCallback? onChange;

  /// A photo is being prepared or saved: dim it and ignore taps.
  final bool busy;

  /// The photo is being resized: also shows a spinner over the avatar.
  final bool preparing;

  static const double radiusPhone = 36;
  static const double radiusWide = 42;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: AppSpacing.md,
      children: [
        Semantics(
          label: 'Profile photo',
          image: true,
          excludeSemantics: true,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: busy ? 0.5 : 1,
                child: AppAvatar(
                  url: url,
                  radius:
                      MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                      ? radiusPhone
                      : radiusWide,
                  bytes: previewBytes,
                  name: name,
                ),
              ),
              if (preparing) const AppSpinner(size: AppIconSize.lg),
            ],
          ),
        ),
        if (onChange != null)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                AppPillButton(
                  label: 'Change photo',
                  dzIcon: DzIcons.camera,
                  variant: AppButtonVariant.outline,
                  compact: true,
                  onPressed: busy ? null : onChange,
                ),
                Text(
                  'Shown on your plans and posts',
                  style: AppTextStyles.dzMeta(theme),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
