import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../features/media/domain/video_edit.dart';
import '../../../../features/media/data/image/photo_gallery.dart';
import '../../../media/media_cache_key.dart';
import '../../../media/media_link.dart';
import 'feed_autoplay.dart';
import 'video_dock.dart';

part 'post_community_video.dart';

final _initializing = Expando<Future<void>>();

/// [player]'s `initialize()`, started once: a clip the viewer warmed ahead
/// may still be loading when its page takes it, and a second call would load
/// it again in a second native player.
Future<void> initializeVideoOnce(VideoPlayerController player) =>
    _initializing[player] ??= player.initialize();

/// Tells the phone video viewer about a clip's player: `live` true once it is
/// ready (looping set, volume set, about to play), false as it goes away.
typedef ViewerPlayerCallback = void Function(
  VideoPlayerController player,
  bool live,
);

/// The poster is the only network asset loaded until the viewer presses play,
/// or until feed autoplay ([FeedAutoplay]) starts the clip muted and looped.
class PostVideo extends StatefulWidget {
  const PostVideo({
    super.key,
    required this.url,
    required this.poster,
    this.previewController,
    this.startOnOpen = false,
    this.onOpen,
    this.loop = false,
    this.labels = 0,
    this.communityReferenceStyle = false,
    this.onViewerPlayer,
    this.muted = false,
    this.freshLink,
    this.createController,
  });

  /// Makes the player the tile starts itself, in place of a network one.
  final VideoPlayerController Function(String url)? createController;

  /// Gets a new link when [url] has run out or will not load.
  final FreshLink? freshLink;
  final VideoPlayerController Function()? previewController;
  final VoidCallback? onOpen;
  final bool loop;
  final bool startOnOpen;
  final int labels;
  final bool communityReferenceStyle;
  final String url;
  final Widget poster;

  /// The phone video viewer draws the controls itself (the scrubber, the
  /// control row, the AI chip and Save in its menu): with this set the clip
  /// is only the picture, and the viewer gets the player through it.
  final ViewerPlayerCallback? onViewerPlayer;

  /// With [onViewerPlayer]: the clip starts without sound.
  final bool muted;
  @override
  State<PostVideo> createState() => _PostVideoState();
}

class _PostVideoState extends State<PostVideo>
    with AutoplayTileState<PostVideo> {
  VideoPlayerController? _player;
  bool _failed = false;

  /// The player was started by autoplay (muted, looped, dropped off screen).
  bool _autoStarted = false;

  /// Autoplay wants this clip playing.
  bool _autoActive = false;

  /// Autoplay loaded the clip ahead and has not played it yet: the poster
  /// stays until it does.
  bool _loadedAhead = false;

  /// Autoplay could not load the clip: the poster stays, without an error
  /// the viewer never asked for.
  bool _autoFailed = false;

  /// The viewer paused the autoplaying clip: it stays paused until it has
  /// left the screen.
  bool _userPaused = false;
  bool _routeVisible = true;
  bool _resumeOnReturn = false;
  bool _muted = true;
  late ClipLink _link = ClipLink(widget.url, widget.freshLink);

  /// A new link is on its way.
  bool _linking = false;

  /// Bumped by whatever makes a pending link fetch stale.
  int _linkSerial = 0;
  ScrollPosition? _feedScroll;
  bool _visibilityCheckQueued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.onViewerPlayer != null) {
      final dock = VideoDockScope.maybeOf(context);
      if (dock != _dock) {
        _dock?.removeListener(_letGoIfDocked);
        _dock = dock?..addListener(_letGoIfDocked);
      }
    }
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ((!widget.startOnOpen && !widget.communityReferenceStyle) ||
            (ModalRoute.isCurrentOf(context) ?? true));
    if (visible == _routeVisible) return;
    _routeVisible = visible;
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    if (widget.onViewerPlayer != null) {
      // The viewer's controls listen to the player from outside this
      // subtree: change it after this build, not during it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && player == _player && visible == _routeVisible) {
          _followRoute(player, visible);
        }
      });
    } else {
      _followRoute(player, visible);
    }
  }

  /// The app's mini-player, which a viewer's clip can be handed to.
  VideoDock? _dock;

  /// The viewer docked this clip: the mini-player owns its player now, so
  /// nothing here pauses or disposes it any more.
  void _letGoIfDocked() {
    final player = _player;
    if (player == null || !(_dock?.holds(player) ?? false)) return;
    player.removeListener(_onPlayerValue);
    _player = null;
    _published = null;
    _resumeOnReturn = false;
    if (mounted) setState(() {});
  }

  /// Pauses the clip under another route and plays it on again on return.
  void _followRoute(VideoPlayerController player, bool visible) {
    if (!visible && player.value.isPlaying) {
      _resumeOnReturn = !_autoStarted && !widget.communityReferenceStyle;
      player.pause();
    } else if (visible && _resumeOnReturn) {
      _resumeOnReturn = false;
      player.play();
    }
  }

  bool _revealed = false;
  bool _downloading = false;
  late final _galleryAvailable = canSavePhotoToGallery();

  @override
  bool get joinsAutoplay =>
      !widget.startOnOpen && widget.previewController == null;

  @override
  AutoplayKind get autoplayKind => AutoplayKind.video;

  @override
  bool get canAutoplay =>
      autoplaySettingAllows &&
      widget.url.isNotEmpty &&
      (_revealed || VideoLabel.warnings(widget.labels).isEmpty) &&
      !_autoFailed &&
      !_userPaused;

  /// Only feed tiles that open the viewer on a tap: a tap on one never
  /// starts the clip here, so a clip loaded ahead is only ever played by
  /// autoplay.
  @override
  bool get canPreload =>
      _player == null &&
      !_linking &&
      widget.onOpen != null &&
      !widget.communityReferenceStyle;

  @override
  bool get hasAutoplayController =>
      _autoStarted && (_player != null || _linking);

  @override
  void preload() {
    if (!canPreload) return;
    _start(auto: true, ahead: true);
  }

  @override
  void setAutoplay(bool on) {
    _autoActive = on;
    final player = _player;
    if (!on) {
      if (player != null &&
          (player.value.isPlaying || player.value.isInitialized)) {
        unawaited(player.pause());
      }
      return;
    }
    if (_loadedAhead) setState(() => _loadedAhead = false);
    // The start waiting for its link reads what is wanted when it lands.
    if (_linking) return;
    if (player == null) {
      _start(auto: true);
    } else if (player.value.hasError) {
      _dropAutoPlayer(player, markFailed: false);
      _start(auto: true);
    } else if (player.value.isInitialized && !player.value.isPlaying) {
      if (_autoStarted && !widget.communityReferenceStyle) {
        unawaited(player.setVolume(_autoMuted ? 0 : 1));
      }
      unawaited(player.play());
    }
  }

  @override
  void release() {
    _userPaused = false;
    _autoFailed = false;
    _autoActive = false;
    _link.allowRetry();
    if (!_autoStarted) return;
    _linkSerial++;
    _linking = false;
    final player = _player;
    player?.removeListener(_onPlayerValue);
    setState(() {
      _player = null;
      _autoStarted = false;
      _loadedAhead = false;
    });
    if (player != null) unawaited(player.dispose());
  }

  void _onPlayerValue() {
    final player = _player;
    if (!mounted || player == null) return;
    // Platform lifecycle callbacks can restart playback while offstage.
    if (!_routeVisible && player.value.isPlaying) {
      unawaited(player.pause());
      return;
    }
    if (!player.value.hasError) return;
    unawaited(_playerFailed(player));
  }

  /// [player] will not play. Its link may have run out while the post was
  /// cached, so a new one is asked for and the clip carries on from where it
  /// was. Without one, an autoplayed clip stays its still and a tapped one
  /// offers a retry.
  Future<void> _playerFailed(VideoPlayerController player) async {
    if (!mounted || player != _player || _linking) return;
    if (_link.mayRenew) {
      final serial = ++_linkSerial;
      final at = player.value.position;
      _linking = true;
      final renewed = await _link.renew();
      if (!mounted || serial != _linkSerial) return;
      _linking = false;
      if (player != _player) return;
      if (renewed) {
        final auto = _autoStarted;
        final ahead = _loadedAhead;
        _discard(player);
        await _start(auto: auto, ahead: ahead, from: at, renewed: true);
        return;
      }
    }
    if (_autoStarted) {
      _dropAutoPlayer(player, markFailed: true, deferDispose: true);
    } else if (!player.value.isInitialized) {
      _discard(player);
      setState(() => _failed = true);
    }
    // A tapped clip that stopped part way keeps its "Try again".
  }

  /// Takes [player] out of the tile and disposes of it.
  void _discard(VideoPlayerController player) {
    player.removeListener(_onPlayerValue);
    if (_published == player) {
      _published = null;
      widget.onViewerPlayer?.call(player, false);
    }
    setState(() => _player = null);
    // Not while the player is still telling its listeners about the failure.
    unawaited(Future.microtask(player.dispose));
  }

  void _dropAutoPlayer(
    VideoPlayerController player, {
    required bool markFailed,
    bool deferDispose = false,
  }) {
    player.removeListener(_onPlayerValue);
    if (_player == player) {
      setState(() {
        _player = null;
        _autoStarted = false;
        _loadedAhead = false;
        if (markFailed) _autoFailed = true;
      });
      if (markFailed) autoplayChanged();
    }
    if (deferDispose) {
      unawaited(Future.microtask(player.dispose));
    } else {
      unawaited(player.dispose());
    }
  }

  bool get _autoMuted => autoplay?.muted.value ?? true;

  /// The viewer's own pause and play: an autoplaying clip they paused is not
  /// restarted by autoplay while it stays on screen.
  void _pause() {
    final player = _player;
    if (player == null) return;
    if (_autoStarted) {
      _userPaused = true;
      autoplayChanged();
    }
    player.pause();
  }

  void _play() {
    final player = _player;
    if (player == null) return;
    _userPaused = false;
    player.play();
  }

  void _toggleAutoMute() {
    final muted = autoplay?.muted;
    if (muted == null) return;
    muted.value = !muted.value;
    final player = _player;
    if (player != null && player.value.isInitialized) {
      player.setVolume(muted.value ? 0 : 1);
    }
  }

  @override
  void initState() {
    super.initState();
    if (VideoLabel.warnings(widget.labels).isEmpty &&
        (widget.startOnOpen || widget.previewController != null)) {
      _start();
    }
  }

  @override
  void didUpdateWidget(PostVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url) {
      if (_clipOf(widget.url) == _clipOf(oldWidget.url)) {
        // Signed again: what plays keeps playing, the next load takes the new
        // link, and a clip that had failed gets another go.
        if (!_linking) _link = ClipLink(widget.url, widget.freshLink);
        if (_failed || _autoFailed) {
          _failed = false;
          _autoFailed = false;
          autoplayChanged();
        }
        return;
      }
      final previous = _player;
      final published = _published;
      _player = null;
      _published = null;
      _failed = false;
      _autoFailed = false;
      _autoStarted = false;
      _loadedAhead = false;
      _userPaused = false;
      _resumeOnReturn = false;
      _linkSerial++;
      _linking = false;
      _link = ClipLink(widget.url, widget.freshLink);
      if (published != null) oldWidget.onViewerPlayer?.call(published, false);
      previous?.removeListener(_onPlayerValue);
      previous?.dispose();
      if ((_revealed || VideoLabel.warnings(widget.labels).isEmpty) &&
          (widget.startOnOpen || widget.previewController != null)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _player == null) _start();
        });
      } else {
        autoplayChanged();
      }
    }
  }

  static String _clipOf(String url) => stableMediaCacheKey(url) ?? url;

  /// [ahead]: autoplay is loading the clip before it plays it. [renewed]:
  /// the link was just fetched; [from]: where the clip had got to.
  Future<void> _start({
    bool auto = false,
    bool ahead = false,
    bool renewed = false,
    Duration from = Duration.zero,
  }) async {
    final previous = _player;
    if (previous != null && !previous.value.hasError) return;
    // The start under way is waiting for its link.
    if (_linking) return;
    if (!auto && !renewed) _link.allowRetry();
    final serial = ++_linkSerial;
    _linking = false;
    var loadAhead = ahead;
    // A player handed over (warmed or docked) brings its own link.
    if (!renewed && widget.previewController == null && _link.expired) {
      setState(() {
        _linking = true;
        _failed = false;
        _autoStarted = auto;
        _loadedAhead = ahead;
      });
      await _link.renew();
      if (!mounted || serial != _linkSerial) return;
      _linking = false;
      loadAhead = _loadedAhead;
    }
    final coordinator = autoplay;
    final url = _link.current;
    final player =
        (url == widget.url ? widget.previewController?.call() : null) ??
        (auto && coordinator != null
            ? coordinator.controllerFor(url)
            : widget.createController?.call(url) ??
                  VideoPlayerController.networkUrl(Uri.parse(url)));
    player.addListener(_onPlayerValue);
    setState(() {
      _player = player;
      _failed = false;
      _autoStarted = auto;
      _loadedAhead = loadAhead;
      if (!auto) _userPaused = false;
    });
    if (widget.communityReferenceStyle && _feedScroll == null) {
      final position = Scrollable.maybeOf(context)?.position;
      if (position != null) {
        _feedScroll = position..addListener(_queueVisibilityCheck);
      }
    }
    try {
      if (previous != null) await previous.dispose();
      if (!mounted || player != _player) return;
      // A clip taken back from the mini-player is already loaded.
      if (!player.value.isInitialized) {
        await initializeVideoOnce(player).timeout(const Duration(seconds: 30));
      }
      if (!mounted || player != _player) return;
      if (from > Duration.zero) await player.seekTo(from);
      if (!mounted || player != _player) return;
      // Network initialization may outlast the browser's tap activation.
      // Start inline playback muted and let the sound button unmute it.
      if (widget.loop || auto) await player.setLooping(true);
      if (!mounted || player != _player) return;
      if (widget.communityReferenceStyle) {
        await player.setVolume(_muted ? 0 : 1);
      } else if (auto) {
        await player.setVolume(_autoMuted ? 0 : 1);
      } else if (kIsWeb) {
        await player.setVolume(0);
      } else if (widget.onViewerPlayer != null) {
        await player.setVolume(widget.muted ? 0 : 1);
      }
      if (!mounted || player != _player) return;
      if (!auto) _publish(player);
      if (auto) {
        // Autoplay may have moved on while the clip loaded or while play()
        // was in flight on the platform channel.
        if (_autoActive && _routeVisible) {
          await player.play();
          if (!mounted || player != _player) return;
          if (!_autoActive) await player.pause();
        }
      } else if (_routeVisible &&
          (!widget.communityReferenceStyle || _visibleInFeed())) {
        await player.play();
      } else {
        _resumeOnReturn = !_autoStarted && !widget.communityReferenceStyle;
      }
    } catch (_) {
      await _playerFailed(player);
    }
  }

  /// The player handed to the viewer, if any.
  VideoPlayerController? _published;

  void _publish(VideoPlayerController player) {
    final callback = widget.onViewerPlayer;
    if (callback == null) return;
    final previous = _published;
    _published = player;
    if (previous != null && previous != player) callback(previous, false);
    callback(player, true);
  }

  @override
  void dispose() {
    _feedScroll?.removeListener(_queueVisibilityCheck);
    _dock?.removeListener(_letGoIfDocked);
    final published = _published;
    if (published != null) widget.onViewerPlayer?.call(published, false);
    _player?.removeListener(_onPlayerValue);
    _player?.dispose();
    super.dispose();
  }

  void _queueVisibilityCheck() {
    if (_visibilityCheckQueued || _player?.value.isPlaying != true) return;
    _visibilityCheckQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckQueued = false;
      if (mounted && !_visibleInFeed()) _player?.pause();
    });
  }

  bool _visibleInFeed() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    final bounds =
        viewport is RenderBox && viewport.attached && viewport.hasSize
        ? viewport.localToGlobal(Offset.zero) & viewport.size
        : Offset.zero & MediaQuery.sizeOf(context);
    return bounds.overlaps(box.localToGlobal(Offset.zero) & box.size);
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    final player = _player;
    if (player != null && player.value.isInitialized) {
      player.setVolume(_muted ? 0 : 1);
    }
  }

  Widget _communityPlayer([
    VideoPlayerController? player,
    VideoPlayerValue? value,
  ]) {
    final playing = value?.isPlaying ?? false;
    final ready = value?.isInitialized ?? false;
    final failed = _failed || (value?.hasError ?? false);
    return _CommunityVideoPlayer(
      picture: ready && !failed
          ? ColoredBox(
              color: AppColors.photoBackground,
              child: Center(
                child: AspectRatio(
                  aspectRatio: value!.aspectRatio,
                  child: VideoPlayer(player!),
                ),
              ),
            )
          : widget.poster,
      duration: ready && !failed ? value!.duration : null,
      muted: _muted,
      onMute: _toggleMute,
      playing: playing,
      loading: _linking || (player != null && !ready && !failed),
      failed: failed,
      onPlay: failed || player == null
          ? _start
          : playing
          ? _pause
          : _play,
    );
  }

  @override
  Widget build(BuildContext context) {
    watchAutoplay(context);
    final warnings = VideoLabel.warnings(widget.labels);
    if (warnings.isNotEmpty && !_revealed) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Sensitive video'),
                Text(
                  warnings.map((label) => label.label).join(' · '),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _revealed = true);
                    // Opened in the viewer, the clip starts as it would have
                    // on open had it not been sensitive: there is no play
                    // glyph to ask for it. A feed tile follows autoplay.
                    if (_player == null &&
                        (widget.startOnOpen ||
                            widget.previewController != null)) {
                      _start();
                    }
                    autoplayChanged();
                  },
                  child: const Text('Show video'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final player = _buildPlayer(context);
    // The viewer draws the AI chip and offers Save itself.
    if (widget.onViewerPlayer != null) return player;
    final ai = widget.labels & VideoLabel.ai.bit != 0;
    final downloadable = widget.labels & kAllowVideoDownload != 0;
    if (!ai && !downloadable) return player;
    return Stack(
      fit: StackFit.expand,
      children: [
        player,
        if (ai)
          const PositionedDirectional(
            top: 8,
            start: 8,
            child: IgnorePointer(
              child: Material(
                color: AppColors.mediaDisclosureBackground,
                borderRadius: BorderRadius.all(Radius.circular(AppRadius.xs)),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Made with AI',
                    style: TextStyle(color: AppColors.onPhotoBackground),
                  ),
                ),
              ),
            ),
          ),
        if (downloadable)
          PositionedDirectional(
            top: 4,
            end: 4,
            child: FutureBuilder<bool>(
              future: _galleryAvailable,
              builder: (context, available) => available.data == true
                  ? IconButton.filledTonal(
                      tooltip: 'Save video to gallery',
                      onPressed: _downloading ? null : _download,
                      icon: _downloading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_outlined),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }

  Future<void> _download() async {
    setState(() => _downloading = true);
    var message = 'Saved to gallery.';
    try {
      if (_link.expired) await _link.renew();
      await downloadVideoToGallery(_link.current);
    } catch (_) {
      message = 'Could not save the video to your gallery.';
    }
    if (!mounted) return;
    setState(() => _downloading = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildPlayer(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // A clip loaded ahead shows as not started until autoplay plays it.
    final player = _loadedAhead ? null : _player;
    if (widget.communityReferenceStyle) {
      return player == null
          ? _communityPlayer()
          : ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: player,
              builder: (_, value, _) => _communityPlayer(player, value),
            );
    }
    if (player != null && _autoStarted && widget.onOpen != null) {
      return _autoplayView(player, colors);
    }
    if (player == null) {
      final label = _failed ? 'Retry video' : 'Play video';
      return Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          child: InkWell(
            onTap: widget.onOpen ?? _start,
            child: Stack(
              fit: StackFit.expand,
              children: [
                widget.poster,
                if (_linking && !_autoStarted)
                  const Center(child: CircularProgressIndicator()),
                // No play glyph over a feed video (as in Telegram): the still
                // is the tile, "Play video" is its label. Only a clip that
                // failed to start shows its retry mark.
                if (_failed)
                  Center(
                    child: CircleAvatar(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.onPrimary,
                      child: const Icon(Icons.refresh),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: player,
      builder: (context, value, _) {
        if (value.hasError) {
          return Center(
            child: TextButton(
              onPressed: _start,
              child: const Text('Video unavailable. Try again'),
            ),
          );
        }
        if (!value.isInitialized) {
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.poster,
              const Center(child: CircularProgressIndicator()),
            ],
          );
        }
        if (widget.onViewerPlayer != null) {
          return ColoredBox(
            color: AppColors.photoBackground,
            child: Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio,
                child: VideoPlayer(player),
              ),
            ),
          );
        }
        return ColoredBox(
          color: widget.loop ? AppColors.photoBackground : colors.surface,
          child: Stack(
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: value.aspectRatio,
                  child: VideoPlayer(player),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: ColoredBox(
                  color: widget.loop
                      ? AppPalette.photoScrim
                      : colors.surfaceContainerHigh,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: value.isPlaying ? 'Pause video' : 'Play video',
                        color: colors.onSurface,
                        onPressed: value.isPlaying ? _pause : _play,
                        icon: Icon(
                          value.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                      Expanded(
                        child: VideoProgressIndicator(
                          player,
                          allowScrubbing: true,
                          // The viewer's bar in X's greys (not the default
                          // red).
                          colors: widget.loop
                              ? const VideoProgressColors(
                                  playedColor: AppVideoViewer.scrubPlayed,
                                  bufferedColor: AppVideoViewer.scrubBuffered,
                                  backgroundColor: AppVideoViewer.scrubTrack,
                                )
                              : const VideoProgressColors(),
                        ),
                      ),
                      IconButton(
                        tooltip: value.volume == 0
                            ? 'Unmute video'
                            : 'Mute video',
                        color: colors.onSurface,
                        onPressed: () =>
                            player.setVolume(value.volume == 0 ? 1 : 0),
                        icon: Icon(
                          value.volume == 0
                              ? Icons.volume_off
                              : Icons.volume_up,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// An autoplaying feed clip: the picture fills the frame (as the poster
  /// did), a tap opens the viewer, the time left shows at the start corner
  /// and the sound button at the end corner.
  Widget _autoplayView(VideoPlayerController player, ColorScheme colors) {
    final muted = autoplay?.muted;
    const chip = BoxDecoration(
      color: AppColors.mediaDisclosureBackground,
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.xs)),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Tooltip(
          message: 'Play video',
          child: Semantics(
            button: true,
            label: 'Play video',
            child: InkWell(
              onTap: widget.onOpen,
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: player,
                builder: (context, value, _) {
                  final ready =
                      value.isInitialized &&
                      !value.hasError &&
                      !value.size.isEmpty;
                  final left = value.duration - value.position;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      widget.poster,
                      if (ready)
                        ClipRect(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox.fromSize(
                              size: value.size,
                              child: VideoPlayer(player),
                            ),
                          ),
                        ),
                      if (ready && value.duration > Duration.zero)
                        PositionedDirectional(
                          start: 8,
                          bottom: 8,
                          child: ExcludeSemantics(
                            child: DecoratedBox(
                              decoration: chip,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Text(
                                  videoClock(
                                    left.isNegative ? Duration.zero : left,
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.onPhotoBackground,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (muted != null)
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: muted,
              builder: (_, isMuted, _) => IconButton(
                tooltip: isMuted ? 'Unmute video' : 'Mute video',
                onPressed: _toggleAutoMute,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.mediaDisclosureBackground,
                  foregroundColor: AppColors.onPhotoBackground,
                  iconSize: 18,
                  minimumSize: const Size.square(AppSpacing.minTapTarget),
                ),
                icon: Icon(isMuted ? Icons.volume_off : Icons.volume_up),
              ),
            ),
          ),
      ],
    );
  }
}

/// 0:07, 1:04, 12:30.
String videoClock(Duration d) {
  final seconds = d.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
