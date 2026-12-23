import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../rankings/data/content_signal_reporter.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/media/media_link.dart';
import '../../../../shared/widgets/post/media/feed_autoplay.dart';
import '../../../../shared/widgets/post/media/post_video.dart';
import '../../../../shared/widgets/post/media/video_dock.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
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
import 'photo_bottom_panel.dart';
import 'viewer_display_mode.dart';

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
/// Wider windows keep the "Videos" header with its arrows and the clip's own
/// inline controls.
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

  @override
  State<PostVideoViewer> createState() => _PostVideoViewerState();
}

/// An entry of the phone viewer's More options sheet.
enum _VideoMore { autoAdvance, viewPost, save, report }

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
  bool _remaining = true;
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

  /// The app's mini-player; null without one (tests, embeds).
  VideoDock? _dock;
  bool _countedOpen = false;

  /// The post and clip on the current page, for the More options sheet.
  pb.PostView? _currentView;
  int _currentIndex = -1;

  late final Future<bool> _canSave = canSavePhotoToGallery().catchError(
    (Object _) => false,
  );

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
    _ownChrome?.dispose();
    if (_countedOpen) _dock?.viewerClosed();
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

  void _toggleChrome() => _chrome.value = !_chrome.value;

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

  Future<void> _openMore() async {
    final view = _currentView;
    if (view == null) return;
    final media = view.post.media.elementAtOrNull(_currentIndex);
    final downloadable =
        media != null &&
        media.videoLabels & kAllowVideoDownload != 0 &&
        await _canSave;
    if (!mounted) return;
    final author = view.post.author;
    final viewerId = context.read<OnboardingBloc>().state.myUserId;
    final canReport =
        featureEnabledSnapshot(context, kFeatureReports) &&
        author.userId.isNotEmpty &&
        !isUnavailableUserId(author.userId) &&
        author.userId != viewerId;
    final action = await showAppSheet<_VideoMore>(
      context: _sheetContext,
      semanticLabel: 'More options',
      // The viewers' black, from `appViewerTheme` above [_sheetContext].
      material: const MaterialSheetOptions(
        showDragHandle: true,
        useSafeArea: true,
      ),
      builder: (_) => _MoreSheet(
        autoAdvance: _autoAdvance,
        save: downloadable,
        report: canReport,
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _VideoMore.autoAdvance:
        setState(() => _autoAdvance = !_autoAdvance);
      case _VideoMore.viewPost:
        context.go(AppRouter.postPath(view.post.postId));
      case _VideoMore.save:
        await _save(media!.url);
      case _VideoMore.report:
        await showReportSheet(
          _sheetContext,
          targetType: ReportTargetType.REPORT_TARGET_TYPE_POST,
          targetId: view.post.postId,
          subject: "@${author.handle}'s post",
        );
    }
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

  Future<void> _enterFullScreen() {
    setState(() => _fullScreen = true);
    return _display.video(fullScreen: true);
  }

  /// Hold portrait until closing so a sideways phone won't flip straight back.
  Future<void> _exitFullScreen() {
    setState(() => _fullScreen = false);
    return _display.video(fullScreen: false);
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
        : CachedNetworkImage(
            imageUrl: media.thumbUrl,
            cacheKey: stableMediaCacheKey(media.thumbUrl),
            imageRenderMethodForWeb: kMediaRenderMethodForWeb,
            fit: BoxFit.contain,
          );
  }

  bool _playable(pb.PostView view, int index) {
    final media = view.post.media.elementAtOrNull(index);
    return media != null &&
        media.contentType == kVideoContentType &&
        media.url.isNotEmpty;
  }

  /// Tablet and desktop: the clip with its inline controls over the panel.
  Widget _wideClip(pb.PostView view, int index, bool active, bool engagement) {
    if (!_playable(view, index)) {
      return const Center(child: Text('Video unavailable'));
    }
    final media = view.post.media[index];
    final sensitive = VideoLabel.warnings(media.videoLabels).isNotEmpty;
    final poster = _poster(view, index);
    return Column(
      children: [
        Expanded(
          child: active
              ? Semantics(
                  label: media.altText.isEmpty ? 'Video' : media.altText,
                  child: PostVideo(
                    key: ValueKey(media.url),
                    url: media.url,
                    freshLink: postMediaLink(context, view.post.postId, index),
                    createController: widget.createController,
                    startOnOpen: true,
                    loop: true,
                    poster: poster,
                    labels: media.videoLabels,
                  ),
                )
              : sensitive
              ? const ColoredBox(color: AppColors.photoBackground)
              : poster,
        ),
        PhotoBottomPanel(view: view, engagement: engagement, replyBar: false),
      ],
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
    final sensitive = VideoLabel.warnings(media.videoLabels).isNotEmpty;
    final poster = _poster(view, index);
    final ai = media.videoLabels & VideoLabel.ai.bit != 0;
    final picture = active
        ? Semantics(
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
          )
        : sensitive
        ? const ColoredBox(color: AppColors.photoBackground)
        : poster;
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
              onTap: _toggleChrome,
              onTapHint: shown ? 'Hide controls' : 'Show controls',
              child: child,
            ),
            child: GestureDetector(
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
                          icon: const Icon(Icons.more_vert),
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
                  fontWeight: FontWeight.w700,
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
                                  painter: _ScrubPainter(),
                                )
                              : _Scrubber(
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
              child: TextButton(
                onPressed: retry,
                child: Text(
                  stalled ? 'Load more' : 'Retry',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          : null;
      return IconButtonTheme(
        data: _controlTheme,
        child: Row(
          children: [
            const SizedBox(width: AppSpacing.sm),
            IconButton(
              tooltip: playing ? 'Pause video' : 'Play video',
              onPressed: ready ? _playPause : null,
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            ),
            if (landscape) ...[
              Expanded(
                child: SizedBox(
                  height: AppVideoViewer.rowHeight,
                  child: player == null
                      ? const CustomPaint(
                          size: Size.infinite,
                          painter: _ScrubPainter(centered: true),
                        )
                      : _Scrubber(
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
              Expanded(child: Row(children: [_timeLabel(value), ?retryButton])),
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

  /// The time left ("-0:30") or "0:46 / 1:54"; a tap switches. Hidden while
  /// the scrubber is dragged (the big readout shows the time then).
  Widget _timeLabel(VideoPlayerValue? value) {
    final ready = value != null && value.isInitialized;
    final position = value?.position ?? Duration.zero;
    final total = value?.duration ?? Duration.zero;
    final left = total - position;
    final time = !ready
        ? ''
        : _remaining
        ? '-${videoClock(left.isNegative ? Duration.zero : left)}'
        : '${videoClock(position)} / ${videoClock(total)}';
    return ValueListenableBuilder<Duration?>(
      valueListenable: _scrub,
      builder: (context, scrub, child) =>
          scrub == null ? child! : const SizedBox.shrink(),
      child: Semantics(
        button: true,
        label: time,
        hint: _remaining ? 'Show elapsed time' : 'Show time left',
        excludeSemantics: true,
        child: InkWell(
          onTap: ready ? () => setState(() => _remaining = !_remaining) : null,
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
      ),
    );
  }

  Widget _speedButton(bool ready) {
    final speed = _holding ? AppVideoViewer.holdSpeed : _speed;
    return Semantics(
      button: true,
      label: 'Playback speed ${_speedLabel(speed)}',
      excludeSemantics: true,
      child: TextButton(
        onPressed: ready ? _nextSpeed : null,
        style: TextButton.styleFrom(
          foregroundColor: AppVideoViewer.control,
          minimumSize: const Size.square(AppSpacing.minTapTarget),
          textStyle: const TextStyle(
            fontSize: AppVideoViewer.timeSize,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(_speedLabel(speed)),
      ),
    );
  }

  Widget _muteButton() => IconButton(
    tooltip: _muted ? 'Unmute video' : 'Mute video',
    onPressed: _toggleMute,
    icon: Icon(_muted ? Icons.volume_off : Icons.volume_up),
  );

  Widget _fullScreenButton({bool exit = false}) => IconButton(
    tooltip: exit ? 'Exit full screen' : 'Full screen',
    onPressed: exit ? _exitFullScreen : _enterFullScreen,
    icon: Icon(exit ? Icons.close_fullscreen : Icons.open_in_full),
  );

  Widget _dockButton(bool ready) => IconButton(
    tooltip: 'Mini player',
    onPressed: ready ? _dockClip : null,
    icon: const Icon(Icons.picture_in_picture_alt_outlined),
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
              IconButton(
                tooltip: 'More options',
                onPressed: _openMore,
                icon: const Icon(Icons.more_vert),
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
    if (phone) _watchOrientation(size);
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
            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    _display.dismiss(widget.onClose),
                if (_current > 0)
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      _move(-1),
                if (_current + 1 < clips.length)
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      _move(1),
              },
              child: PopScope(
                canPop: !_fullScreen,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop && _fullScreen) unawaited(_exitFullScreen());
                },
                child: Focus(
                  autofocus: true,
                  child: phone
                      ? _phone(
                          context,
                          clips,
                          retry,
                          status.stalled,
                          engagement,
                        )
                      : SafeArea(
                          child: _wide(
                            context,
                            clips,
                            retry,
                            status,
                            engagement,
                          ),
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Tablet and desktop: the "Videos" header with Retry and the arrows,
  /// then the pages.
  Widget _wide(
    BuildContext context,
    List<_Clip> clips,
    VoidCallback? retry,
    PagedSnapshot status,
    bool engagement,
  ) => Column(
    children: [
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 62, end: 8),
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Videos',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (retry != null && _current >= clips.length - 1)
                TextButton(
                  onPressed: retry,
                  child: Text(status.stalled ? 'Load more' : 'Retry'),
                ),
              if (clips.length > 1) ...[
                IconButton(
                  tooltip: 'Previous video',
                  onPressed: _current > 0 ? () => _move(-1) : null,
                  icon: const Icon(Icons.keyboard_arrow_up),
                ),
                IconButton(
                  tooltip: 'Next video',
                  onPressed: _current + 1 < clips.length
                      ? () => _move(1)
                      : null,
                  icon: const Icon(Icons.keyboard_arrow_down),
                ),
              ],
            ],
          ),
        ),
      ),
      Expanded(
        child: _pager(
          clips,
          (view, index, active) => _wideClip(view, index, active, engagement),
        ),
      ),
    ],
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
          fontWeight: FontWeight.w700,
          color: AppColors.onPhotoBackground,
        ),
      ),
    ),
  );
}

/// X's scrubber: a 3 dp full-width bar along the band's bottom edge (played,
/// buffered, the rest), a 12 dp rounded pill while dragged. A drag pauses
/// the clip and shows where it would go ([onScrub]); letting go seeks there
/// and plays on if it was playing. A tap seeks at once.
class _Scrubber extends StatefulWidget {
  const _Scrubber({
    super.key,
    required this.player,
    required this.onScrub,
    required this.beginSeek,
    required this.canResume,
    this.centered = false,
  });

  final VideoPlayerController player;
  final ValueChanged<Duration?> onScrub;
  final int Function() beginSeek;
  final bool Function(VideoPlayerController, int) canResume;

  /// The bar runs through the middle of the band (full screen's row), not
  /// along its bottom edge.
  final bool centered;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<_Scrubber> {
  /// Where the drag would seek to; null when not dragging.
  Duration? _drag;
  int? _resumeIntent;

  Duration _at(double dx, double width) {
    final total = widget.player.value.duration;
    if (width <= 0) return Duration.zero;
    return total * (dx / width).clamp(0.0, 1.0);
  }

  void _start(double dx, double width) {
    final value = widget.player.value;
    if (!value.isInitialized) return;
    final intent = widget.beginSeek();
    _resumeIntent = value.isPlaying ? intent : null;
    unawaited(widget.player.pause());
    _update(dx, width);
  }

  void _update(double dx, double width) {
    if (!widget.player.value.isInitialized) return;
    final at = _at(dx, width);
    setState(() => _drag = at);
    widget.onScrub(at);
  }

  Future<void> _end() async {
    final at = _drag;
    if (at == null) return;
    setState(() => _drag = null);
    widget.onScrub(null);
    await _seek(at, resume: _resumeIntent);
  }

  void _cancel() {
    if (_drag == null) return;
    setState(() => _drag = null);
    widget.onScrub(null);
    if (_resumeIntent != null &&
        widget.canResume(widget.player, _resumeIntent!) &&
        TickerMode.valuesOf(context).enabled) {
      unawaited(widget.player.play());
    }
  }

  Future<void> _seek(Duration at, {int? resume}) async {
    final player = widget.player;
    if (resume == null) widget.beginSeek();
    await player.seekTo(at);
    if (resume != null &&
        mounted &&
        identical(widget.player, player) &&
        widget.canResume(player, resume) &&
        TickerMode.valuesOf(context).enabled) {
      await player.play();
    }
  }

  /// The position [seconds] on from now, inside the clip.
  static Duration _stepped(VideoPlayerValue value, int seconds) {
    final at = value.position + Duration(seconds: seconds);
    if (at.isNegative) return Duration.zero;
    return at > value.duration ? value.duration : at;
  }

  static String _spoken(VideoPlayerValue value, Duration at) =>
      '${videoClock(at)} of ${videoClock(value.duration)}';

  Future<void> _step(int seconds) async {
    final value = widget.player.value;
    if (!value.isInitialized) return;
    await _seek(_stepped(value, seconds));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      return ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: widget.player,
        builder: (context, value, _) => Semantics(
          slider: true,
          label: 'Seek',
          value: _spoken(value, value.position),
          increasedValue: _spoken(value, _stepped(value, 5)),
          decreasedValue: _spoken(value, _stepped(value, -5)),
          onIncrease: () => _step(5),
          onDecrease: () => _step(-5),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _start(d.localPosition.dx, width),
            onHorizontalDragUpdate: (d) => _update(d.localPosition.dx, width),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: _cancel,
            onTapUp: (d) {
              if (value.isInitialized) {
                unawaited(_seek(_at(d.localPosition.dx, width)));
              }
            },
            child: CustomPaint(
              size: Size.infinite,
              painter: _ScrubPainter(
                value: value,
                drag: _drag,
                centered: widget.centered,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _ScrubPainter extends CustomPainter {
  const _ScrubPainter({this.value, this.drag, this.centered = false});

  final VideoPlayerValue? value;
  final Duration? drag;
  final bool centered;

  @override
  void paint(Canvas canvas, Size size) {
    final dragging = drag != null;
    final height = dragging
        ? AppVideoViewer.scrubHeightActive
        : AppVideoViewer.scrubHeight;
    final inset = dragging ? AppSpacing.smd : 0.0;
    final middle = dragging || centered;
    final bar = Rect.fromLTRB(
      inset,
      middle ? (size.height - height) / 2 : size.height - height,
      size.width - inset,
      middle ? (size.height + height) / 2 : size.height,
    );
    final radius = Radius.circular(dragging ? height / 2 : 0);
    void fill(double from, double to, Color color) {
      if (to <= from) return;
      final rect = Rect.fromLTRB(
        bar.left + bar.width * from.clamp(0.0, 1.0),
        bar.top,
        bar.left + bar.width * to.clamp(0.0, 1.0),
        bar.bottom,
      );
      canvas
        ..save()
        ..clipRRect(RRect.fromRectAndRadius(bar, radius))
        ..drawRect(rect, Paint()..color = color)
        ..restore();
    }

    fill(0, 1, AppVideoViewer.scrubTrack);
    final value = this.value;
    if (value == null || !value.isInitialized) return;
    final total = value.duration.inMicroseconds;
    if (total <= 0) return;
    double part(Duration d) => d.inMicroseconds / total;
    for (final range in value.buffered) {
      fill(part(range.start), part(range.end), AppVideoViewer.scrubBuffered);
    }
    fill(0, part(drag ?? value.position), AppVideoViewer.scrubPlayed);
  }

  @override
  bool shouldRepaint(_ScrubPainter old) =>
      old.value != value || old.drag != drag || old.centered != centered;
}

/// X's More options for the phone video viewer, on its near-black sheet:
/// Auto-advance (on or off), View post, Save video (a clip that allows it,
/// on a device that can) and Report post (someone else's post).
class _MoreSheet extends StatelessWidget {
  const _MoreSheet({
    required this.autoAdvance,
    required this.save,
    required this.report,
  });

  final bool autoAdvance;
  final bool save;
  final bool report;

  @override
  Widget build(BuildContext context) {
    Widget item(
      _VideoMore action,
      IconData icon,
      String label, [
      String? sub,
    ]) => SheetOptionRow(
      icon: icon,
      label: label,
      subtitle: sub,
      onTap: () => Navigator.pop(context, action),
    );
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          item(
            _VideoMore.autoAdvance,
            Icons.playlist_play,
            'Auto-advance',
            autoAdvance ? 'On' : 'Off',
          ),
          item(_VideoMore.viewPost, Icons.open_in_new, 'View post'),
          if (save)
            item(_VideoMore.save, Icons.download_outlined, 'Save video'),
          if (report)
            item(_VideoMore.report, Icons.flag_outlined, 'Report post'),
        ],
      ),
    );
  }
}
