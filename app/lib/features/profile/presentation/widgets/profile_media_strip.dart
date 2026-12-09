import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../media/domain/video_edit.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/widgets/post/media/gif_badge.dart';
import '../../../media/domain/media_feature_flag.dart' show kMaxPostImages;
import '../../../media/domain/processed_image.dart' show kGifContentType;
import '../../../timeline/data/timeline_store.dart';
import '../../../timeline/presentation/bloc/timeline_state.dart';

/// The title of the media strip: the name of the Media tab it opens.
const kProfileMediaTitle = 'Media';

/// The most images the strip shows (two rows of three).
const kProfileMediaStripMax = 6;

/// Images per row of the strip.
const _columns = 3;

/// Gap between two tiles.
const _gap = AppSpacing.xs;

/// One image of the strip: the post it belongs to and its 0-based place in
/// that post's images.
@immutable
class ProfileMediaTile {
  const ProfileMediaTile({
    required this.postId,
    required this.index,
    required this.media,
  });

  final String postId;
  final int index;
  final common.MediaRef media;
}

/// The first [max] images of a profile's Media feed, newest post first and in
/// each post's own order. Gaps, reposts (never in that feed) and images with
/// no thumbnail (a list never falls back to the full image) are skipped.
List<ProfileMediaTile> profileMediaTiles(
  List<TimelineEntry> entries, {
  int max = kProfileMediaStripMax,
}) {
  final tiles = <ProfileMediaTile>[];
  for (final entry in entries) {
    final post = entry.postView?.post;
    if (post == null || post.kind == PostKind.POST_KIND_REPOST) continue;
    for (var i = 0; i < post.media.length && i < kMaxPostImages; i++) {
      final media = post.media[i];
      if (media.thumbUrl.isEmpty) continue;
      tiles.add(ProfileMediaTile(postId: post.postId, index: i, media: media));
      if (tiles.length >= max) return tiles;
    }
  }
  return tiles;
}

/// Band B's media strip on a profile (tablet plan section 4.1, Profile: "P:
/// profile | Media strip + You might like"): the profile's latest images
/// from its own Media tab feed, under a "Media" heading, with "See all" to
/// open that tab. Built over the page's Media feed ([state]), so it sends no
/// call of its own.
///
/// Draws nothing when there is nothing to show: no images, a failed or
/// refused feed, a protected or unavailable author. While the first page
/// loads it is [ProfileMediaStripPlaceholder].
class ProfileMediaStrip extends StatelessWidget {
  const ProfileMediaStrip({
    super.key,
    required this.state,
    required this.onOpen,
    this.onSeeAll,
  });

  final TimelineState state;

  /// Opens one image (the post's photo viewer).
  final void Function(ProfileMediaTile tile) onOpen;

  /// Opens the Media tab. Null while that tab is the one shown: See all
  /// would do nothing visible, so it is left out.
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (state.authorProtected || state.unavailable) {
      return const SizedBox.shrink();
    }
    if (state.status == TimelineStatus.loading) {
      return const ProfileMediaStripPlaceholder();
    }
    if (state.status == TimelineStatus.error) return const SizedBox.shrink();
    final tiles = profileMediaTiles(state.entries);
    if (tiles.isEmpty) return const SizedBox.shrink();
    return ContextPaneCard(
      title: kProfileMediaTitle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TileGrid(
              count: tiles.length,
              tile: (i) => ProfileMediaThumb(
                key: ValueKey(
                  'profile-media-${tiles[i].postId}-${tiles[i].index}',
                ),
                media: tiles[i].media,
                onOpen: () => onOpen(tiles[i]),
              ),
            ),
            if (onSeeAll == null)
              const SizedBox(height: AppSpacing.md - AppSpacing.xs)
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      AppSpacing.minTapTarget,
                      AppSpacing.minTapTarget,
                    ),
                  ),
                  onPressed: onSeeAll,
                  child: Semantics(
                    label: 'See all media',
                    excludeSemantics: true,
                    child: const Text('See all'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The strip while the profile or its Media feed loads: the same card and
/// grid, with blank tiles.
class ProfileMediaStripPlaceholder extends StatelessWidget {
  const ProfileMediaStripPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ContextPaneCard(
      title: kProfileMediaTitle,
      child: Padding(
        // The strip's own padding, and See all's 48 dp row kept empty, so
        // the cards below do not move when the images arrive.
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Semantics(
          label: 'Loading media',
          container: true,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TileGrid(
                count: kProfileMediaStripMax,
                tile: (_) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.minTapTarget),
            ],
          ),
        ),
      ),
    );
  }
}

/// [count] square tiles, [_columns] to a row, filling the width (reading
/// order follows the text direction).
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.count, required this.tile});

  final int count;
  final Widget Function(int index) tile;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.max(
          0.0,
          (constraints.maxWidth - _gap * (_columns - 1)) / _columns,
        );
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (var i = 0; i < count; i++)
              SizedBox.square(dimension: side, child: tile(i)),
          ],
        );
      },
    );
  }
}

/// One square thumbnail (cropped to fill), a button that opens the image.
/// Only the thumbnail is fetched; a GIF shows its still with the badge.
class ProfileMediaThumb extends StatelessWidget {
  const ProfileMediaThumb({
    super.key,
    required this.media,
    required this.onOpen,
    this.radius = AppRadius.md,
  });

  final common.MediaRef media;
  final VoidCallback onOpen;

  /// Corner radius; the phone Media grid draws square tiles (0).
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final alt = media.altText.trim();
    final gif = media.contentType == kGifContentType;
    final blank = ColoredBox(color: colors.surfaceContainerHigh);
    final sensitive = VideoLabel.warnings(media.videoLabels).isNotEmpty;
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
                placeholder: (_, _) => blank,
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
    // One node, read once: a button named for its image (no separate image
    // flag, as `post_media.dart`).
    return Semantics(
      container: true,
      button: true,
      label: sensitive
          ? 'Open sensitive video'
          : ['Open image', if (alt.isNotEmpty) alt, if (gif) 'GIF'].join(', '),
      excludeSemantics: true,
      onTap: onOpen,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(
          color: colors.surfaceContainerHigh,
          child: Stack(
            fit: StackFit.expand,
            children: [
              image,
              if (gif)
                const PositionedDirectional(
                  bottom: AppSpacing.xs,
                  end: AppSpacing.xs,
                  child: GifBadge(),
                ),
              // The ink above the image, so the focus, hover and press
              // highlights show over it.
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    hoverColor: Theme.of(context).hoverColor,
                    onTap: onOpen,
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
