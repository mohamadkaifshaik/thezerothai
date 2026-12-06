import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/widgets/post/gif_badge.dart';
import '../../../../shared/widgets/post/post_views_stat.dart';
import '../../../media/domain/processed_image.dart' show kGifContentType;
import '../../../media/domain/video_edit.dart';
import '../../domain/explore_media.dart';
import '../bloc/explore_feed_state.dart';

/// The share of a tile's height the count's scrim covers, from the bottom.
const kExploreTileScrimShare = 0.4;

/// Whether the picture of [entry] carries a content warning (a labelled
/// video): the tile and the long-press preview show a placeholder for it and
/// never fetch its picture.
bool exploreEntryIsSensitive(ExploreFeedEntry entry) =>
    VideoLabel.warnings(entry.tile.media.videoLabels).isNotEmpty;

/// One tile of the Explore grid: the post's thumbnail, square-cornered, as a
/// button named for its author that calls [onOpen] (and [onLongPress] on a
/// long press).
///
/// Bottom-left it shows the view count ([shownViewCount]: nothing while views
/// are hidden) on a soft scrim, so white stays readable on a bright picture.
/// Without a count a video shows a play glyph; a GIF always shows its badge
/// (bottom-right, opposite the count). A sensitive
/// video is a placeholder; its picture is never fetched.
class ExploreFeedTile extends StatelessWidget {
  const ExploreFeedTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onLongPress,
  });

  final ExploreFeedEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final media = entry.tile.media;
    final video = entry.tile.kind == ExploreMediaKind.video;
    final gif = media.contentType == kGifContentType;
    final sensitive = exploreEntryIsSensitive(entry);
    final count = shownViewCount(context, entry.post.post);
    final image = sensitive
        ? const Center(child: Icon(Icons.visibility_off_outlined))
        : LayoutBuilder(
            builder: (context, constraints) {
              final px =
                  (constraints.maxWidth *
                          MediaQuery.devicePixelRatioOf(context))
                      .ceil();
              return CachedNetworkImage(
                imageUrl: media.thumbUrl,
                cacheKey: stableMediaCacheKey(media.thumbUrl),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                memCacheWidth: px > 0 ? px : null,
                placeholder: (_, _) =>
                    ColoredBox(color: colors.surfaceContainerHigh),
                errorWidget: (_, _, _) => ColoredBox(
                  color: colors.surfaceContainerHigh,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              );
            },
          );
    return Semantics(
      container: true,
      button: true,
      label: _label(video),
      excludeSemantics: true,
      onTap: onOpen,
      onLongPress: onLongPress,
      child: ColoredBox(
        color: colors.surfaceContainerHigh,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            if (count != null) _CountOverlay(count: count),
            // The play glyph stands in for a count; the GIF mark does not.
            if (video && count == null)
              const Center(
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: AppPalette.photoScrim,
                  child: Icon(
                    Icons.play_arrow,
                    color: AppColors.onPhotoBackground,
                  ),
                ),
              ),
            if (gif)
              const PositionedDirectional(
                bottom: AppSpacing.xs,
                end: AppSpacing.xs,
                child: GifBadge(),
              ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                // A long press has its own single tick (the preview's); the
                // ink's would add a second, stronger one on Android.
                child: InkWell(
                  enableFeedback: false,
                  onTap: () {
                    unawaited(Feedback.forTap(context));
                    onOpen();
                  },
                  onLongPress: onLongPress,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Open video by Ada": the author's display name, else their handle, else
  /// no "by" clause.
  String _label(bool video) {
    final kind = video ? 'Open video' : 'Open image';
    final author = entry.post.post.author;
    final display = author.displayName.trim();
    final name = display.isNotEmpty ? display : author.handle.trim();
    return name.isEmpty ? kind : '$kind by $name';
  }
}

/// The count, bottom-left, over a scrim that fades in from the tile's bottom.
class _CountOverlay extends StatelessWidget {
  const _CountOverlay({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: kExploreTileScrimShare,
        widthFactor: 1,
        child: DecoratedBox(
          key: const ValueKey('explore-tile-scrim'),
          decoration: const BoxDecoration(
            gradient: AppGradients.photoScrimBottom,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Align(
              alignment: AlignmentDirectional.bottomStart,
              child: PostViewsStat(
                count: count,
                icon: Icons.visibility_outlined,
                color: AppColors.onPhotoBackground,
                iconSize: 16,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
