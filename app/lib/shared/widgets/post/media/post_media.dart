import 'package:cached_network_image/cached_network_image.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../media/media_cache_key.dart';
import '../../../media/media_link.dart';
import '../../../../features/posts/data/posts_repository.dart';
import '../../../../features/posts/domain/content_label.dart';
import '../card/post_content_label_badge.dart';
import '../../../../features/media/domain/media_feature_flag.dart'
    show kMaxPostImages;
import '../../../../features/media/domain/image_processor.dart'
    show kPostThumbEdge;
import '../../../../features/media/domain/unusual_aspect.dart';
import '../../../../features/media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;
import '../../../../features/settings/presentation/bloc/data_usage_cubit.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import 'alt_text_chip.dart';
import 'feed_autoplay.dart';
import 'gif_badge.dart';
import 'post_video.dart';
import 'post_media_navigation.dart';

part 'post_community_gallery.dart';

/// A post's attached images (0-20), X style, at the full body width (the card
/// does not indent them to the text column).
///
/// - One image: full column width at its own aspect ratio, uncropped. Only the
///   extremes are clamped: 9:16 is the tallest and 3:1 the widest frame, and
///   a picture beyond them is center-cropped. With no stored size the frame is
///   4:5 ([AppSize.postMediaDefaultAspect]). On tablet and desktop the frame is
///   at most [AppSize.postMediaMaxSingleHeight] tall; its width shrinks to keep
///   the ratio.
/// - Several: a horizontal row of tiles that all share one height
///   ([rowHeight]); each tile keeps its own aspect (width = height x aspect,
///   uncropped, even for a very narrow strip),
///   so widths differ. The row scrolls; a caller that lays this widget out
///   across the whole card passes [insetStart] and [insetEnd] (the card's
///   padding) so the scroll viewport reaches the card's edges while the first
///   tile lines up with the body text.
///
/// Pictures use `BoxFit.cover`, centered (a plain fit except at the clamped
/// extremes): no letterbox, no blurred background. The frame comes from the
/// stored `width`/`height` alone (4:5 when unknown), so it has its final size before any image loads. A tap
/// opens the full-screen viewer through [onOpenImage], which shows the image
/// whole.
///
/// Lists show `thumbUrl` (1080 px on its longest side for posts made since
/// the clarity change, 400 px before) and decode it at the size it is drawn
/// at, never smaller than the physical pixels the frame needs. A ref with no
/// `thumbUrl` shows a placeholder and never falls back to the full image:
/// that would pull originals into a feed (GCS egress and Class B operations,
/// review #110 M2). The one exception is [thumbSuffices] saying the thumbnail
/// is too small for the frame (a 400 px legacy thumb stretched over a
/// high-density column, or a frame wider than the 1080 px thumb): then the
/// full `url` loads. Most tiles show the thumbnail while waiting. Thin strips
/// request it only if the original fails, to avoid competing downloads. The detail view
/// passes [useFullImage] to show `url` instead. Data saver, or High-quality
/// images set to Never (or Wi-Fi only on mobile data), turns that exception
/// off in the feed: the thumbnail only (Settings > Data usage); the detail
/// view and the photo viewer still load the full image.
///
/// A GIF (`MediaRef.content_type == image/gif`) fills the same frame: its
/// still `thumbUrl` with a "GIF" badge and a play control; the full file is
/// fetched once a tap plays it (a tap again stops it) or feed autoplay
/// starts it. Videos and GIFs autoplay only inside a [FeedAutoplayScope]
/// (the app has one) and only as Settings > Data usage > Autoplay allows:
/// never with Data saver or reduced motion ([autoplayAllowed]).
/// The narrowest stored aspect (width / height) a tile trusts: 1:200. A real
/// strip (X shows 38 x 2048 art uncropped, aspect 0.0186) keeps its own aspect
/// in a row; a missing size or anything narrower reads as unknown (4:5). The
/// wide end is unchanged (50:1 is unknown).
const double kMinTrustedAspect = 1 / 200;

/// Shared-element `Hero` tag matching a post media tile to `PostPhotoScreen`.
String postPhotoHeroTag(String postId, int index) =>
    'post-photo-$postId-$index';

class PostMedia extends StatelessWidget {
  const PostMedia({
    super.key,
    required this.media,
    this.postId,
    this.useFullImage = false,
    this.enableHero = false,
    this.onOpenImage,
    this.showPageIndicator = false,
    this.insetStart = 0,
    this.insetEnd = 0,
    this.homeReferenceStyle = false,
    this.communityReferenceStyle = false,
    this.maxHeight,
    this.maxRowHeight,
    this.postMadeWithAi = false,
  });

  /// Legacy fallback from `Post.made_with_ai` when per-media `is_ai_generated`
  /// is unset.
  final bool postMadeWithAi;

  /// Holds a single frame to this height at every width (a reply in the
  /// thread, the reply composer's preview): the width shrinks with it, so the
  /// picture keeps its ratio and is never cropped. Null: the usual sizes.
  final double? maxHeight;

  /// Holds the several-images row to this height (each tile keeps its own
  /// ratio). Null: the usual [rowHeight].
  final double? maxRowHeight;

  /// The padding the caller leaves at each side of the body column inside the
  /// width this widget is given: the body column is the given width minus
  /// these. The several-images row scrolls through them (edge to edge, as on
  /// X) with its first tile on the column; a single image sits in the column.
  /// Zero (the default) means the given width is the column.
  final double insetStart;
  final double insetEnd;
  final bool homeReferenceStyle;
  final bool communityReferenceStyle;

  final List<common.MediaRef> media;
  final String? postId;
  final ValueChanged<int>? onOpenImage;

  /// Dots under the row with "Image 2 of 4" for screen readers. Callers
  /// turn it on only for a post with no text, where nothing else tells the
  /// reader there are more images to swipe to. Ignored for a single image.
  final bool showPageIndicator;

  /// True when [text] is empty after trimming, so a whitespace-only post is
  /// treated like an image-only one.
  static bool hasNoText(String text) => text.trim().isEmpty;

  /// Show the full-size `url` (detail view). Lists leave this false.
  final bool useFullImage;

  /// Wraps photo tiles in a shared-element [Hero] to `PostPhotoScreen` when
  /// [postId] is set and reduced motion is off. Callers leave this false on
  /// reposts so two copies of the same post never share a tag.
  final bool enableHero;

  /// The aspect ratio of one item's frame: its stored size clamped to 9:16
  /// .. 3:1, or 4:5 when the size is unknown (refs stored before sizes were
  /// recorded).
  static double frameAspect(common.MediaRef ref) =>
      ref.width > 0 && ref.height > 0
      ? (ref.width / ref.height)
            .clamp(
              AppSize.postMediaPortraitAspect,
              AppSize.postMediaLandscapeAspect,
            )
            .toDouble()
      : AppSize.postMediaDefaultAspect;

  /// The thumbnail's longest edge for a ref whose stored (full) longest edge
  /// is [longest]. The ref does not carry the thumb's size, so it is inferred
  /// from the full one: uploads made since the clarity change are capped at
  /// 2048 px (thumb 1080), earlier ones at 1600 px (thumb 400). A longest edge
  /// of 1600 or less is therefore treated as a legacy 400 px thumb (a new
  /// small photo then loads its full file, which is no larger than 1600 px);
  /// a photo of 400 px or less has a thumb the same size as the full image.
  static int thumbEdgeFor(int longest) {
    if (longest <= 400) return longest;
    return longest > 1600 ? kPostThumbEdge : 400;
  }

  /// Physical pixels needed across the image's width to fill a [frame] with
  /// `BoxFit.cover` at [dpr]: a panorama cropped at the sides is drawn wider
  /// than the frame, so the frame's width alone would under-size the decode.
  static int neededPixels(Size frame, double imageAspect, double dpr) =>
      (math.max(frame.width, frame.height * imageAspect) * dpr).ceil();

  /// Whether `thumbUrl` has enough pixels for a frame that needs [needed]
  /// across the image's width, else the feed loads `url`. Unknown stored sizes
  /// are not trusted (treated as legacy).
  static bool thumbSuffices(common.MediaRef ref, int needed) {
    if (ref.width <= 0 || ref.height <= 0) return false;
    final longest = math.max(ref.width, ref.height);
    final edge = thumbEdgeFor(longest);
    if (edge >= longest) return true; // thumb is the full image
    return needed <= ref.width * edge / longest;
  }

  /// A single frame's size in a [column] wide body, for a [wide] (tablet or
  /// desktop) or phone window. The width is the column's; wide windows cap
  /// the height and shrink the width with it, as [maxHeight] does everywhere.
  static Size singleSize(
    common.MediaRef ref, {
    required double column,
    required bool wide,
    double? maxHeight,
  }) {
    final aspect = frameAspect(ref);
    final height = column / aspect;
    var cap = wide ? AppSize.postMediaMaxSingleHeight : double.infinity;
    if (maxHeight != null) cap = math.min(cap, maxHeight);
    if (height > cap) return Size(cap * aspect, cap);
    return Size(column, height);
  }

  /// A tile's aspect in a row (width / height). Narrow tiles keep their own
  /// aspect, uncropped, down to [kMinTrustedAspect] (1:200); a tile wider than
  /// 3:1 is held at 3:1 (and center-cropped), so a panorama cannot collapse
  /// the row's height. A ref whose aspect is narrower than 1:200 or wider
  /// than 50:1 is treated as unknown (4:5), as is one with no stored size.
  static double rowAspect(common.MediaRef ref) {
    if (ref.width <= 0 || ref.height <= 0) {
      return AppSize.postMediaDefaultAspect;
    }
    final aspect = ref.width / ref.height;
    if (aspect < kMinTrustedAspect || aspect > 50) {
      return AppSize.postMediaDefaultAspect;
    }
    return math.min(aspect, AppSize.postMediaLandscapeAspect);
  }

  /// The shared height of the several-images row in a [column] wide body
  /// (measured on X):
  /// - two tiles fill the column exactly: `(column - gap) / (a0 + a1)`;
  /// - three or more: `0.591 x column / mean(a0, a1)`, the mean of the FIRST
  ///   TWO tiles' aspects;
  /// - never above `1.243 x column` at any window width (X's rows are not
  ///   held to the single-image 520 dp cap: 644 dp at a 518 dp column), and
  ///   never below [AppSpacing.minTapTarget] so a row of panoramas stays
  ///   tappable.
  /// Aspects are the tiles' [rowAspect]s.
  static double rowHeight(
    List<common.MediaRef> items, {
    required double column,
  }) {
    final a0 = rowAspect(items[0]);
    final a1 = items.length > 1 ? rowAspect(items[1]) : a0;
    var height = items.length == 2
        ? (column - AppSize.postMediaRowGap) / (a0 + a1)
        : column * AppSize.postMediaRowAreaFraction / ((a0 + a1) / 2);
    height = math.min(height, column * AppSize.postMediaRowMaxHeightFraction);
    return math.max(height, AppSpacing.minTapTarget);
  }

  /// One tile's size in a row of [height]: width = height x its own aspect,
  /// so the picture is never cropped.
  static Size tileSize(common.MediaRef ref, {required double height}) =>
      Size(height * rowAspect(ref), height);

  @override
  Widget build(BuildContext context) {
    final id = postId;
    // Wrapped whether or not a link has run out: adding the wrapper later
    // would rebuild the media under it and restart a playing clip. It asks for
    // the post only when an image fails on an expired link.
    if (id != null) {
      return _RefreshPostMedia(
        key: ValueKey(id),
        initial: media,
        load: () async => loadPostMedia(context.read<PostsRepository>(), id),
        render: (refs, {VoidCallback? onExpiredError, VoidCallback? onRetry}) =>
            _buildMedia(
              context,
              refs,
              onExpiredError: onExpiredError,
              onRetry: onRetry,
            ),
      );
    }
    return _buildMedia(context, media);
  }

  Widget _buildMedia(
    BuildContext context,
    List<common.MediaRef> refs, {
    VoidCallback? onExpiredError,
    VoidCallback? onRetry,
  }) {
    final items = refs.take(kMaxPostImages).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    VoidCallback? open(int index) {
      final id = postId;
      if (items[index].contentType == kVideoContentType &&
          id != null &&
          id.isNotEmpty) {
        return communityReferenceStyle
            ? null
            : () => openPostVideo(context, id, index);
      }
      return onOpenImage == null ? null : () => onOpenImage!(index);
    }

    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final column = constraints.maxWidth - insetStart - insetEnd;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        Widget tile(int index, Size size, double radius) {
          final rawChild = _MediaTile(
            media: items[index],
            useFullImage: useFullImage,
            postMadeWithAi: postMadeWithAi,
            onOpen: open(index),
            communityReferenceStyle: communityReferenceStyle,
            onExpiredError: onExpiredError,
            onRetry: onRetry,
            freshLink: items[index].contentType == kVideoContentType
                ? postMediaLink(context, postId, index)
                : null,
          );
          final id = postId;
          final child =
              enableHero &&
                  !reduceMotion &&
                  id != null &&
                  id.isNotEmpty &&
                  items[index].contentType != kVideoContentType
              ? Hero(tag: postPhotoHeroTag(id, index), child: rawChild)
              : rawChild;
          return SizedBox.fromSize(
            size: size,
            // The hairline is drawn over the picture so it adds nothing to the
            // frame's size.
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: homeReferenceStyle
                    ? null
                    : Border.all(color: colors.outlineVariant),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: child,
              ),
            ),
          );
        }

        if (items.length == 1) {
          final video =
              communityReferenceStyle &&
              items.first.contentType == kVideoContentType;
          return Padding(
            padding: EdgeInsetsDirectional.only(
              start: insetStart,
              end: insetEnd,
            ),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              heightFactor: 1,
              child: tile(
                0,
                video
                    ? Size(column, math.min(260, column * 260 / 358))
                    : singleSize(
                        items.first,
                        column: column,
                        wide: wide,
                        maxHeight: maxHeight,
                      ),
                homeReferenceStyle ? 14 : AppRadius.postMedia,
              ),
            ),
          );
        }
        if (communityReferenceStyle) {
          final size = Size(column, math.min(400, column * 400 / 358));
          return _CommunityGallery(
            height: size.height,
            count: items.length,
            buildPage: (index) => tile(index, size, 14),
          );
        }
        // Keep very narrow images in their original proportions so that
        // a sequence of slices remains legible as one image.
        final referenceTiles =
            homeReferenceStyle &&
            items.every((item) => rowAspect(item) >= 0.25);
        final tileWidth = math.min(270.0, column * 270 / 358);
        final rowCap = maxRowHeight;
        final height = referenceTiles
            ? tileWidth * 336 / 270
            : rowCap == null
            ? rowHeight(items, column: column)
            : math.min(rowHeight(items, column: column), rowCap);
        return _MediaStrip(
          column: column,
          sizes: [
            for (final item in items)
              referenceTiles
                  ? Size(tileWidth, height)
                  : tileSize(item, height: height),
          ],
          referenceStyle: referenceTiles,
          showIndicator: showPageIndicator,
          insetStart: insetStart,
          insetEnd: insetEnd,
          onOpen: onOpenImage == null ? null : (i) => open(i)?.call(),
          tile: (index, size) =>
              tile(index, size, referenceTiles ? 14 : AppRadius.postMediaTile),
        );
      },
    );
  }
}

class _RefreshPostMedia extends StatefulWidget {
  const _RefreshPostMedia({
    super.key,
    required this.initial,
    required this.load,
    required this.render,
  });

  final List<common.MediaRef> initial;
  final Future<List<common.MediaRef>> Function() load;
  final Widget Function(
    List<common.MediaRef> refs, {
    VoidCallback? onExpiredError,
    VoidCallback? onRetry,
  })
  render;

  @override
  State<_RefreshPostMedia> createState() => _RefreshPostMediaState();
}

class _RefreshPostMediaState extends State<_RefreshPostMedia> {
  List<common.MediaRef>? _refreshed;
  bool _loading = false;
  bool _scheduled = false;
  bool _failed = false;

  @override
  void didUpdateWidget(_RefreshPostMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The feed brought links of its own: they replace what was fetched.
    if (!listEquals(oldWidget.initial, widget.initial)) {
      _refreshed = null;
      _failed = false;
    }
  }

  void _scheduleRefresh() {
    if (_loading || _scheduled || _failed || _refreshed != null) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && !_loading && !_failed && _refreshed == null) {
        _startLoad();
      }
    });
  }

  void _startLoad() {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    widget.load().then(
      (refs) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _refreshed = refs;
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _failed = true;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final refreshed = _refreshed;
    if (refreshed != null) return widget.render(refreshed);
    return widget.render(
      widget.initial,
      onExpiredError: _failed ? null : _scheduleRefresh,
      onRetry: _failed ? _startLoad : null,
    );
  }
}

/// Several images: tiles of one height in a lazy horizontal list spanning the
/// whole given width; [insetStart] / [insetEnd] are its padding, so the first
/// tile sits on the body column and the tiles scroll out through the card's
/// edges. Optionally the dots below (on the column).
class _MediaStrip extends StatefulWidget {
  const _MediaStrip({
    required this.column,
    required this.sizes,
    required this.showIndicator,
    required this.insetStart,
    required this.insetEnd,
    required this.tile,
    this.onOpen,
    this.referenceStyle = false,
  });

  /// Opens the viewer at an index; with it, a tile narrower than the 48 dp
  /// target gets a padded hit area (see [_MediaStripState]).
  final ValueChanged<int>? onOpen;
  final double column;
  final bool referenceStyle;
  double get gap => referenceStyle ? 8 : AppSize.postMediaRowGap;
  final List<Size> sizes;
  final bool showIndicator;
  final double insetStart;
  final double insetEnd;
  final Widget Function(int index, Size size) tile;

  @override
  State<_MediaStrip> createState() => _MediaStripState();
}

class _MediaStripState extends State<_MediaStrip> {
  int _page = 0;

  /// Always opens on the first image. A kept offset would be stored under
  /// the feed's own PageStorage slot (the row has no key of its own), so a
  /// row built after the feed scrolled read the feed's offset and opened on
  /// its last image.
  final ScrollController _scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Hit areas for tiles narrower than the 48 dp target, over the picture:
  /// each runs from the middle of the gap before it to the middle of the gap
  /// after it (so neighbours never overlap), and the first and last extend
  /// half a target outward. A tap in the gaps or just beside a strip opens the
  /// nearest tile. The tiles themselves keep their own semantics nodes.
  List<Widget> _hitAreas(double offset, double height) {
    final open = widget.onOpen;
    if (open == null) return const [];
    final gap = widget.gap;
    const reach = AppSpacing.minTapTarget / 2;
    final count = widget.sizes.length;
    final out = <Widget>[];
    var left = widget.insetStart - offset;
    for (var i = 0; i < count; i++) {
      final width = widget.sizes[i].width;
      if (width < AppSpacing.minTapTarget) {
        final start = i == 0 ? left - reach : left - gap / 2;
        final end = i == count - 1
            ? left + width + reach
            : left + width + gap / 2;
        out.add(
          PositionedDirectional(
            start: start,
            width: end - start,
            top: 0,
            height: height,
            child: ExcludeSemantics(
              child: GestureDetector(
                // Translucent: the drag still reaches the row below, so a
                // thin tile scrolls it; only a tap is taken here.
                behavior: HitTestBehavior.translucent,
                onTap: () => open(i),
              ),
            ),
          ),
        );
      }
      left += width + gap;
    }
    return out;
  }

  /// The tile whose start is nearest the scroll offset (offset 0 is tile 0:
  /// the inset is the list's start padding).
  bool _onScroll(ScrollNotification note) {
    if (note.metrics.axis != Axis.horizontal) return false;
    var best = 0;
    var bestDistance = double.infinity;
    var start = 0.0;
    for (var i = 0; i < widget.sizes.length; i++) {
      final distance = (note.metrics.pixels - start).abs();
      if (distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
      start += widget.sizes[i].width + widget.gap;
    }
    // Scrolled to the end, the last tile is the current one even when the
    // row cannot bring its start to the viewport's start.
    if (note.metrics.pixels >= note.metrics.maxScrollExtent - 0.5 &&
        note.metrics.maxScrollExtent > 0) {
      best = widget.sizes.length - 1;
    }
    if (best != _page) setState(() => _page = best);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.sizes.length;
    final height = widget.sizes.first.height;
    final narrow = widget.sizes.any((s) => s.width < AppSpacing.minTapTarget);
    final contentWidth = widget.sizes.fold<double>(
      (count - 1) * widget.gap,
      (sum, size) => sum + size.width,
    );
    final fits = narrow && contentWidth <= widget.column;
    Widget tile(int index) => Padding(
      padding: EdgeInsetsDirectional.only(
        end: index == count - 1 ? 0 : widget.gap,
      ),
      child: widget.tile(index, widget.sizes[index]),
    );
    final insets = EdgeInsetsDirectional.only(
      start: widget.insetStart,
      end: widget.insetEnd,
    );
    // A group of thin slices often fits with room to spare. Paint those
    // pictures directly, without a composited scrolling viewport across the
    // empty part of the card. Keep the lazy list for rows that can scroll.
    final pictures = fits
        ? Padding(
            padding: insets,
            child: Row(children: [for (var i = 0; i < count; i++) tile(i)]),
          )
        : ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            primary: false,
            itemCount: count,
            padding: insets,
            itemBuilder: (context, index) => tile(index),
          );
    final strip = SizedBox(
      height: height,
      child: !narrow || widget.onOpen == null
          ? pictures
          : Stack(
              fit: StackFit.expand,
              children: [
                pictures,
                if (fits)
                  ..._hitAreas(0, height)
                else
                  ListenableBuilder(
                    listenable: _scroll,
                    builder: (context, _) => Stack(
                      clipBehavior: Clip.none,
                      children: _hitAreas(
                        _scroll.hasClients ? _scroll.offset : 0,
                        height,
                      ),
                    ),
                  ),
              ],
            ),
    );
    if (!widget.showIndicator) return strip;
    final page = fits ? 0 : _page.clamp(0, count - 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: Stack(
            children: [
              strip,
              if (!widget.referenceStyle)
                PositionedDirectional(
                  top: AppSpacing.sm,
                  end: widget.insetEnd + AppSpacing.sm,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppPalette.photoScrim,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          child: Text(
                            '${page + 1}/$count',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: AppPalette.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: widget.insetStart,
            end: widget.insetEnd,
          ),
          child: _PageDots(
            count: count,
            page: page,
            referenceStyle: widget.referenceStyle,
          ),
        ),
      ],
    );
  }
}

/// One semantics node ("Image 2 of 4") announced as it changes; the dots are
/// decoration for sighted users and stay out of the tree.
class _PageDots extends StatelessWidget {
  const _PageDots({
    required this.count,
    required this.page,
    required this.referenceStyle,
  });

  final bool referenceStyle;

  final int count;
  final int page;

  double get _dot => referenceStyle ? 7 : 6;
  static const _maxVisible = 5;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final visible = math.min(count, _maxVisible);
    final first = (page - visible ~/ 2).clamp(0, count - visible);
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Image ${page + 1} of $count',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: referenceStyle ? 10 : AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = first; i < first + visible; i++)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: referenceStyle ? 2.5 : AppSpacing.xs / 2,
                ),
                child: DecoratedBox(
                  key: ValueKey(i == page ? 'media-dot-current' : 'media-dot'),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == page
                        ? colors.onSurface
                        : colors.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                  child: SizedBox.square(dimension: _dot),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({
    required this.media,
    required this.useFullImage,
    this.postMadeWithAi = false,
    this.onOpen,
    this.communityReferenceStyle = false,
    this.onExpiredError,
    this.onRetry,
    this.freshLink,
  });

  final common.MediaRef media;
  final bool useFullImage;
  final bool postMadeWithAi;
  final FreshLink? freshLink;

  final VoidCallback? onOpen;
  final bool communityReferenceStyle;
  final VoidCallback? onExpiredError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (media.contentType == kVideoContentType) {
      final colors = Theme.of(context).colorScheme;
      return _withAltChip(
        PostVideo(
          // The clip, not its signature: a new link keeps the player.
          key: ValueKey(stableMediaCacheKey(media.url) ?? media.url),
          url: media.url,
          freshLink: freshLink,
          onOpen: onOpen,
          communityReferenceStyle: communityReferenceStyle,
          labels: media.videoLabels,
          poster: media.thumbUrl.isEmpty
              ? ColoredBox(
                  color: communityReferenceStyle
                      ? AppPalette.mediaPosterFallback
                      : colors.surfaceContainerHigh,
                )
              : _networkImage(
                  media.thumbUrl,
                  colors,
                  media: media,
                  onExpiredError: onExpiredError,
                  onRetry: onRetry,
                ),
        ),
        media.altText,
        aiGenerated: mediaHasAiDisclosure(
          media,
          postMadeWithAi: postMadeWithAi,
        ),
      );
    }
    if (media.contentType == kGifContentType) {
      return _withAltChip(
        _GifTile(
          media: media,
          onExpiredError: onExpiredError,
          onRetry: onRetry,
        ),
        '',
        aiGenerated: mediaHasAiDisclosure(
          media,
          postMadeWithAi: postMadeWithAi,
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    // Lists use the thumbnail and load `url` only when it is too small for
    // the frame (see [PostMedia.thumbSuffices]); a ref with no thumbnail
    // never falls back to the full image (M2). The detail view prefers `url`
    // and may use the thumbnail while it is missing.
    final placeholder = ColoredBox(color: colors.surfaceContainerHigh);
    final Widget picture;
    if (useFullImage) {
      final url = media.url.isNotEmpty ? media.url : media.thumbUrl;
      picture = url.isEmpty
          ? placeholder
          : _networkImage(
              url,
              colors,
              media: media,
              onExpiredError: onExpiredError,
              onRetry: onRetry,
            );
    } else if (media.thumbUrl.isEmpty) {
      picture = placeholder;
    } else {
      picture = _feedImage(
        media,
        colors,
        onExpiredError: onExpiredError,
        onRetry: onRetry,
      );
    }
    // Its own node: inside a PageView the image and its ALT chip would merge
    // into one, and a screen reader would lose the description.
    final image = Semantics(
      container: true,
      image: true,
      label: media.altText.isEmpty ? 'Image' : media.altText,
      excludeSemantics: true,
      child: picture,
    );
    final open = onOpen;
    return _withAltChip(
      open == null
          ? image
          // The ink (ripple, hover, keyboard focus) paints on the nearest
          // Material below the InkWell: under the image it was hidden by the
          // picture, so the InkWell sits on its own transparent Material over
          // it. The button is its own node beside the image's (which keeps
          // the alt text), and the ALT chip stays above both.
          : Stack(
              fit: StackFit.expand,
              children: [
                image,
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: Semantics(
                      button: true,
                      label: 'Open image',
                      child: InkWell(onTap: open),
                    ),
                  ),
                ),
              ],
            ),
      media.altText,
      aiGenerated: mediaHasAiDisclosure(media, postMadeWithAi: postMadeWithAi),
    );
  }
}

/// The ALT chip is a sibling of the image's semantics node (which excludes
/// its subtree), so a screen reader reaches both.
Widget _withAltChip(Widget image, String alt, {bool aiGenerated = false}) {
  if (alt.isEmpty && !aiGenerated) return image;
  return Stack(
    fit: StackFit.expand,
    children: [
      image,
      if (aiGenerated)
        const PositionedDirectional(
          top: AppSpacing.xs,
          start: AppSpacing.xs,
          child: AiGeneratedBadge(onDarkOverlay: true),
        ),
      if (alt.isNotEmpty)
        PositionedDirectional(bottom: 0, start: 0, child: AltTextChip(text: alt)),
    ],
  );
}

/// Width / height of the stored picture; 4:5 (the frame's default) when the
/// size is unknown or absurd.
double _aspectOf(common.MediaRef media) {
  if (media.width <= 0 || media.height <= 0) {
    return AppSize.postMediaDefaultAspect;
  }
  final aspect = media.width / media.height;
  // An absurd stored size is not trusted (it would ask for a huge decode).
  return aspect < kMinTrustedAspect || aspect > 50
      ? AppSize.postMediaDefaultAspect
      : aspect;
}

/// The feed picture: the thumbnail, or the full file when the thumbnail has
/// too few pixels for the frame ([PostMedia.thumbSuffices]), the thumbnail
/// showing while it loads.
Widget _feedImage(
  common.MediaRef media,
  ColorScheme colors, {
  VoidCallback? onExpiredError,
  VoidCallback? onRetry,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final needed = PostMedia.neededPixels(
        constraints.biggest,
        _aspectOf(media),
        dpr,
      );
      // Settings > Data usage: Data saver, "Never", or "Wi-Fi only" on mobile
      // data keep the feed on the thumbnail (true without the cubit).
      final allowFull = context.select<DataUsageCubit?, bool>(
        (cubit) => cubit?.state.feedMayLoadFull ?? true,
      );
      final useFull =
          allowFull &&
          media.url.isNotEmpty &&
          !PostMedia.thumbSuffices(media, needed);
      if (!useFull) {
        return _cached(
          media.thumbUrl,
          colors,
          needed,
          onExpiredError: onExpiredError,
          onRetry: onRetry,
        );
      }
      // A row of narrow originals is already small. Fetching a second image
      // per strip competes with the pictures the feed is trying to display.
      final thumbnail = _cached(
        media.thumbUrl,
        colors,
        needed,
        onExpiredError: onExpiredError,
        onRetry: onRetry,
      );
      if (constraints.maxWidth < AppSpacing.minTapTarget &&
          unusualShapeOf(width: media.width, height: media.height) ==
              UnusualShape.narrow) {
        return _cached(
          media.url,
          colors,
          needed,
          fallback: thumbnail,
          onExpiredError: onExpiredError,
          onRetry: onRetry,
        );
      }
      return _cached(
        media.url,
        colors,
        needed,
        placeholder: thumbnail,
        onExpiredError: onExpiredError,
        onRetry: onRetry,
      );
    },
  );
}

/// A cached network image decoded at [width] physical pixels across (never
/// upscaled); [placeholder] shows while it loads.
Widget _cached(
  String url,
  ColorScheme colors,
  int width, {
  Widget? placeholder,
  Widget? fallback,
  VoidCallback? onExpiredError,
  VoidCallback? onRetry,
}) {
  final blank = ColoredBox(color: colors.surfaceContainerHigh);
  return ColoredBox(
    color: colors.surfaceContainerHigh,
    child: CachedNetworkImage(
      imageUrl: url,
      cacheKey: stableMediaCacheKey(url),
      imageRenderMethodForWeb: kMediaRenderMethodForWeb,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      width: double.infinity,
      height: double.infinity,
      memCacheWidth: width > 0 ? width : null,
      placeholder: (_, _) => placeholder ?? blank,
      errorWidget: (_, _, _) {
        if (onExpiredError != null && mediaLinkExpired(url)) {
          onExpiredError();
          return placeholder ?? blank;
        }
        if (fallback != null) return fallback;
        if (onRetry != null && mediaLinkExpired(url)) {
          return ColoredBox(
            color: colors.surfaceContainerHigh,
            child: Center(
              child: TextButton(
                onPressed: onRetry,
                child: const Text('Reload media'),
              ),
            ),
          );
        }
        return ColoredBox(
          color: colors.surfaceContainerHigh,
          child: Icon(
            Icons.broken_image_outlined,
            color: colors.onSurfaceVariant,
          ),
        );
      },
    ),
  );
}

/// A cached network image decoded at the width it is drawn at (a GIF still
/// or the detail view's full image); [placeholder] shows while it loads.
Widget _networkImage(
  String url,
  ColorScheme colors, {
  required common.MediaRef media,
  Widget? placeholder,
  VoidCallback? onExpiredError,
  VoidCallback? onRetry,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      // A picture cropped at the sides (a panorama in a 3:1 frame) is drawn
      // wider than the frame; decoding at the frame's width would upscale it.
      final px = PostMedia.neededPixels(
        constraints.biggest,
        _aspectOf(media),
        MediaQuery.devicePixelRatioOf(context),
      );
      return _cached(
        url,
        colors,
        px,
        placeholder: placeholder,
        onExpiredError: onExpiredError,
        onRetry: onRetry,
      );
    },
  );
}

/// A GIF in a post: the still with a badge and a play control; the full file
/// is requested only once the user taps play or autoplay starts it. A tap on
/// the playing GIF returns to the still (the user's pause, kept until the GIF
/// has left the screen). The whole tile is the target (far over 48dp); the
/// ALT chip stays a separate control.
class _GifTile extends StatefulWidget {
  const _GifTile({
    required this.media,
    this.onExpiredError,
    this.onRetry,
  });

  final common.MediaRef media;
  final VoidCallback? onExpiredError;
  final VoidCallback? onRetry;

  @override
  State<_GifTile> createState() => _GifTileState();
}

class _GifTileState extends State<_GifTile> with AutoplayTileState<_GifTile> {
  /// The viewer tapped play.
  bool _tapped = false;

  /// Autoplay has it on screen.
  bool _auto = false;

  /// The viewer stopped it: autoplay leaves it until it is off screen.
  bool _stopped = false;

  bool get _playing => !_stopped && (_tapped || _auto);

  common.MediaRef get media => widget.media;

  @override
  AutoplayKind get autoplayKind => AutoplayKind.gif;

  @override
  bool get canAutoplay =>
      autoplaySettingAllows && media.url.isNotEmpty && !_stopped;

  @override
  void setAutoplay(bool on) {
    if (on != _auto) setState(() => _auto = on);
  }

  @override
  void release() {
    if (!_stopped && !_tapped) return;
    setState(() {
      _stopped = false;
      _tapped = false;
    });
  }

  void _toggle() {
    // Nothing to play without the full file (the still stays).
    if (media.url.isEmpty) return;
    setState(() {
      if (_playing) {
        _stopped = true;
        _tapped = false;
      } else {
        _stopped = false;
        _tapped = true;
      }
    });
    autoplayChanged();
  }

  @override
  Widget build(BuildContext context) {
    watchAutoplay(context);
    final colors = Theme.of(context).colorScheme;
    final blank = ColoredBox(color: colors.surfaceContainerHigh);
    final still = media.thumbUrl.isEmpty
        ? blank
        : _networkImage(
            media.thumbUrl,
            colors,
            media: media,
            onExpiredError: widget.onExpiredError,
            onRetry: widget.onRetry,
          );
    final alt = media.altText;
    final canPlay = media.url.isNotEmpty;
    final label = [
      if (alt.isNotEmpty) alt,
      if (_playing) 'GIF, playing' else if (canPlay) 'GIF, play' else 'GIF',
    ].join(', ');
    final control = Semantics(
      button: canPlay,
      image: true,
      label: label,
      hint: canPlay
          ? (_playing ? 'Double tap to stop' : 'Double tap to play')
          : null,
      excludeSemantics: true,
      onTap: canPlay ? _toggle : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: canPlay ? _toggle : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Only now is the full URL requested; the still shows meanwhile.
            _playing
                ? _networkImage(
                    media.url,
                    colors,
                    media: media,
                    placeholder: still,
                    onExpiredError: widget.onExpiredError,
                    onRetry: widget.onRetry,
                  )
                : still,
            if (!_playing && canPlay)
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.8),
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: SizedBox.square(
                    dimension: AppSpacing.minTapTarget,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: AppIconSize.lg,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            const PositionedDirectional(
              bottom: AppSpacing.sm,
              end: AppSpacing.sm,
              child: GifBadge(),
            ),
          ],
        ),
      ),
    );
    return _withAltChip(control, alt);
  }
}

/// A still preview of a post's media: the post being answered in the reply
/// composer. Thumbnails only (never the full file, never a playing video or
/// GIF): a video carries a play mark, a GIF its badge. One item is held to
/// [maxHeight] at its own ratio (the width shrinks, nothing is cropped beyond
/// the usual 9:16 .. 3:1 frame); several sit in a row of [rowHeight] that
/// scrolls when it is wider than the column. Not interactive: the composer
/// stays where it is.
class PostMediaPreview extends StatelessWidget {
  const PostMediaPreview({
    super.key,
    required this.media,
    this.maxHeight = AppSize.postMediaPreviewMaxHeight,
    this.rowHeight = AppSize.postMediaPreviewRowHeight,
  });

  final List<common.MediaRef> media;
  final double maxHeight;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final items = media.take(kMaxPostImages).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final count = items.length;
    final videos = items.where((m) => m.contentType == kVideoContentType);
    return Semantics(
      container: true,
      label: videos.isNotEmpty
          ? (count == 1 ? 'Video' : '$count attachments')
          : (count == 1 ? 'Image' : '$count images'),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final column = constraints.maxWidth;
          if (count == 1) {
            return Align(
              alignment: AlignmentDirectional.topStart,
              heightFactor: 1,
              child: _tile(
                items.first,
                PostMedia.singleSize(
                  items.first,
                  column: column,
                  wide: false,
                  maxHeight: maxHeight,
                ),
                AppRadius.md,
                colors,
              ),
            );
          }
          final height = math.min(
            PostMedia.rowHeight(items, column: column),
            rowHeight,
          );
          return SizedBox(
            height: height,
            // A bucket of its own: the row opens on its first tile instead
            // of reading an offset the feed stored (see [_MediaStripState]).
            child: PageStorage(
              bucket: PageStorageBucket(),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: count,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSize.postMediaRowGap),
                itemBuilder: (context, i) => _tile(
                  items[i],
                  PostMedia.tileSize(items[i], height: height),
                  AppRadius.postMediaTile,
                  colors,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tile(
    common.MediaRef ref,
    Size size,
    double radius,
    ColorScheme colors,
  ) {
    final thumb = ref.thumbUrl;
    final Widget picture = thumb.isEmpty
        ? ColoredBox(color: colors.surfaceContainerHigh)
        : _networkImage(thumb, colors, media: ref);
    final Widget? mark = switch (ref.contentType) {
      kVideoContentType => Center(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppPalette.photoScrim,
            shape: BoxShape.circle,
          ),
          child: const Padding(
            padding: EdgeInsets.all(AppSpacing.sm),
            child: Icon(
              Icons.play_arrow_rounded,
              color: AppPalette.white,
              size: 24,
            ),
          ),
        ),
      ),
      kGifContentType => const PositionedDirectional(
        start: AppSpacing.sm,
        bottom: AppSpacing.sm,
        child: GifBadge(),
      ),
      _ => null,
    };
    return SizedBox.fromSize(
      size: size,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: mark == null
              ? picture
              : Stack(fit: StackFit.expand, children: [picture, mark]),
        ),
      ),
    );
  }
}
