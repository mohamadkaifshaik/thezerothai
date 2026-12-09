import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';

/// The profile photo on Edit profile. With [onChange] it is a tap target
/// (48dp minimum, camera badge) that opens the picker; without it (media
/// flag off) it is a plain avatar. A freshly chosen, not yet saved photo is
/// shown from [previewBytes] (the on-device thumbnail), never re-downloaded.
class AvatarEditor extends StatelessWidget {
  const AvatarEditor({
    super.key,
    required this.url,
    this.previewBytes,
    this.onChange,
    this.busy = false,
    this.preparing = false,
    this.phoneArtboard = false,
  });

  /// The current (saved) avatar URL; empty shows the layout's fallback.
  final String url;

  /// The new, unsaved photo, if any.
  final Uint8List? previewBytes;

  /// Opens the photo picker; null makes the avatar read-only.
  final VoidCallback? onChange;

  /// A photo is being prepared or saved: dim it and ignore taps.
  final bool busy;

  /// The photo is being resized: also shows a spinner over the avatar.
  final bool preparing;
  final bool phoneArtboard;

  static const double radius = AppSpacing.xl + AppSpacing.sm;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final canvas = Theme.of(context).brightness == Brightness.light
        ? AppThread.canvas
        : Theme.of(context).scaffoldBackgroundColor;
    final avatar = phoneArtboard && url.isEmpty && previewBytes == null
        ? const CircleAvatar(
            radius: 40,
            backgroundColor: AppPalette.navyDeep,
            child: Text(
              'D0',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                color: AppPalette.white,
              ),
            ),
          )
        : AppAvatar(
            url: url,
            radius: phoneArtboard ? 40 : radius,
            bytes: previewBytes,
          );
    final photo = Opacity(opacity: busy ? 0.5 : 1, child: avatar);
    final editable = onChange != null;
    final size = radius * 2;

    return Semantics(
      label: editable ? 'Change profile photo' : 'Profile photo',
      button: editable,
      image: !editable,
      enabled: editable ? !busy : null,
      excludeSemantics: true,
      onTap: editable && !busy ? onChange : null,
      child: SizedBox.square(
        dimension: phoneArtboard ? 88 : size + AppSpacing.sm,
        child: InkResponse(
          onTap: editable && !busy ? onChange : null,
          radius: radius,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (phoneArtboard)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: canvas,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: photo,
                  ),
                )
              else
                photo,
              if (preparing)
                const SizedBox.square(
                  dimension: AppIconSize.lg,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              if (editable)
                PositionedDirectional(
                  end: phoneArtboard ? 2 : 0,
                  bottom: phoneArtboard ? 2 : 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: phoneArtboard
                          ? AppPalette.tealElectric
                          : colors.surfaceContainerHigh,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: phoneArtboard ? canvas : colors.outlineVariant,
                        width: phoneArtboard ? 3 : 1,
                      ),
                    ),
                    child: phoneArtboard
                        ? const SizedBox.square(
                            dimension: 38,
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: 15,
                              color: AppPalette.navy,
                            ),
                          )
                        : const Padding(
                            padding: EdgeInsets.all(AppSpacing.xs),
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: AppIconSize.md,
                            ),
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
