import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../bloc/timeline_state.dart';

/// The "Show N new posts" button a feed shows instead of inserting posts above what
/// the user is reading (section 7). Tap to show them. Up to three small author
/// avatars (overlapping) lead it.
///
/// Semantics: one button, "Show new posts" (the count is its value); a polite
/// live region, so a screen reader announces it once, when it appears.
class NewPostsPill extends StatelessWidget {
  const NewPostsPill({
    super.key,
    required this.count,
    required this.onTap,
    this.authors = const [],
  });

  final int count;
  final VoidCallback onTap;
  final List<NewPostAuthor> authors;

  static const double _avatarRadius = 12;
  static const double _avatarStep = 18;
  static const double _ring = 2;

  @override
  Widget build(BuildContext context) {
    final label = count == 1 ? '1 new post' : '$count new posts';
    final shown = authors.take(kNewPostAvatarCount).toList();
    final theme = Theme.of(context);
    final colors = context.appColors;
    const shape = StadiumBorder();
    return Semantics(
      button: true,
      liveRegion: true,
      label: 'Show new posts',
      value: label,
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: const ShapeDecoration(
          shape: shape,
          shadows: AppShadows.softRaised,
        ),
        child: Material(
          color: colors.tealTint,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: shown.isEmpty ? AppSpacing.md : 10,
                  end: AppSpacing.md,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    if (shown.isNotEmpty) _faces(shown, colors.tealTint),
                    Text(
                      'Show $label',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.accentText,
                        fontWeight: FontWeight.w700,
                      ),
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

  /// The authors' avatars, each over the one before with a ring of the
  /// button's colour.
  Widget _faces(List<NewPostAuthor> shown, Color ring) {
    const face = 2 * (_avatarRadius + _ring);
    return SizedBox(
      key: const ValueKey('new-posts-avatars'),
      width: face + _avatarStep * (shown.length - 1),
      height: face,
      child: Stack(
        children: [
          for (final (i, author) in shown.indexed)
            Positioned(
              left: _avatarStep * i,
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
                child: Padding(
                  padding: const EdgeInsets.all(_ring),
                  child: AppAvatar(
                    url: author.avatarUrl,
                    name: author.name,
                    radius: _avatarRadius,
                    maxDecodePx: 64,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
