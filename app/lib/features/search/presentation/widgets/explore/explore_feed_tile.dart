import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/media/expiring_image.dart';
import '../../../../../shared/media/media_cache_key.dart';
import '../../../../../shared/media/media_link.dart';
import '../../../../../shared/widgets/post/media/autoplay_video_layer.dart';
import '../../../../../shared/widgets/post/media/feed_autoplay.dart';
import '../../../../../shared/widgets/post/media/gif_badge.dart';
import '../../../../../shared/widgets/post/media/post_video.dart'
    show initializeVideoOnce;
import '../../../../../shared/widgets/post/card/post_views_stat.dart';
import '../../../../media/domain/processed_image.dart' show kGifContentType;
import '../../../../media/domain/video_edit.dart';
import '../../../domain/explore_media.dart';
import '../../bloc/explore_feed_state.dart';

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
/// A GIF always shows its badge (bottom-right, opposite the count). A video
/// never shows a play glyph: in the app's [FeedAutoplay] grid group it plays
/// muted and looped when picked (two at a time, never side by side), its
/// first frame fading in over the thumbnail, and loads ahead when it is the
/// next; otherwise it is its still. A sensitive video is a placeholder: its
/// picture and its clip are never fetched.
class ExploreFeedTile extends StatefulWidget {
  const ExploreFeedTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onLongPress,
    this.autoplaySeed = 0,
  });

  final ExploreFeedEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;

  /// The Explore visit's seed for which clips autoplay (see
  /// [AutoplayTile.autoplaySeed]).
  final int autoplaySeed;

  @override
  State<ExploreFeedTile> createState() => _ExploreFeedTileState();
}

class _ExploreFeedTileState extends State<ExploreFeedTile>
    with AutoplayTileState<ExploreFeedTile> {
  /// The clip autoplay loaded (playing, paused or loading ahead).
  VideoPlayerController? _player;

  /// Autoplay wants the clip playing.
  bool _active = false;

  /// The clip could not load: the tile stays its still.
  bool _failed = false;

  late ClipLink _link = _linkFor(widget.entry);

  /// A new link is on its way.
  bool _linking = false;

  /// Bumped by whatever makes a pending link fetch stale.
  int _linkSerial = 0;

  ClipLink _linkFor(ExploreFeedEntry entry) => ClipLink(
    entry.tile.media.url,
    postMediaLink(context, entry.tile.postId, entry.tile.index),
  );

  bool get _video => widget.entry.tile.kind == ExploreMediaKind.video;

  String get _url => widget.entry.tile.media.url;

  @override
  bool get joinsAutoplay => _video && !exploreEntryIsSensitive(widget.entry);

  @override
  int get autoplayGroup => kGridAutoplayGroup;

  @override
  Object? get autoplayKey => widget.entry.tile.postId;

  @override
  int get autoplaySeed => widget.autoplaySeed;

  @override
  AutoplayKind get autoplayKind => AutoplayKind.video;

  @override
  bool get canAutoplay =>
      autoplaySettingAllows &&
      _video &&
      _url.isNotEmpty &&
      !exploreEntryIsSensitive(widget.entry) &&
      !_failed;

  @override
  bool get canPreload => _player == null && !_linking && canAutoplay;

  @override
  bool get hasAutoplayController => _player != null || _linking;

  @override
  void preload() {
    if (canPreload) _load();
  }

  @override
  void setAutoplay(bool on) {
    _active = on;
    final player = _player;
    if (!on) {
      if (player != null &&
          (player.value.isPlaying || player.value.isInitialized)) {
        unawaited(player.pause());
      }
      return;
    }
    // The load waiting for its link reads what is wanted when it lands.
    if (_linking) return;
    if (player == null) {
      if (canAutoplay) _load();
    } else if (player.value.hasError) {
      _dropPlayer(player, markFailed: false);
      if (canAutoplay) _load();
    } else if (player.value.isInitialized && !player.value.isPlaying) {
      unawaited(player.setVolume(0));
      unawaited(player.play());
    }
  }

  @override
  void release() {
    _reloadPending = false;
    _failed = false;
    _active = false;
    _linkSerial++;
    _linking = false;
    _link.allowRetry();
    final player = _player;
    if (player == null) return;
    player.removeListener(_onPlayerChanged);
    setState(() => _player = null);
    unawaited(player.dispose());
  }

  void _onPlayerChanged() {
    final player = _player;
    if (!mounted || player == null) return;
    if (!player.value.hasError) return;
    unawaited(_playerFailed(player));
  }

  /// The cached link may have run out: a new one is asked for before the tile
  /// settles for its still.
  Future<void> _playerFailed(VideoPlayerController player) async {
    if (!mounted || player != _player || _linking) return;
    if (_link.mayRenew) {
      final serial = ++_linkSerial;
      _linking = true;
      final renewed = await _link.renew();
      if (!mounted || serial != _linkSerial) return;
      _linking = false;
      if (player != _player) return;
      if (renewed) {
        _dropPlayer(player, markFailed: false, deferDispose: true);
        await _load(renewed: true);
        return;
      }
    }
    _dropPlayer(player, markFailed: true, deferDispose: true);
  }

  void _dropPlayer(
    VideoPlayerController player, {
    required bool markFailed,
    bool deferDispose = false,
  }) {
    player.removeListener(_onPlayerChanged);
    if (_player == player) {
      setState(() {
        _player = null;
        if (markFailed) _failed = true;
      });
      if (markFailed) autoplayChanged();
    }
    if (deferDispose) {
      unawaited(Future.microtask(player.dispose));
    } else {
      unawaited(player.dispose());
    }
  }

  /// Loads the clip muted and looped, and plays it if autoplay still wants
  /// it by then. [renewed]: the link was just fetched.
  Future<void> _load({bool renewed = false}) async {
    final coordinator = autoplay;
    if (coordinator == null || _linking) return;
    if (!renewed && _link.expired) {
      final serial = ++_linkSerial;
      _linking = true;
      await _link.renew();
      if (!mounted || serial != _linkSerial) return;
      _linking = false;
    }
    final player = coordinator.controllerFor(_link.current);
    player.addListener(_onPlayerChanged);
    setState(() => _player = player);
    try {
      await initializeVideoOnce(player).timeout(const Duration(seconds: 30));
      if (!mounted || player != _player) return;
      await player.setLooping(true);
      if (!mounted || player != _player) return;
      // Always silent: two clips play at once and the grid has no sound
      // button, so the feed's sound choice does not apply here.
      await player.setVolume(0);
      if (!mounted || player != _player) return;
      if (_active) {
        await player.play();
        if (!mounted || player != _player) return;
        if (!_active) await player.pause();
      }
    } catch (_) {
      await _playerFailed(player);
    }
  }

  /// The clip behind [url]: a refresh re-signs the same clip's URL, which is
  /// not a new clip.
  static String _clipOf(String url) => stableMediaCacheKey(url) ?? url;

  /// A new clip is to load after this frame (it replaced the tile's clip).
  bool _reloadPending = false;

  @override
  void didUpdateWidget(ExploreFeedTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.entry.tile.media;
    final now = widget.entry.tile.media;
    if (_clipOf(before.url) == _clipOf(now.url) &&
        before.videoLabels == now.videoLabels &&
        oldWidget.entry.tile.kind == widget.entry.tile.kind) {
      // Only the signature changed: the player keeps the clip it has, and the
      // next load takes the newer link.
      if (before.url != now.url) _link = _linkFor(widget.entry);
      return;
    }
    _linkSerial++;
    _linking = false;
    _link = _linkFor(widget.entry);
    final player = _player;
    _player = null;
    _failed = false;
    player?.removeListener(_onPlayerChanged);
    player?.dispose();
    // A tile that plays or loads ahead keeps its place with the new clip,
    // so it never holds a slot showing its still; one that may no longer
    // autoplay (now sensitive) is stopped by the coordinator.
    if ((_active || player != null) && canAutoplay) {
      _reloadPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_reloadPending) return;
        _reloadPending = false;
        if (_player == null && canAutoplay) _load();
      });
    } else {
      _active = false;
    }
    autoplayChanged();
  }

  @override
  void dispose() {
    _player?.removeListener(_onPlayerChanged);
    _player?.dispose();
    _player = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Photos, GIFs and sensitive videos never autoplay here.
    if (joinsAutoplay) watchAutoplay(context);
    final entry = widget.entry;
    final colors = Theme.of(context).colorScheme;
    final media = entry.tile.media;
    final video = _video;
    final gif = media.contentType == kGifContentType;
    final sensitive = exploreEntryIsSensitive(entry);
    final count = shownViewCount(context, entry.post.post);
    final Widget image = sensitive
        ? const Center(child: Icon(Icons.visibility_off_outlined))
        : LayoutBuilder(
            builder: (context, constraints) {
              final px =
                  (constraints.maxWidth *
                          MediaQuery.devicePixelRatioOf(context))
                      .ceil();
              return ExpiringImage(
                url: media.thumbUrl,
                freshLink: postThumbLink(
                  context,
                  entry.tile.postId,
                  entry.tile.index,
                ),
                builder: (url, renew) => CachedNetworkImage(
                  imageUrl: url,
                  cacheKey: stableMediaCacheKey(url),
                  imageRenderMethodForWeb: kMediaRenderMethodForWeb,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  memCacheWidth: px > 0 ? px : null,
                  placeholder: (_, _) =>
                      ColoredBox(color: colors.surfaceContainerHigh),
                  errorWidget: (_, _, _) => renew()
                      ? ColoredBox(color: colors.surfaceContainerHigh)
                      : ColoredBox(
                          color: colors.surfaceContainerHigh,
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                ),
              );
            },
          );
    final picture = video && !sensitive
        ? AutoplayVideoLayer(player: _player, poster: image)
        : image;
    return Semantics(
      container: true,
      button: true,
      label: _label(video),
      excludeSemantics: true,
      onTap: widget.onOpen,
      onLongPress: widget.onLongPress,
      child: ColoredBox(
        color: colors.surfaceContainerHigh,
        child: Stack(
          fit: StackFit.expand,
          children: [
            picture,
            if (count != null) _CountOverlay(count: count),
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
                  mouseCursor: SystemMouseCursors.click,
                  hoverColor: Theme.of(context).hoverColor,
                  onTap: () {
                    unawaited(Feedback.forTap(context));
                    widget.onOpen();
                  },
                  onLongPress: widget.onLongPress,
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
    final author = widget.entry.post.post.author;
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
