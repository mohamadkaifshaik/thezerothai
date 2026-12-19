import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../media/media_link.dart';
import 'picture_in_picture.dart';

/// A clip playing in the mini-player, with where it came from so Expand
/// can open the viewer on it again.
@immutable
class DockedVideo {
  const DockedVideo({
    required this.player,
    required this.postId,
    required this.index,
    required this.url,
    this.freshLink,
    this.createController,
  });

  final VideoPlayerController player;

  /// Gets a new link when [url] runs out in the window.
  final FreshLink? freshLink;
  final VideoPlayerController Function(String url)? createController;
  final String postId;

  /// The clip's place in the post's media.
  final int index;
  final String url;

  /// Whether this is clip [index] of [postId]. Clips are matched by place,
  /// not [url]: media links are signed and change when a post is fetched
  /// again.
  bool isClip(String postId, int index) =>
      this.postId == postId && this.index == index;
}

/// The app's mini-player (X's "dock"): the viewer hands its playing clip
/// here and closes, and the clip keeps playing in a small window over every
/// screen ([VideoDockOverlay]) until it is closed or expanded back into the
/// viewer. It owns the player while docked.
///
/// Only one clip is docked at a time. The window hides while a viewer is
/// open; a viewer opened on another clip closes it. While it shows, feed
/// autoplay holds its clips ([FeedAutoplay.suspended]), and on Android
/// leaving the app moves it into picture-in-picture ([pip]).
class VideoDock extends ChangeNotifier {
  VideoDock({PictureInPicture? pip}) : pip = pip ?? PictureInPicture() {
    this.pip
      ..onDismissed = close
      ..active.addListener(notifyListeners);
  }

  final PictureInPicture pip;

  DockedVideo? _docked;
  DockedVideo? get docked => _docked;

  int _viewers = 0;
  bool _suspended = false;

  /// Keep position and ownership. The user can resume from the mini-player.
  void setSuspended(bool suspended) {
    if (_suspended == suspended) return;
    _suspended = suspended;
    if (suspended) _onPlayer();
  }

  /// The window is on screen: a clip is docked and no viewer covers it.
  bool get shown => _docked != null && _viewers == 0;

  /// Takes over [video]'s player (a clip docked before is closed).
  void dock(DockedVideo video) {
    final previous = _docked;
    if (previous != null && previous.player != video.player) {
      _release(previous, dispose: true);
    }
    _docked = video;
    _link = ClipLink(video.url, video.freshLink);
    if (_suspended) unawaited(video.player.pause());
    _at = video.player.value.position;
    video.player.addListener(_onPlayer);
    // The window loops its clip; the viewer moves on instead.
    unawaited(video.player.setLooping(true));
    _changed();
  }

  /// Whether [player] is the docked one (its old owner must let it go).
  bool holds(VideoPlayerController player) => _docked?.player == player;

  /// Hands the docked player back to a viewer opening clip [index] of
  /// [postId], or null when another clip (or none) is docked. The caller
  /// owns it from then on.
  VideoPlayerController? take(String postId, int index) {
    final docked = _docked;
    if (docked == null || !docked.isClip(postId, index)) return null;
    _docked = null;
    _release(docked, dispose: false);
    unawaited(docked.player.setLooping(false));
    _changed();
    return docked.player;
  }

  /// A viewer opened on clip [index] of [postId]: the window hides, and
  /// closes unless it holds that clip (the viewer then takes it).
  void viewerOpened(String postId, int index) {
    _viewers++;
    final docked = _docked;
    if (docked != null && !docked.isClip(postId, index)) {
      close();
    } else {
      _changed();
    }
  }

  void viewerClosed() {
    _viewers = math.max(0, _viewers - 1);
    _changed();
  }

  /// Stops and drops the docked clip.
  void close() {
    final docked = _docked;
    if (docked == null) return;
    _docked = null;
    _release(docked, dispose: true);
    _changed();
  }

  ClipLink? _link;

  /// Where the docked clip last was: a failed player forgets it.
  Duration _at = Duration.zero;
  bool _reviving = false;

  void _onPlayer() {
    final value = _docked?.player.value;
    if (_suspended && value?.isPlaying == true) {
      unawaited(_docked!.player.pause());
    } else if (value != null && value.hasError) {
      unawaited(_revive());
    } else if (value != null) {
      _at = value.position;
    }
    _syncPip();
  }

  /// The docked clip's link ran out: it plays on from a new one.
  Future<void> _revive() async {
    final video = _docked;
    final link = _link;
    if (video == null || link == null || _reviving || !link.mayRenew) return;
    _reviving = true;
    try {
      if (!await link.renew() || _docked != video || _disposed) return;
      final create =
          video.createController ??
          (url) => VideoPlayerController.networkUrl(Uri.parse(url));
      final player = create(link.current);
      try {
        await player.initialize();
        await player.setLooping(true);
        await player.setVolume(video.player.value.volume);
        await player.seekTo(_at);
        if (!_suspended) await player.play();
        if (_suspended && player.value.isPlaying) await player.pause();
        // Closed or taken back while the new clip was starting.
        if (_docked != video || _disposed) {
          await player.dispose();
          return;
        }
      } on Object {
        await player.dispose();
        return;
      }
      _release(video, dispose: true);
      _docked = DockedVideo(
        player: player,
        postId: video.postId,
        index: video.index,
        url: link.current,
        freshLink: video.freshLink,
        createController: video.createController,
      );
      player.addListener(_onPlayer);
      _changed();
    } finally {
      _reviving = false;
    }
  }

  void _release(DockedVideo video, {required bool dispose}) {
    video.player.removeListener(_onPlayer);
    if (dispose) unawaited(video.player.dispose());
  }

  bool _notifyQueued = false;
  bool _disposed = false;

  /// Tells the window and the feed. A viewer opens and closes (and takes
  /// its clip back) while the tree is being built or torn down, when
  /// nothing above it may rebuild: then after the frame.
  void _changed() {
    _syncPip();
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      notifyListeners();
      return;
    }
    if (_notifyQueued) return;
    _notifyQueued = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _notifyQueued = false;
        if (!_disposed) notifyListeners();
      })
      ..ensureVisualUpdate();
  }

  /// Picture-in-picture on leaving the app only while the window plays.
  void _syncPip() {
    final value = _docked?.player.value;
    final on =
        value != null &&
        !_suspended &&
        _viewers == 0 &&
        value.isInitialized &&
        value.isPlaying;
    unawaited(
      pip.setAutoEnter(enabled: on, aspect: value?.size ?? const Size(16, 9)),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    final docked = _docked;
    _docked = null;
    if (docked != null) _release(docked, dispose: true);
    pip
      ..active.removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }
}

/// Puts the app's [VideoDock] above every route.
class VideoDockScope extends InheritedNotifier<VideoDock> {
  const VideoDockScope({
    super.key,
    required VideoDock dock,
    required super.child,
  }) : super(notifier: dock);

  /// The dock without listening to it (callbacks, `initState`).
  static VideoDock? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<VideoDockScope>()?.notifier;

  /// The dock, rebuilding [context] when it changes.
  static VideoDock? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VideoDockScope>()?.notifier;
}
