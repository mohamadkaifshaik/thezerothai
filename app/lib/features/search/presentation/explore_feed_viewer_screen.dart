import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../engagement/domain/engagement_feature_flag.dart';
import '../../media/data/viewer_photo_io.dart';
import '../../media/domain/processed_image.dart' show kVideoContentType;
import '../../media/domain/video_edit.dart';
import '../../posts/presentation/post_photo_screen.dart';
import '../../posts/presentation/post_video_viewer.dart';
import '../../posts/presentation/widgets/photo_bottom_panel.dart'
    show PhotoBottomPanel, kPhotoPhoneHeaderPadding;
import '../domain/explore_feed.dart';
import '../domain/explore_media.dart';
import 'bloc/explore_feed_cubit.dart';
import 'bloc/explore_feed_state.dart';
import 'widgets/explore_feed_tile.dart' show exploreEntryIsSensitive;

/// Settling on one of this many last pages asks the feed for more.
const kExploreViewerLoadMoreAhead = 3;

/// What the viewer's route needs: the Explore grid's own feed (shared, never
/// closed here) and the entry that was tapped.
@immutable
class ExploreFeedViewerArgs {
  const ExploreFeedViewerArgs({
    required this.cubit,
    required this.initialIndex,
  });

  final ExploreFeedCubit cubit;
  final int initialIndex;
}

/// The small label that says which feed a post came from. Shown only in the
/// viewer, under the top-end header control.
String exploreFeedSourceLabel(ExploreFeedSource source) => switch (source) {
  ExploreFeedSource.following => 'Following',
  ExploreFeedSource.viral => 'Trending',
  ExploreFeedSource.recommended => 'Suggested',
};

/// Explore's full-screen, swipe-through viewer: a vertical page per entry of
/// the grid's feed, opening at the tapped one and following the feed as it
/// changes (more pages, hidden posts), always on the same post.
///
/// Each photo entry reuses the app's [PostPhotoViewer] (zoom, horizontal
/// gallery paging, thumbnail strip, More menu, long-press actions sheet, and
/// [PhotoBottomPanel] with the horizontal action row and reply bar). Each
/// video entry reuses [PostVideoViewer] (its own author panel, actions,
/// controls and mini player); a sensitive video shows a placeholder (never
/// fetched) with [PhotoBottomPanel]. The shared [PhotoCloseButton] stays on
/// top; a tap on the media hides and shows all controls.
///
/// On a phone the system bars are hidden while it is open. Settling within
/// [kExploreViewerLoadMoreAhead] pages of the end asks the feed for more.
class ExploreFeedViewerScreen extends StatefulWidget {
  const ExploreFeedViewerScreen({
    super.key,
    required this.args,
    this.photoIo = const DefaultViewerPhotoIo(),
    this.createVideoController,
  });

  final ExploreFeedViewerArgs args;

  /// Reads and saves the photo on screen.
  final ViewerPhotoIo photoIo;

  /// Makes each clip's player instead of the network one (tests).
  @visibleForTesting
  final VideoPlayerController Function(String url)? createVideoController;

  @override
  State<ExploreFeedViewerScreen> createState() =>
      _ExploreFeedViewerScreenState();
}

class _ExploreFeedViewerScreenState extends State<ExploreFeedViewerScreen> {
  late List<ExploreFeedEntry> _entries;
  late int _current;
  late final PageController _pages;

  /// The close button, source label and viewer controls are shown; a tap on
  /// the media flips it.
  final _chrome = ValueNotifier<bool>(true);
  bool _changedSystemUi = false;
  bool _closing = false;
  bool _loadMoreQueued = false;
  bool _canSave = false;
  bool _zoomed = false;

  ExploreFeedCubit get _cubit => widget.args.cubit;

  @override
  void initState() {
    super.initState();
    _entries = _cubit.state.entries;
    _current = _entries.isEmpty
        ? 0
        : widget.args.initialIndex.clamp(0, _entries.length - 1);
    _pages = PageController(initialPage: _current);
    unawaited(_readCanSave());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_entries.isEmpty) {
        _close();
        return;
      }
      _hideSystemUi();
      _maybeLoadMore();
    });
  }

  Future<void> _readCanSave() async {
    bool canSave;
    try {
      canSave = await widget.photoIo.canSave();
    } on Object {
      canSave = false;
    }
    if (mounted && canSave != _canSave) setState(() => _canSave = canSave);
  }

  /// Whether this route was the top one, and the screen in landscape, at
  /// the last dependency change.
  bool? _wasCurrent;
  bool? _wasLandscape;

  /// The bars may have come back while the viewer stayed open: a page pushed
  /// over it was closed, or the video viewer's full screen (landscape, its
  /// own bar handling) ended. Hide them again then, after the frame.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final back =
        (_wasCurrent == false && current) ||
        (_wasLandscape == true && !landscape);
    _wasCurrent = current;
    _wasLandscape = landscape;
    if (!back || !_changedSystemUi) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.isCurrentOf(context) ?? true)) {
        _hideSystemUi();
      }
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _chrome.dispose();
    // Every way out (Back, the system back, an emptied feed, the mini
    // player) passes here.
    if (_changedSystemUi) {
      // The app never sets a mode itself: Flutter's default.
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        ),
      );
    }
    super.dispose();
  }

  /// On a phone, as the photo viewer: the status and navigation bars go (a
  /// swipe from the edge shows them for a moment).
  void _hideSystemUi() {
    if (MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile) return;
    _changedSystemUi = true;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
  }

  /// Leaves the viewer (once): back to the grid, or to Explore when there is
  /// nothing under it.
  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.explorePath);
    }
  }

  /// Back: as the system back, so the video viewer's full screen is left
  /// first.
  void _back() => unawaited(Navigator.of(context).maybePop());

  /// Asks for the next page after this frame when a page near the end is
  /// on screen; the feed ignores it while busy, stalled, failed or done.
  void _maybeLoadMore() {
    if (_entries.isEmpty ||
        _current < _entries.length - kExploreViewerLoadMoreAhead ||
        _loadMoreQueued) {
      return;
    }
    _loadMoreQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreQueued = false;
      if (mounted && !_cubit.isClosed) unawaited(_cubit.loadMore());
    });
  }

  void _onPage(int page) {
    if (page < 0 || page >= _entries.length) return;
    if (_current != page || _zoomed) {
      setState(() {
        _current = page;
        _zoomed = false;
      });
    }
    _maybeLoadMore();
  }

  void _onZoomChanged(bool zoomed) {
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  /// The feed changed: stay on the same post (found by id), else on the
  /// page where it was; close when nothing is left.
  void _onEntries(List<ExploreFeedEntry> next) {
    if (next.isEmpty) {
      setState(() {
        _entries = next;
        _zoomed = false;
      });
      _close();
      return;
    }
    final id = _entries.isEmpty ? null : _entries[_current].tile.postId;
    var index = id == null ? -1 : next.indexWhere((e) => e.tile.postId == id);
    if (index < 0) index = _current.clamp(0, next.length - 1);
    final oldCount = _entries.length;
    final move = index != _current;
    setState(() {
      _entries = next;
      _current = index;
      if (move) _zoomed = false;
    });
    if (!move || !_pages.hasClients) return;
    if (index < oldCount) {
      // Before the pages rebuild, so the post never leaves the screen.
      _pages.jumpToPage(index);
    } else {
      // Past the old last page: after the pages have grown to hold it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients && _current < _entries.length) {
          _pages.jumpToPage(_current);
        }
      });
    }
  }

  int? _indexOfKey(Key key) {
    if (key is! ValueKey<String>) return null;
    final i = _entries.indexWhere((e) => e.tile.postId == key.value);
    return i < 0 ? null : i;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final currentEntry = _entries.elementAtOrNull(_current);
    final currentVideo =
        currentEntry != null &&
        currentEntry.tile.kind == ExploreMediaKind.video &&
        !exploreEntryIsSensitive(currentEntry);
    final phone =
        size.width < AppBreakpoints.mobile ||
        (currentVideo && videoViewerPhoneLayout(size));
    return Theme(
      data: appViewerTheme,
      child: BlocListener<ExploreFeedCubit, ExploreFeedState>(
        bloc: _cubit,
        listenWhen: (before, after) =>
            !listEquals(before.entries, after.entries),
        listener: (context, state) => _onEntries(state.entries),
        child: Scaffold(
          backgroundColor: AppColors.photoBackground,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                key: const ValueKey('explore-viewer-pages'),
                controller: _pages,
                physics: _zoomed
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                scrollDirection: Axis.vertical,
                itemCount: _entries.length,
                onPageChanged: _onPage,
                findChildIndexCallback: _indexOfKey,
                itemBuilder: (context, i) {
                  final entry = _entries[i];
                  return _ViewerPage(
                    key: ValueKey<String>(entry.tile.postId),
                    entry: entry,
                    chrome: _chrome,
                    photoIo: widget.photoIo,
                    canSave: _canSave,
                    onClose: _close,
                    onZoomChanged: i == _current ? _onZoomChanged : null,
                    createVideoController: widget.createVideoController,
                  );
                },
              ),
              Positioned.fill(
                child: _ChromeFade(
                  chrome: _chrome,
                  child: SafeArea(
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: PhotoCloseButton(
                        phone: phone,
                        tooltip: 'Back',
                        onPressed: _back,
                      ),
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

/// Fades [child] with [chrome]; while hidden it takes no touches, no focus
/// and is out of the semantics tree.
class _ChromeFade extends StatelessWidget {
  const _ChromeFade({required this.chrome, required this.child});

  final ValueListenable<bool> chrome;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.chromeFade;
    return ValueListenableBuilder<bool>(
      valueListenable: chrome,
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

/// A copy of [entry]'s post where only the entry's own video can play (the
/// other videos lose their url, keeping every media index as it was).
pb.PostView _singleClip(ExploreFeedEntry entry) {
  final view = entry.post.deepCopy();
  final media = view.post.media;
  for (var i = 0; i < media.length; i++) {
    if (i != entry.tile.index && media[i].contentType == kVideoContentType) {
      media[i].url = '';
    }
  }
  return view;
}

/// The post view and 1-based starting index for a photo entry. If the post
/// mixes videos with photos, videos are omitted so horizontal paging stays
/// within the post's photos.
({pb.PostView view, int index}) _photoSeed(ExploreFeedEntry entry) {
  final all = entry.post.post.media;
  final hasVideo = all.any((m) => m.contentType == kVideoContentType);
  if (!hasVideo) {
    final start = all.isEmpty ? 0 : entry.tile.index.clamp(0, all.length - 1);
    return (view: entry.post, index: start + 1);
  }
  final view = entry.post.deepCopy();
  final photos = [
    for (final m in all)
      if (m.contentType != kVideoContentType) m,
  ];
  view.post.media
    ..clear()
    ..addAll(photos.isEmpty ? [entry.tile.media] : photos);
  final start = photos.indexOf(entry.tile.media);
  return (view: view, index: (start < 0 ? 0 : start) + 1);
}

/// One entry: its photo ([PostPhotoViewer]) or video ([PostVideoViewer]), or
/// a sensitive video's placeholder with [PhotoBottomPanel], plus the source
/// label pill under the top-end header control.
class _ViewerPage extends StatefulWidget {
  const _ViewerPage({
    super.key,
    required this.entry,
    required this.chrome,
    required this.photoIo,
    required this.canSave,
    required this.onClose,
    this.onZoomChanged,
    this.createVideoController,
  });

  final ExploreFeedEntry entry;
  final ValueNotifier<bool> chrome;
  final ViewerPhotoIo photoIo;
  final bool canSave;
  final VoidCallback onClose;
  final ValueChanged<bool>? onZoomChanged;
  final VideoPlayerController Function(String url)? createVideoController;

  @override
  State<_ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<_ViewerPage> {
  /// The post as the video viewer gets it: the entry's clip is its only
  /// playable one, so its own vertical pager has a single page and every
  /// vertical swipe moves between Explore entries.
  late pb.PostView _clipView = _singleClip(widget.entry);

  /// The post and 1-based start index for [PostPhotoViewer].
  late ({pb.PostView view, int index}) _photo = _photoSeed(widget.entry);

  @override
  void didUpdateWidget(_ViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry != widget.entry) {
      _clipView = _singleClip(widget.entry);
      _photo = _photoSeed(widget.entry);
    }
  }

  void _toggleChrome() => widget.chrome.value = !widget.chrome.value;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final label = _SourceLabel(source: entry.source);
    final video = entry.tile.kind == ExploreMediaKind.video;
    final header =
        MediaQuery.paddingOf(context).top +
        kPhotoPhoneHeaderPadding.vertical +
        AppSpacing.minTapTarget;
    final sourcePill = PositionedDirectional(
      top: header,
      end: AppPostsLayout.photoHeaderPadH,
      child: _ChromeFade(chrome: widget.chrome, child: label),
    );
    if (video && exploreEntryIsSensitive(entry)) {
      final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
      final engagement = isFeatureEnabled(context, kFeatureEngagement);
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleChrome,
              child: _SensitivePlaceholder(media: entry.tile.media),
            ),
          ),
          sourcePill,
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _ChromeFade(
              chrome: widget.chrome,
              child: SafeArea(
                top: false,
                child: PhotoBottomPanel(
                  view: entry.post,
                  engagement: engagement,
                  phone: phone,
                  replyBar: false,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (video) {
      return Stack(
        fit: StackFit.expand,
        children: [
          PostVideoViewer(
            key: ValueKey((entry.tile.postId, entry.tile.index)),
            view: _clipView,
            index: entry.tile.index,
            nearbyVideos: const {},
            discoveryEnabled: false,
            onClose: widget.onClose,
            chrome: widget.chrome,
            createController: widget.createVideoController,
          ),
          sourcePill,
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        PostPhotoViewer(
          key: ValueKey((entry.tile.postId, entry.tile.index)),
          view: _photo.view,
          index: _photo.index,
          chrome: widget.chrome,
          photoIo: widget.photoIo,
          canSave: widget.canSave,
          onClose: widget.onClose,
          enableHero: false,
          onZoomChanged: widget.onZoomChanged,
        ),
        sourcePill,
      ],
    );
  }
}

/// A sensitive video's stand-in: its warnings, never its picture or player.
class _SensitivePlaceholder extends StatelessWidget {
  const _SensitivePlaceholder({required this.media});

  final common.MediaRef media;

  @override
  Widget build(BuildContext context) {
    final warnings = VideoLabel.warnings(media.videoLabels);
    return ColoredBox(
      key: const ValueKey('explore-viewer-sensitive'),
      color: AppColors.photoBackground,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.visibility_off_outlined,
                color: AppColors.onPhotoBackground,
              ),
              const SizedBox(height: AppSpacing.sm),
              const Text(
                'Sensitive video',
                style: TextStyle(color: AppColors.onPhotoBackground),
              ),
              Text(
                warnings.map((label) => label.label).join(' · '),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppPhotoPanel.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Which feed the post came from: small and translucent, on a small dark
/// pill so it reads over a bright frame too.
class _SourceLabel extends StatelessWidget {
  const _SourceLabel({required this.source});

  final ExploreFeedSource source;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('explore-viewer-source-scrim'),
      decoration: BoxDecoration(
        color: AppPalette.photoScrim,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 2,
        ),
        child: Text(
          exploreFeedSourceLabel(source),
          key: const ValueKey('explore-viewer-source'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.onPhotoBackground.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }
}
