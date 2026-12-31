import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart' hide VideoScrubber;

import '../../../../shared/widgets/post/card/post_content_label_badge.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../rankings/data/content_signal_reporter.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/media/media_link.dart';
import '../../../../shared/widgets/post/media/feed_autoplay.dart';
import '../../../../shared/widgets/post/media/post_video.dart';
import '../../../../shared/widgets/post/media/video_dock.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/app_side_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../../../engagement/domain/engagement_feature_flag.dart';
import '../../../media/data/image/photo_gallery.dart';
import '../../../media/domain/processed_image.dart';
import '../../../media/domain/video_edit.dart';
import '../../../moderation/domain/reports_feature_flag.dart';
import '../../../moderation/presentation/report_sheet.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../search/data/search_repository.dart';
import '../../../search/presentation/bloc/trending_paged_cubit.dart';
import '../../../settings/presentation/bloc/data_usage_cubit.dart';
import '../shared/loaded_post.dart';
import '../thread/post_detail_screen.dart';
import 'browser_full_screen.dart';
import 'photo_bottom_panel.dart';
import 'video_scrubber.dart';
import 'viewer_display_mode.dart';
import 'viewer_menu.dart';
import 'viewer_post_pane.dart';
import 'viewer_wide_chrome.dart';

typedef _Clip = ({String postId, int index});

Iterable<_Clip> _clips(pb.PostView view) sync* {
  for (var i = 0; i < view.post.media.length; i++) {
    final media = view.post.media[i];
    if (media.contentType == kVideoContentType && media.url.isNotEmpty) {
      yield (postId: view.post.postId, index: i);
    }
  }
}

class _VideoFeed extends PagedTrendingCubit<List<_Clip>> {
  _VideoFeed(this.repository, this.seed)
    : super(seed, maxCalls: 3, wantedPerMore: 3);

  final SearchRepository? repository;
  final List<_Clip> seed;

  @override
  Future<SearchPostsPage> fetchPage(String? token) =>
      repository!.exploreMedia(pageToken: token);

  @override
  List<_Clip> buildState(
    PagedSnapshot snapshot,
    List<List<pb.PostView>> pages,
  ) => {
    ...seed,
    if (snapshot.status != PagedStatus.unavailable)
      for (final page in pages)
        for (final view in page) ..._clips(view),
  }.toList();

  @override
  int visibleCount(List<List<pb.PostView>> pages) =>
      buildState(const PagedSnapshot(), pages).length - seed.length;
}

/// Whether the video viewer draws X's phone layout: a phone in either
/// orientation (its short side under 600 dp; a landscape phone is wider than
/// 600 dp but never desktop wide). Tablets and desktop keep the header and
/// the inline controls.
bool videoViewerPhoneLayout(Size size) =>
    size.shortestSide < AppBreakpoints.mobile &&
    size.longestSide < AppBreakpoints.desktop;

/// The band over the control row that takes the scrubber's drags (its bar is
/// drawn along the band's bottom edge, on the row). Kept short so the
/// panel's action row sits close above the bar, as X's does; the 12 dp pill
/// a drag draws still fits in it.
const double _kScrubBand = 16;

/// Opens at the tapped clip, then pages vertically through available videos.
///
/// On a phone ([videoViewerPhoneLayout]) it is X's video viewer: the clip
/// fills the stage, the post's panel (no reply bar) sits over its bottom with
/// the page, and the More button, the scrubber and the control row (play,
/// time, speed, sound) stay put while the pages turn. A tap on the clip
/// hides or shows all of them ([chrome], shared with the screen's back
/// button; the status bar stays). A long press plays at 2x while held. At
/// the end of a clip the next one starts (Auto-advance, on by default); the
/// last one loops.
///
/// A landscape clip has X's full-screen button: the phone turns to landscape
/// with the bars hidden, the panel lies along the bottom (author and caption
/// beside the actions), play, the scrubber and the time below it, and the
/// pill at the top right holds speed, sound, exit, mini-player and More.
/// Exit (or Back) turns it to portrait; closing the viewer gives back the
/// orientation and the bars. The mini-player button hands the clip to the
/// app's [VideoDock] and closes the viewer; Expand there opens it again on
/// the same player.
///
/// Wider windows have the same controls in a row under the clip, More
/// options as a menu, and beside it the post with its replies and the next
/// video ([ViewerPostPane]). A click plays and pauses. Full screen fills the
/// window (a browser gives the whole screen) with the controls over the
/// clip; they fade while it plays and the pointer rests.
class PostVideoViewer extends StatefulWidget {
  const PostVideoViewer({
    super.key,
    required this.view,
    required this.index,
    required this.nearbyVideos,
    required this.discoveryEnabled,
    required this.onClose,
    this.chrome,
    this.createController,
    this.preloadedController,
    this.onFullScreen,
    this.label,
    this.pager,
  });
  final pb.PostView view;
  final int index;
  final VoidCallback onClose;
  final bool discoveryEnabled;
  final Map<String, List<int>> nearbyVideos;

  /// The controls are shown; the screen's back button fades with it. The
  /// viewer keeps its own when null.
  final ValueNotifier<bool>? chrome;

  /// Makes each clip's player instead of the network one (tests).
  @visibleForTesting
  final VideoPlayerController Function(String url)? createController;

  /// Optional pre-warmed controller for the initial clip (handed over by an
  /// enclosing vertical pager such as `ExploreFeedViewerScreen`). Returning
  /// null falls back to creating a fresh controller.
  final VideoPlayerController? Function()? preloadedController;

  /// Full screen began or ended on a wide window: the screen takes its Close
  /// away meanwhile.
  final ValueChanged<bool>? onFullScreen;

  /// Stands in the top row in place of "Videos" on tablets and desktop
  /// (which Explore feed the post came from).
  final Widget? label;

  /// The posts before and after, for a viewer inside another (Explore's):
  /// the arrows and the up and down keys turn to them.
  final ViewerPager? pager;

  @override
  State<PostVideoViewer> createState() => _PostVideoViewerState();
}

/// A choice of More options.
enum _VideoMore {
  autoAdvance('Auto-advance', DzIcons.playNext),
  viewPost('View post', DzIcons.open),
  save('Save video', DzIcons.download),
  report('Report post', DzIcons.flag);

  const _VideoMore(this.label, this.icon);
  final String label;
  final DzIconData icon;
}

/// The next clip's player, loading ahead of its page.
class _WarmClip {
  _WarmClip(this.clip, this.player);

  final _Clip clip;
  final VideoPlayerController player;

  /// It could not load: its page makes a fresh one instead.
  bool failed = false;
}

class _PostVideoViewerState extends State<PostVideoViewer> {
  /// Reports a clip watched to 85% for the creator's regional ranking.
  late final ContentSignalReporter? _signals = ContentSignalReporter.maybeOf(
    context,
  );
  late final _VideoFeed _feed;
  final _pages = PageController();
  var _current = 0;

  ValueNotifier<bool>? _ownChrome;
  ValueNotifier<bool> get _chrome =>
      widget.chrome ?? (_ownChrome ??= ValueNotifier(true));

  /// The current page's player once it is ready; null between pages. Every
  /// action goes to this one, never to a player that has gone.
  VideoPlayerController? _player;

  /// What the controls draw: [_player], set after the frame (a page's clip
  /// hands its player back while it is being disposed).
  final _shown = ValueNotifier<VideoPlayerController?>(null);

  /// Where a scrubber drag would seek to; null when not dragging.
  final _scrub = ValueNotifier<Duration?>(null);

  bool _disposed = false;
  bool _enabled = true;
  int _intent = 0;

  bool _canResume(VideoPlayerController player, int intent) =>
      mounted &&
      !_disposed &&
      _enabled &&
      identical(_player, player) &&
      intent == _intent;

  /// Phones: the next clip's player, loading muted and paused while this
  /// one plays, so a swipe starts it at once instead of after a network
  /// round trip and a buffer. One at a time.
  _WarmClip? _warm;
  ({_Clip clip, pb.PostView view})? _wantWarm;
  bool _warmQueued = false;

  /// The chosen speed; [_holding] plays at [AppVideoViewer.holdSpeed] over it.
  double _speed = 1;
  bool _holding = false;

  /// The time label shows the time left ("-0:30"), else "0:46 / 1:54".
  /// Null until it is tapped: a phone starts with the time left.
  bool? _timeLeft;
  bool _autoAdvance = true;

  /// The current clip's end was handled (moved on, or started again).
  bool _ended = false;

  /// Clips start without sound: the feed's choice ([FeedAutoplay.muted]:
  /// muted until the viewer unmutes one, then on for the next ones too).
  late bool _muted;

  /// The orientation at the last build, so turning to landscape hides the
  /// chrome (the panel would cover most of the clip).
  bool? _landscape;

  /// Full screen is on (the phone held in landscape, the bars hidden).
  bool _fullScreen = false;
  final _display = ViewerDisplayMode();

  /// Tablets and desktop: the post is beside the clip.
  bool _showPost = true;

  /// The next clip and its post, once its page has loaded it.
  ({_Clip clip, pb.PostView view})? _next;

  /// Full screen on a wide window: fades the controls when the pointer
  /// rests.
  Timer? _idle;

  /// Stops listening for the browser leaving full screen by itself.
  VoidCallback? _stopListening;

  /// Keeps the clip's player when the picture moves in the tree (full
  /// screen, a window crossing a width).
  final _pictures = <_Clip, GlobalKey>{};

  /// The app's mini-player; null without one (tests, embeds).
  VideoDock? _dock;
  bool _countedOpen = false;

  /// The post and clip on the current page, for the More options sheet.
  pb.PostView? _currentView;
  int _currentIndex = -1;

  /// This device can save a video.
  bool _canSave = false;

  @override
  void initState() {
    super.initState();
    final seed = {
      (postId: widget.view.post.postId, index: widget.index),
      ..._clips(widget.view),
      for (final entry in widget.nearbyVideos.entries)
        for (final index in entry.value) (postId: entry.key, index: index),
    }.toList();
    _feed = _VideoFeed(
      widget.discoveryEnabled ? context.read<SearchRepository>() : null,
      seed,
    );
    if (widget.discoveryEnabled) _feed.start();
    _muted =
        kIsWeb || (FeedAutoplayScope.maybeOf(context)?.muted.value ?? false);
    _dock = VideoDockScope.maybeOf(context);
    _dock?.viewerOpened(widget.view.post.postId, widget.index);
    _countedOpen = _dock != null;
    unawaited(_readCanSave());
  }

  Future<void> _readCanSave() async {
    final canSave = await canSavePhotoToGallery().catchError(
      (Object _) => false,
    );
    if (mounted && canSave) setState(() => _canSave = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Free the preloaded next-clip decoder as soon as the viewer route is
    // covered or begins popping back to the feed.
    _enabled = TickerMode.valuesOf(context).enabled;
    if (!_enabled || !(ModalRoute.isCurrentOf(context) ?? true)) {
      _intent++;
      _dropWarm();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _player?.removeListener(_tick);
    _pages.dispose();
    _feed.close();
    _dropWarm();
    _shown.dispose();
    _scrub.dispose();
    _keys.dispose();
    _ownChrome?.dispose();
    if (_countedOpen) _dock?.viewerClosed();
    _leaveBrowserFullScreen();
    _idle?.cancel();
    _display.release();
    super.dispose();
  }

  /// A page's clip is ready ([live]) or going away.
  void _onPlayer(VideoPlayerController player, bool live) {
    if (live) {
      _player?.removeListener(_tick);
      _player = player;
      _ended = false;
      player.addListener(_tick);
      unawaited(
        player.setPlaybackSpeed(_holding ? AppVideoViewer.holdSpeed : _speed),
      );
    } else if (_player == player) {
      player.removeListener(_tick);
      _player = null;
    } else {
      return;
    }
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (!_disposed) _shown.value = _player;
      })
      ..ensureVisualUpdate();
  }

  /// At the end of a clip: the next one (Auto-advance), else this one again.
  void _tick() {
    if (!_enabled) return;
    final player = _player;
    if (player == null) return;
    final value = player.value;
    if (ContentSignalReporter.reachedWatchThreshold(
          value.position,
          value.duration,
        ) &&
        _current < _feed.state.length) {
      _signals?.videoWatched(_feed.state[_current].postId);
    }
    if (!player.value.isCompleted) {
      _ended = false;
      return;
    }
    if (_ended) return;
    _ended = true;
    if (_autoAdvance && _current + 1 < _feed.state.length) {
      _move(1);
      return;
    }
    final intent = ++_intent;
    // After the plugin's own pause and seek to the end.
    unawaited(
      player.pause().then((_) async {
        if (!_canResume(player, intent)) return;
        await player.seekTo(Duration.zero);
        if (_canResume(player, intent)) await player.play();
      }),
    );
  }

  void _pageChanged(int i) {
    final clips = _feed.state;
    final warm = _warm;
    // Kept only for the page swiped to (it takes it) or the one after.
    if (warm != null &&
        warm.clip != clips.elementAtOrNull(i) &&
        warm.clip != clips.elementAtOrNull(i + 1)) {
      _dropWarm();
    }
    _player?.removeListener(_tick);
    _player = null;
    _holding = false;
    _shown.value = null;
    _scrub.value = null;
    setState(() => _current = i);
    if (i >= _feed.state.length - 3) _feed.loadMore();
  }

  void _move(int delta) {
    final page = _current + delta;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  /// The clip before or after, else the enclosing viewer's post (not from
  /// full screen, which belongs to this one).
  VoidCallback? get _previous => _current > 0
      ? () => _move(-1)
      : _fullScreen
      ? null
      : widget.pager?.previous;
  VoidCallback? get _following => _current + 1 < _feed.state.length
      ? () => _move(1)
      : _fullScreen
      ? null
      : widget.pager?.next;

  void _toggleChrome() => _chrome.value = !_chrome.value;

  /// Full screen on a wide window: the pointer moved or a control was used.
  void _wake() {
    if (!_fullScreen) return;
    _chrome.value = true;
    _idle?.cancel();
    _idle = Timer(AppVideoViewer.idle, () {
      if (_disposed || !_fullScreen || _scrub.value != null) return;
      // Somebody who moves between the controls with a screen reader needs
      // longer than any idle time.
      if (!mounted || MediaQuery.accessibleNavigationOf(context)) return;
      if (_player?.value.isPlaying ?? false) _chrome.value = false;
    });
  }

  /// A click plays and pauses; a finger in full screen shows and hides the
  /// controls, as on a phone.
  void _tapWide(TapUpDetails details) {
    if (_fullScreen && details.kind == PointerDeviceKind.touch) {
      _chrome.value ? _toggleChrome() : _wake();
      return;
    }
    unawaited(_playPause());
    _wake();
  }

  /// Seeks [seconds] on (the arrow keys).
  Future<void> _seekBy(int seconds) async {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    _wake();
    await player.seekTo(steppedPosition(player.value, seconds));
  }

  KeyEventResult _onKey(KeyEvent event, {required bool phone}) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_fullScreen && !phone) {
        unawaited(_exitFullScreen());
      } else {
        _display.dismiss(widget.onClose);
      }
      return KeyEventResult.handled;
    }
    if (viewerIsTyping) return KeyEventResult.ignored;
    final VoidCallback? action = switch (key) {
      LogicalKeyboardKey.arrowUp => _previous,
      LogicalKeyboardKey.arrowDown => _following,
      LogicalKeyboardKey.arrowLeft when !phone => () => unawaited(_seekBy(-5)),
      LogicalKeyboardKey.arrowRight when !phone => () => unawaited(_seekBy(5)),
      // A button that has the focus keeps its Space.
      LogicalKeyboardKey.space when !phone && _keys.hasPrimaryFocus =>
        () => unawaited(_playPause()),
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  late final _keys = FocusNode(debugLabel: 'video viewer');

  void _hold(bool on) {
    if (on == _holding) return;
    setState(() => _holding = on);
    unawaited(
      _player?.setPlaybackSpeed(on ? AppVideoViewer.holdSpeed : _speed),
    );
  }

  void _nextSpeed() {
    const speeds = AppVideoViewer.speeds;
    final next = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    setState(() => _speed = next);
    if (!_holding) unawaited(_player?.setPlaybackSpeed(next));
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    FeedAutoplayScope.maybeOf(context)?.muted.value = _muted;
    unawaited(_player?.setVolume(_muted ? 0 : 1));
  }

  Future<void> _playPause() async {
    final player = _player;
    if (player == null) return;
    final value = player.value;
    final intent = ++_intent;
    if (value.isPlaying) {
      await player.pause();
      return;
    }
    if (value.isCompleted) await player.seekTo(Duration.zero);
    if (_canResume(player, intent)) await player.play();
  }

  /// A context under the viewer's `appViewerTheme` (this State's own
  /// [context] is above it), for the sheets the viewer opens itself: they
  /// capture its theme and are the viewers' black in a light app too.
  final _themed = GlobalKey();

  BuildContext get _sheetContext => _themed.currentContext ?? context;

  /// What More options offers for the clip on screen.
  List<_VideoMore> _moreFor(pb.PostView view) {
    final media = view.post.media.elementAtOrNull(_currentIndex);
    final author = view.post.author;
    return [
      _VideoMore.autoAdvance,
      _VideoMore.viewPost,
      if (_canSave &&
          media != null &&
          media.videoLabels & kAllowVideoDownload != 0)
        _VideoMore.save,
      if (featureEnabledSnapshot(context, kFeatureReports) &&
          author.userId.isNotEmpty &&
          !isUnavailableUserId(author.userId) &&
          author.userId != context.read<OnboardingBloc>().state.myUserId)
        _VideoMore.report,
    ];
  }

  /// A phone's More options: a sheet.
  Future<void> _openMore() async {
    final view = _currentView;
    if (view == null) return;
    final action = await showAppSheet<_VideoMore>(
      context: _sheetContext,
      semanticLabel: 'More options',
      // The viewers' black, from `appViewerTheme` above [_sheetContext].
      material: const MaterialSheetOptions(
        showDragHandle: true,
        useSafeArea: true,
      ),
      builder: (_) =>
          _MoreSheet(options: _moreFor(view), autoAdvance: _autoAdvance),
    );
    if (mounted && action != null) await _runMore(action, view);
  }

  Future<void> _runMore(_VideoMore action, pb.PostView view) async {
    switch (action) {
      case _VideoMore.autoAdvance:
        setState(() => _autoAdvance = !_autoAdvance);
      case _VideoMore.viewPost:
        context.go(AppRouter.postPath(view.post.postId));
      case _VideoMore.save:
        final media = view.post.media.elementAtOrNull(_currentIndex);
        if (media != null) await _save(media.url);
      case _VideoMore.report:
        await showReportSheet(
          _sheetContext,
          targetType: ReportTargetType.REPORT_TARGET_TYPE_POST,
          targetId: view.post.postId,
          subject: "@${view.post.author.handle}'s post",
        );
    }
  }

  /// Tablets and desktop: the same choices as a menu.
  Widget _moreMenu() {
    final view = _currentView;
    return ViewerMenu(
      entries: [
        if (view != null)
          for (final option in _moreFor(view))
            (
              label: option.label,
              icon: DzIcon(option.icon),
              state: option == _VideoMore.autoAdvance
                  ? (_autoAdvance ? 'On' : 'Off')
                  : null,
              onTap: () => unawaited(_runMore(option, view)),
            ),
      ],
    );
  }

  Future<void> _save(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var message = 'Saved to gallery.';
    try {
      await downloadVideoToGallery(url);
    } on Object {
      message = 'Could not save the video to your gallery.';
    }
    messenger.showAppSnack(message);
  }

  /// The clip's player: the mini-player's when it holds this clip (Expand),
  /// else the one warmed ahead for it, else a test's, else the clip makes its
  /// own.
  VideoPlayerController Function()? _controllerFor(
    pb.PostView view,
    int index,
  ) {
    final url = view.post.media[index].url;
    final create = widget.createController;
    final dock = _dock;
    final postId = view.post.postId;
    final clip = (postId: postId, index: index);
    // A retry asks again: by then the warm one is taken, so a fresh one.
    VideoPlayerController fresh() =>
        create?.call(url) ?? VideoPlayerController.networkUrl(Uri.parse(url));
    if (dock != null && (dock.docked?.isClip(postId, index) ?? false)) {
      return () => dock.take(postId, index) ?? fresh();
    }
    if (_warm?.clip == clip) return () => _takeWarm(clip) ?? fresh();
    // The clip renews a link that has run out before it makes its player.
    if (mediaLinkExpired(url, margin: kMediaLinkMargin)) return null;
    final preloaded = widget.preloadedController;
    if (preloaded != null &&
        postId == widget.view.post.postId &&
        index == widget.index) {
      return () => preloaded() ?? fresh();
    }
    return create == null ? null : () => create(url);
  }

  /// Settings > Data usage allow loading a clip before it is watched: enabled
  /// on both Wi-Fi and mobile data, suppressed only under Data saver or before
  /// the saved choices are read.
  bool get _mayWarm {
    final usage = context.read<DataUsageCubit?>();
    return usage != null && usage.state.loaded && !usage.state.dataSaver;
  }

  /// The page after the current one has its post: warm its clip after this
  /// frame (builds only note it).
  void _noteNext(_Clip clip, pb.PostView view) {
    if (_next?.clip != clip) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && _next?.clip != clip) {
          setState(() => _next = (clip: clip, view: view));
        }
      });
    }
    if (_warm?.clip == clip) return;
    _wantWarm = (clip: clip, view: view);
    if (_warmQueued) return;
    _warmQueued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _warmQueued = false;
      final want = _wantWarm;
      _wantWarm = null;
      if (_disposed || !_enabled || want == null) return;
      _warmUp(want.clip, want.view);
    });
  }

  void _warmUp(_Clip clip, pb.PostView view) {
    final clips = _feed.state;
    if (clip != clips.elementAtOrNull(_current + 1) || _warm?.clip == clip) {
      return;
    }
    final media = view.post.media.elementAtOrNull(clip.index);
    if (media == null ||
        !_playable(view, clip.index) ||
        mediaLinkExpired(media.url, margin: kMediaLinkMargin) ||
        // A sensitive clip stays covered until it is shown; the
        // mini-player's clip comes back from it.
        VideoLabel.warnings(media.videoLabels).isNotEmpty ||
        (_dock?.docked?.isClip(clip.postId, clip.index) ?? false) ||
        !_mayWarm) {
      return;
    }
    _dropWarm();
    final player =
        widget.createController?.call(media.url) ??
        VideoPlayerController.networkUrl(Uri.parse(media.url));
    final warm = _warm = _WarmClip(clip, player);
    unawaited(player.setVolume(0));
    unawaited(
      initializeVideoOnce(player).catchError((Object _) {
        warm.failed = true;
      }),
    );
  }

  /// The warm player for [clip], handed over (null when there is none or it
  /// failed to load).
  VideoPlayerController? _takeWarm(_Clip clip) {
    final warm = _warm;
    if (warm == null || warm.clip != clip) return null;
    _warm = null;
    if (!warm.failed) return warm.player;
    unawaited(warm.player.dispose());
    return null;
  }

  void _dropWarm() {
    final warm = _warm;
    _warm = null;
    if (warm != null) unawaited(warm.player.dispose());
  }

  bool get _phoneLayout => videoViewerPhoneLayout(MediaQuery.sizeOf(context));

  Future<void> _enterFullScreen() async {
    setState(() => _fullScreen = true);
    if (_phoneLayout) return _display.video(fullScreen: true);
    // A tablet or a desktop window is not turned: the clip fills it as it is.
    _display.photo(controlsVisible: false);
    setBrowserFullScreen(on: true);
    _stopListening ??= listenBrowserFullScreenLeft(() {
      if (!_disposed && _fullScreen) unawaited(_exitFullScreen());
    });
    widget.onFullScreen?.call(true);
    _wake();
  }

  Future<void> _exitFullScreen() async {
    setState(() => _fullScreen = false);
    if (_phoneLayout) {
      // Hold portrait until closing so a sideways phone won't flip straight
      // back.
      return _display.video(fullScreen: false);
    }
    _idle?.cancel();
    _leaveBrowserFullScreen();
    _display.photo(controlsVisible: true);
    _chrome.value = true;
    widget.onFullScreen?.call(false);
  }

  void _leaveBrowserFullScreen() {
    final stop = _stopListening;
    if (stop == null) return;
    _stopListening = null;
    stop();
    setBrowserFullScreen(on: false);
  }

  /// Hands the playing clip to the mini-player and closes the viewer.
  void _dockClip() {
    final dock = _dock;
    final player = _player;
    final view = _currentView;
    final media = view?.post.media.elementAtOrNull(_currentIndex);
    if (dock == null || player == null || view == null || media == null) {
      return;
    }
    _display.release();
    player.removeListener(_tick);
    _player = null;
    _shown.value = null;
    _holding = false;
    unawaited(player.setPlaybackSpeed(_speed));
    dock.dock(
      DockedVideo(
        player: player,
        postId: view.post.postId,
        index: _currentIndex,
        url: media.url,
        freshLink: postMediaLink(context, view.post.postId, _currentIndex),
        createController: widget.createController,
      ),
    );
    // The window shows now, not after the viewer's closing transition.
    if (_countedOpen) {
      _countedOpen = false;
      dock.viewerClosed();
    }
    _display.dismiss(widget.onClose);
  }

  Widget _poster(pb.PostView view, int index) {
    final media = view.post.media[index];
    return media.thumbUrl.isEmpty
        ? const ColoredBox(color: AppColors.photoBackground)
        : AppNetworkImage(
            media.thumbUrl,
            fit: BoxFit.contain,
            placeholder: const SizedBox.shrink(),
            errorBuilder: (_) => const SizedBox.shrink(),
          );
  }

  bool _playable(pb.PostView view, int index) {
    final media = view.post.media.elementAtOrNull(index);
    return media != null &&
        media.contentType == kVideoContentType &&
        media.url.isNotEmpty;
  }

  /// The clip on screen, only the picture; the poster of any other.
  Widget _picture(pb.PostView view, int index, bool active) {
    final media = view.post.media[index];
    final poster = _poster(view, index);
    if (!active) {
      return VideoLabel.warnings(media.videoLabels).isNotEmpty
          ? const ColoredBox(color: AppColors.photoBackground)
          : poster;
    }
    final clip = (postId: view.post.postId, index: index);
    return Semantics(
      key: _pictures[clip] ??= GlobalKey(),
      label: media.altText.isEmpty ? 'Video' : media.altText,
      child: PostVideo(
        key: ValueKey(media.url),
        url: media.url,
        freshLink: postMediaLink(context, view.post.postId, index),
        createController: widget.createController,
        startOnOpen: true,
        poster: poster,
        labels: media.videoLabels,
        muted: _muted,
        onViewerPlayer: _onPlayer,
        previewController: _controllerFor(view, index),
      ),
    );
  }

  /// A phone page: the clip over the stage (above the fixed controls), the
  /// AI chip under the back button and the panel over the clip's bottom.
  Widget _phoneClip(
    pb.PostView view,
    int index,
    bool active,
    bool engagement,
    double controls, {
    bool landscape = false,
  }) {
    if (!_playable(view, index)) {
      return const Center(child: Text('Video unavailable'));
    }
    if (active) {
      _currentView = view;
      _currentIndex = index;
    }
    final media = view.post.media[index];
    final ai = media.videoLabels & VideoLabel.ai.bit != 0;
    final picture = _picture(view, index, active);
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          // Full screen: the clip takes the whole screen, the controls
          // over it.
          bottom: landscape ? 0 : controls,
          child: ValueListenableBuilder<bool>(
            valueListenable: _chrome,
            builder: (context, shown, child) => Semantics(
              button: true,
              onTap: _toggleChrome,
              onTapHint: shown ? 'Hide controls' : 'Show controls',
              child: child,
            ),
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTap: _toggleChrome,
              onLongPressStart: active ? (_) => _hold(true) : null,
              onLongPressEnd: active ? (_) => _hold(false) : null,
              child: picture,
            ),
          ),
        ),
        if (ai)
          PositionedDirectional(
            top:
                top +
                AppPostsLayout.photoHeaderPadV +
                AppPostsLayout.photoButton +
                AppSpacing.sm,
            start: AppPostsLayout.photoHeaderPadH,
            child: const IgnorePointer(
              child: AiGeneratedBadge(onDarkOverlay: true),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: controls,
          child: _Fade(
            shown: _chrome,
            // X hides the panel while the scrubber is dragged.
            child: ValueListenableBuilder<Duration?>(
              valueListenable: _scrub,
              builder: (context, scrub, child) => IgnorePointer(
                ignoring: scrub != null,
                child: Opacity(opacity: scrub == null ? 1 : 0, child: child),
              ),
              child: PhotoBottomPanel(
                view: view,
                engagement: engagement,
                phone: true,
                replyBar: false,
                sideBySide: landscape,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// [warmNext]: the pages either side are built ahead, so the next one's
  /// post loads and its clip's player warms up before the swipe.
  Widget _pager(
    List<_Clip> clips,
    Widget Function(pb.PostView view, int index, bool active) page, {
    bool warmNext = false,
  }) => PageView.builder(
    controller: _pages,
    scrollDirection: Axis.vertical,
    allowImplicitScrolling: warmNext,
    itemCount: clips.length,
    onPageChanged: _pageChanged,
    itemBuilder: (context, i) {
      final clip = clips[i];
      final active = i == _current;
      Widget build(pb.PostView view) {
        if (warmNext && i == _current + 1) _noteNext(clip, view);
        return page(view, clip.index, active);
      }

      if (clip.postId == widget.view.post.postId) return build(widget.view);
      return LoadedPost(
        key: ValueKey(clip),
        postId: clip.postId,
        builder: (_, view) => build(view),
      );
    },
  );

  /// X's phone viewer: the pages under the fixed More button, 2x badge,
  /// scrub readout, scrubber and control row.
  Widget _phone(
    BuildContext context,
    List<_Clip> clips,
    VoidCallback? retry,
    bool stalled,
    bool engagement,
  ) {
    final padding = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    // Landscape: one row (play, scrubber, time) over the clip's bottom.
    final controls =
        (landscape ? 0 : _kScrubBand) +
        AppVideoViewer.rowHeight +
        padding.bottom;
    final last = _current >= clips.length - 1;
    return Stack(
      fit: StackFit.expand,
      children: [
        _pager(
          clips,
          (view, index, active) => _phoneClip(
            view,
            index,
            active,
            engagement,
            controls,
            landscape: landscape,
          ),
          warmNext: true,
        ),
        Positioned.fill(
          child: _Fade(
            shown: _chrome,
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: kPhotoPhoneHeaderPadding,
                  child: landscape
                      ? _topPill()
                      : IconButton(
                          tooltip: 'More options',
                          onPressed: _openMore,
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(
                              AppPostsLayout.photoButton,
                            ),
                            backgroundColor: AppPhotoPanel.pill,
                            foregroundColor: AppColors.onPhotoBackground,
                          ),
                          icon: const DzIcon(DzIcons.moreVertical),
                        ),
                ),
              ),
            ),
          ),
        ),
        if (_holding)
          Positioned(
            top:
                padding.top +
                AppPostsLayout.photoHeaderPadV +
                (AppPostsLayout.photoButton - AppPhotoPanel.pillHeight) / 2,
            left: 0,
            right: 0,
            child: const Center(child: _HoldBadge()),
          ),
        ValueListenableBuilder<Duration?>(
          valueListenable: _scrub,
          builder: (context, at, _) {
            final total = _player?.value.duration;
            if (at == null || total == null) return const SizedBox.shrink();
            return Center(
              child: Text(
                '${videoClock(at)} / ${videoClock(total)}',
                style: const TextStyle(
                  fontSize: AppVideoViewer.scrubReadoutSize,
                  fontWeight: AppTypeTokens.weightUi,
                  color: AppColors.onPhotoBackground,
                  fontFeatures: [FontFeature.tabularFigures()],
                  shadows: [Shadow(blurRadius: 8)],
                ),
              ),
            );
          },
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: controls,
          child: _Fade(
            shown: _chrome,
            child: ValueListenableBuilder<VideoPlayerController?>(
              valueListenable: _shown,
              builder: (context, player, _) => landscape
                  ? DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: AppGradients.photoScrimBottom,
                      ),
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: padding.left,
                          right: padding.right,
                          bottom: padding.bottom,
                        ),
                        child: _controlRow(
                          player,
                          retry,
                          stalled,
                          last,
                          landscape: true,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        SizedBox(
                          height: _kScrubBand,
                          child: player == null
                              ? const CustomPaint(
                                  size: Size.infinite,
                                  painter: VideoScrubPainter(),
                                )
                              : VideoScrubber(
                                  key: ObjectKey(player),
                                  player: player,
                                  onScrub: (at) => _scrub.value = at,
                                  beginSeek: () => ++_intent,
                                  canResume: _canResume,
                                ),
                        ),
                        Expanded(
                          child: ColoredBox(
                            color: AppColors.photoBackground,
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: padding.left,
                                right: padding.right,
                                bottom: padding.bottom,
                              ),
                              child: _controlRow(player, retry, stalled, last),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  /// Play, the time (a tap switches what it shows), Retry or Load more on
  /// the last clip when the feed needs it, then speed, sound, full screen (a
  /// landscape clip) and the mini-player. In [landscape] (X's full screen)
  /// the row is play, the scrubber and the time; the rest is in the pill at
  /// the top ([_topPill]).
  Widget _controlRow(
    VideoPlayerController? player,
    VoidCallback? retry,
    bool stalled,
    bool last, {
    bool landscape = false,
  }) {
    Widget row(VideoPlayerValue? value) {
      final ready = value != null && value.isInitialized;
      final playing = value?.isPlaying ?? false;
      final retryButton = retry != null && last
          ? Flexible(
              child: AppPillButton(
                label: stalled ? 'Load more' : 'Retry',
                variant: AppButtonVariant.text,
                onDark: true,
                singleLine: true,
                onPressed: retry,
              ),
            )
          : null;
      return IconButtonTheme(
        data: _controlTheme,
        child: Row(
          children: [
            const SizedBox(width: AppSpacing.sm),
            AppIconButton(
              icon: playing ? DzIcons.pause : DzIcons.play,
              tooltip: playing ? 'Pause video' : 'Play video',
              onPressed: ready ? _playPause : null,
            ),
            if (landscape) ...[
              Expanded(
                child: SizedBox(
                  height: AppVideoViewer.rowHeight,
                  child: player == null
                      ? const CustomPaint(
                          size: Size.infinite,
                          painter: VideoScrubPainter(centered: true),
                        )
                      : VideoScrubber(
                          key: ObjectKey(player),
                          player: player,
                          centered: true,
                          onScrub: (at) => _scrub.value = at,
                          beginSeek: () => ++_intent,
                          canResume: _canResume,
                        ),
                ),
              ),
              _timeLabel(value),
              ?retryButton,
            ] else ...[
              Expanded(
                child: Row(
                  children: [
                    Flexible(child: _timeLabel(value)),
                    ?retryButton,
                  ],
                ),
              ),
              _speedButton(ready),
              _muteButton(),
              if (ready && value.aspectRatio > 1) _fullScreenButton(),
              if (_dock != null) _dockButton(ready),
            ],
            const SizedBox(width: AppSpacing.sm),
          ],
        ),
      );
    }

    if (player == null) return row(null);
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: player,
      builder: (context, value, _) => row(value),
    );
  }

  static final _controlTheme = IconButtonThemeData(
    style: IconButton.styleFrom(
      foregroundColor: AppVideoViewer.control,
      iconSize: AppVideoViewer.controlIcon,
    ),
  );

  /// "0:46 / 1:54", or the time left ("-0:30"); a tap switches. Hidden while
  /// a phone's scrubber is dragged (the big readout shows the time then);
  /// [wide] shows where the drag would seek to.
  Widget _timeLabel(VideoPlayerValue? value, {bool wide = false}) {
    final ready = value != null && value.isInitialized;
    final total = value?.duration ?? Duration.zero;
    final showsLeft = _timeLeft ?? false;
    Widget label(Duration position) {
      final left = total - position;
      final time = !ready
          ? ''
          : showsLeft
          ? '-${videoClock(left.isNegative ? Duration.zero : left)}'
          : '${videoClock(position)} / ${videoClock(total)}';
      final swap = ready ? () => setState(() => _timeLeft = !showsLeft) : null;
      return Semantics(
        button: true,
        label: time,
        hint: showsLeft ? 'Show elapsed time' : 'Show time left',
        onTap: swap,
        excludeSemantics: true,
        child: AppInkWell(
          onTap: swap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Center(
                widthFactor: 1,
                child: Text(
                  time,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(
                    fontSize: AppVideoViewer.timeSize,
                    color: AppVideoViewer.time,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ValueListenableBuilder<Duration?>(
      valueListenable: _scrub,
      builder: (context, scrub, _) => scrub != null && !wide
          ? const SizedBox.shrink()
          : label(scrub ?? value?.position ?? Duration.zero),
    );
  }

  Widget _speedButton(bool ready) {
    final speed = _holding ? AppVideoViewer.holdSpeed : _speed;
    return Semantics(
      button: true,
      label: 'Playback speed ${_speedLabel(speed)}',
      excludeSemantics: true,
      onTap: ready ? _nextSpeed : null,
      child: AppInkResponse(
        onTap: ready ? _nextSpeed : null,
        child: SizedBox.square(
          dimension: AppSpacing.minTapTarget,
          child: Center(
            child: Text(
              _speedLabel(speed),
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: AppFontSize.label,
                fontWeight: AppTypeTokens.weightUi,
                color: AppColors.onPhotoBackground,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _muteButton() => AppIconButton(
    icon: _muted ? DzIcons.mute : DzIcons.sound,
    tooltip: _muted ? 'Unmute video' : 'Mute video',
    onPressed: _toggleMute,
  );

  Widget _fullScreenButton({bool exit = false}) => AppIconButton(
    icon: exit ? DzIcons.shrink : DzIcons.expand,
    tooltip: exit ? 'Exit full screen' : 'Full screen',
    onPressed: exit ? _exitFullScreen : _enterFullScreen,
  );

  Widget _dockButton(bool ready) => AppIconButton(
    icon: DzIcons.pictureInPicture,
    tooltip: 'Mini player',
    onPressed: ready ? _dockClip : null,
  );

  /// Full screen's pill at the top right: speed, sound, exit, mini-player
  /// and More options.
  Widget _topPill() => ValueListenableBuilder<VideoPlayerController?>(
    valueListenable: _shown,
    builder: (context, player, _) {
      final ready = player != null;
      return Material(
        color: AppPhotoPanel.pill,
        shape: const StadiumBorder(),
        child: IconButtonTheme(
          data: _controlTheme,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: AppSpacing.xs),
              _speedButton(ready),
              _muteButton(),
              _fullScreenButton(exit: true),
              if (_dock != null) _dockButton(ready),
              AppIconButton(
                icon: DzIcons.moreVertical,
                tooltip: 'More options',
                onPressed: _openMore,
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
          ),
        ),
      );
    },
  );

  /// Hides the chrome when the phone turns to landscape (and when the viewer
  /// opens in it): the panel would cover most of the clip. A tap shows it.
  /// Turning back to portrait shows it again.
  void _watchOrientation(Size size) {
    final landscape = size.width > size.height;
    final was = _landscape;
    _landscape = landscape;
    if (was == landscape || (was == null && !landscape)) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) _chrome.value = !landscape;
    });
  }

  @override
  Widget build(BuildContext context) {
    final engagement = isFeatureEnabled(context, kFeatureEngagement);
    final size = MediaQuery.sizeOf(context);
    final phone = videoViewerPhoneLayout(size);
    if (phone) {
      _watchOrientation(size);
    } else if (!_fullScreen && !_chrome.value) {
      // Nothing hides the controls here; a phone's layout may have.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) _chrome.value = true;
      });
    }
    return Theme(
      data: appViewerTheme,
      child: KeyedSubtree(
        key: _themed,
        child: BlocBuilder<_VideoFeed, List<_Clip>>(
          bloc: _feed,
          builder: (context, clips) {
            final status = _feed.snapshot;
            final retry = status.status == PagedStatus.failed
                ? _feed.retry
                : status.pagingFailed
                ? _feed.retryMore
                : status.stalled
                ? _feed.continueAfterStall
                : null;
            return PopScope(
              canPop: !_fullScreen,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && _fullScreen) unawaited(_exitFullScreen());
              },
              child: Focus(
                focusNode: _keys,
                autofocus: true,
                skipTraversal: true,
                onKeyEvent: (_, event) => _onKey(event, phone: phone),
                child: phone
                    ? _phone(context, clips, retry, status.stalled, engagement)
                    : _wide(context, clips, retry, status.stalled, engagement),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Tablets and desktop: the top row, the pages with the arrows beside
  /// them, and the post. In full screen only the page is left.
  Widget _wide(
    BuildContext context,
    List<_Clip> clips,
    VoidCallback? retry,
    bool stalled,
    bool engagement,
  ) {
    final window = MediaQuery.sizeOf(context).width;
    final paneWidth = ViewerPostPane.widthFor(window);
    final beside = paneWidth != null && _showPost;
    final full = _fullScreen;
    final clip = clips.elementAtOrNull(_current);
    final gutter = viewerBarPadding(window);
    final arrows = !full && (clips.length > 1 || widget.pager != null);
    final next = _next;
    final upNext =
        next != null && next.clip == clips.elementAtOrNull(_current + 1)
        ? _UpNext(
            view: next.view,
            index: next.clip.index,
            autoAdvance: _autoAdvance,
            onAutoAdvance: (on) => setState(() => _autoAdvance = on),
            onOpen: () => _move(1),
          )
        : null;
    return Row(
      children: [
        Expanded(
          child: SafeArea(
            left: !full,
            top: !full,
            right: !full && !beside,
            bottom: !full,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Always the same place in the tree, so the page and its
                // player survive full screen.
                Padding(
                  padding: full
                      ? EdgeInsets.zero
                      : EdgeInsetsDirectional.only(
                          top: AppPostsLayout.viewerBar,
                          start: gutter,
                          end: arrows
                              ? AppPostsLayout.viewerArrow + gutter * 1.5
                              : gutter,
                        ),
                  child: _pager(
                    clips,
                    (view, index, active) => _wideClip(
                      view,
                      index,
                      active,
                      engagement,
                      paneWidth: paneWidth,
                    ),
                    warmNext: true,
                  ),
                ),
                if (!full)
                  Align(
                    alignment: Alignment.topCenter,
                    child: ViewerTopBar(
                      title: widget.label ?? const ViewerTitle('Videos'),
                      actions: [
                        if (retry != null && _current >= clips.length - 1)
                          AppPillButton(
                            label: stalled ? 'Load more' : 'Retry',
                            variant: AppButtonVariant.text,
                            singleLine: true,
                            onPressed: retry,
                          ),
                        _moreMenu(),
                      ],
                      post: ViewerPostButton(
                        shown: beside,
                        onPressed: () => paneWidth != null
                            ? setState(() => _showPost = !_showPost)
                            : _showPostSheet(context),
                      ),
                    ),
                  ),
                if (arrows)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: gutter / 2),
                      child: ViewerPagerArrows(
                        pager: (previous: _previous, next: _following),
                        noun: widget.pager == null ? 'video' : 'post',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (beside && !full && clip != null)
          SafeArea(
            left: false,
            child: ViewerPostPane(
              postId: clip.postId,
              width: paneWidth,
              belowPost: upNext,
            ),
          ),
      ],
    );
  }

  /// Without room for the post beside the clip: in a side sheet over it.
  void _showPostSheet(BuildContext context) {
    final clip = _feed.state.elementAtOrNull(_current);
    if (clip == null) return;
    unawaited(
      showAppSideSheet<void>(
        context: context,
        semanticLabel: 'Post',
        builder: (_) => PostDetailScreen(postId: clip.postId),
      ),
    );
  }

  /// A page on a wide window: the picture as large as it fits with its
  /// controls under it, then what the post beside it would show while there
  /// is none. In full screen the picture has the window and the controls are
  /// over its bottom.
  Widget _wideClip(
    pb.PostView view,
    int index,
    bool active,
    bool engagement, {
    required double? paneWidth,
  }) {
    if (!_playable(view, index)) {
      return const Center(child: Text('Video unavailable'));
    }
    if (active) _noteCurrent(view, index);
    final media = view.post.media[index];
    final full = _fullScreen;
    final row = ViewerPostRow(view: view, engagement: engagement);
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => ValueListenableBuilder(
              valueListenable: _shown,
              builder: (context, player, _) {
                const under =
                    AppVideoViewer.scrubBandWide + AppSpacing.minTapTarget;
                final value = active ? player?.value : null;
                final aspect = value != null && value.isInitialized
                    ? value.aspectRatio
                    : media.width > 0 && media.height > 0
                    ? media.width / media.height
                    : 16 / 9;
                final fit = full
                    ? box.biggest
                    : applyBoxFit(
                        BoxFit.contain,
                        Size(aspect, 1),
                        Size(box.maxWidth, max(0, box.maxHeight - under)),
                      ).destination;
                final top = full
                    ? 0.0
                    : (box.maxHeight - fit.height - under) / 2;
                final width = max(
                  fit.width,
                  min(box.maxWidth, AppVideoViewer.controlsMinWidth),
                );
                return Stack(
                  children: [
                    Positioned(
                      left: (box.maxWidth - fit.width) / 2,
                      top: top,
                      width: fit.width,
                      height: fit.height,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          full ? 0 : AppRadius.field,
                        ),
                        child: _stage(view, index, active),
                      ),
                    ),
                    if (active)
                      Positioned(
                        left: full ? 0 : (box.maxWidth - width) / 2,
                        width: full ? box.maxWidth : width,
                        top: full ? null : top + fit.height,
                        bottom: full ? 0 : null,
                        child: full
                            ? _Fade(
                                shown: _chrome,
                                child: _overControls(player, row),
                              )
                            : _wideControls(player),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        if (!full && paneWidth == null)
          PhotoBottomPanel(view: view, engagement: engagement, replyBar: false)
        else if (!full && !_showPost)
          row,
      ],
    );
  }

  /// The post and clip More options acts on. Its menu is built with the top
  /// row, before the pages: once more when the clip changes.
  void _noteCurrent(pb.PostView view, int index) {
    if (_currentView == view && _currentIndex == index) return;
    _currentView = view;
    _currentIndex = index;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) setState(() {});
    });
  }

  /// The picture with its gestures and the AI label.
  Widget _stage(pb.PostView view, int index, bool active) {
    final ai = view.post.media[index].videoLabels & VideoLabel.ai.bit != 0;
    return ValueListenableBuilder<bool>(
      valueListenable: _chrome,
      builder: (context, shown, child) => MouseRegion(
        cursor: shown ? SystemMouseCursors.click : SystemMouseCursors.none,
        onHover: (_) => _wake(),
        child: child,
      ),
      child: Semantics(
        button: active ? true : null,
        onTap: active ? () => unawaited(_playPause()) : null,
        onTapHint: 'Play or pause',
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTapUp: active ? _tapWide : null,
          onLongPressStart: active ? (_) => _hold(true) : null,
          onLongPressEnd: active ? (_) => _hold(false) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _picture(view, index, active),
              if (ai)
                const PositionedDirectional(
                  top: AppSpacing.smd,
                  start: AppSpacing.smd,
                  child: IgnorePointer(
                    child: AiGeneratedBadge(onDarkOverlay: true),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The scrubber, then play, sound, the time, speed, the mini-player and
  /// full screen; in full screen More options too.
  Widget _wideControls(VideoPlayerController? player) {
    Widget row(VideoPlayerValue? value) {
      final ready = value != null && value.isInitialized;
      final playing = value?.isPlaying ?? false;
      return IconButtonTheme(
        data: _controlTheme,
        child: Row(
          children: [
            AppIconButton(
              icon: playing ? DzIcons.pause : DzIcons.play,
              tooltip: playing ? 'Pause video' : 'Play video',
              onPressed: ready ? _playPause : null,
            ),
            _muteButton(),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _timeLabel(value, wide: true),
              ),
            ),
            _speedButton(ready),
            if (_dock != null) _dockButton(ready),
            if (_fullScreen) _moreMenu(),
            _fullScreenButton(exit: _fullScreen),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: AppVideoViewer.scrubBandWide,
          child: player == null
              ? const CustomPaint(
                  size: Size.infinite,
                  painter: VideoScrubPainter(knob: true),
                )
              : VideoScrubber(
                  key: ObjectKey(player),
                  player: player,
                  knob: true,
                  onScrub: (at) {
                    _scrub.value = at;
                    _wake();
                  },
                  beginSeek: () => ++_intent,
                  canResume: _canResume,
                ),
        ),
        SizedBox(
          height: AppSpacing.minTapTarget,
          child: player == null
              ? row(null)
              : ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: player,
                  builder: (context, value, _) => row(value),
                ),
        ),
      ],
    );
  }

  /// Full screen's controls over the bottom of the clip.
  Widget _overControls(VideoPlayerController? player, Widget post) =>
      MouseRegion(
        onHover: (_) => _wake(),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppGradients.videoScrim),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xxl,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [post, _wideControls(player)],
              ),
            ),
          ),
        ),
      );
}

/// "1x", "1.25x", "1.5x", "2x".
String _speedLabel(double speed) {
  final whole = speed == speed.roundToDouble();
  return '${whole ? speed.toInt() : speed}x';
}

/// Fades [child] with [shown]; while hidden it takes no touches, no focus
/// and is out of the semantics tree (the clip carries "Show controls").
class _Fade extends StatelessWidget {
  const _Fade({required this.shown, required this.child});

  final ValueListenable<bool> shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.chromeFade;
    return ValueListenableBuilder<bool>(
      valueListenable: shown,
      child: child,
      builder: (context, visible, child) => IgnorePointer(
        ignoring: !visible,
        child: ExcludeFocus(
          excluding: !visible,
          child: ExcludeSemantics(
            excluding: !visible,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: duration,
              curve: Curves.easeOut,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// X's round "2x" over the top of the stage while a long press holds.
class _HoldBadge extends StatelessWidget {
  const _HoldBadge();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Playing at 2x speed',
    excludeSemantics: true,
    child: Container(
      width: AppPhotoPanel.pillHeight,
      height: AppPhotoPanel.pillHeight,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppPhotoPanel.pill,
        shape: BoxShape.circle,
      ),
      child: const Text(
        '2x',
        style: TextStyle(
          fontSize: AppVideoViewer.timeSize,
          fontWeight: AppTypeTokens.weightUi,
          color: AppColors.onPhotoBackground,
        ),
      ),
    ),
  );
}

/// X's More options for the phone video viewer, on its near-black sheet:
/// Auto-advance (on or off), View post, Save video (a clip that allows it,
/// on a device that can) and Report post (someone else's post).
class _MoreSheet extends StatelessWidget {
  const _MoreSheet({required this.options, required this.autoAdvance});

  final List<_VideoMore> options;
  final bool autoAdvance;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final option in options)
          SheetOptionRow(
            icon: option.icon,
            label: option.label,
            subtitle: option == _VideoMore.autoAdvance
                ? (autoAdvance ? 'On' : 'Off')
                : null,
            onTap: () => Navigator.pop(context, option),
          ),
      ],
    ),
  );
}

/// The next video under the post: the Auto-advance switch, then its still,
/// what it says and who posted it.
class _UpNext extends StatelessWidget {
  const _UpNext({
    required this.view,
    required this.index,
    required this.autoAdvance,
    required this.onAutoAdvance,
    required this.onOpen,
  });

  final pb.PostView view;
  final int index;
  final bool autoAdvance;
  final ValueChanged<bool> onAutoAdvance;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final media = view.post.media[index];
    final author = view.post.author;
    final name = author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final text = view.post.text.trim();
    final still =
        media.thumbUrl.isEmpty ||
            VideoLabel.warnings(media.videoLabels).isNotEmpty
        ? const ColoredBox(color: AppPhotoPanel.pill)
        : AppNetworkImage(
            media.thumbUrl,
            decodeWidth:
                (AppVideoViewer.nextStill.width *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
          );
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppPhotoPanel.replyBarOutline),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  Text('Up next', style: theme.textTheme.titleSmall),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Auto-advance',
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppFocusRing(
                    child: Switch(value: autoAdvance, onChanged: onAutoAdvance),
                  ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: text.isEmpty
                  ? 'Play the next video, by $name'
                  : 'Play the next video: $text, by $name',
              excludeSemantics: true,
              onTap: onOpen,
              child: AppInkWell(
                onTap: onOpen,
                borderRadius: BorderRadius.circular(AppRadius.thumb),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.thumb),
                      child: SizedBox.fromSize(
                        size: AppVideoViewer.nextStill,
                        child: still,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.smd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (text.isNotEmpty)
                            Text(
                              text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
