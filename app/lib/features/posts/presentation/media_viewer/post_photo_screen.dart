import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, SemanticsService;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart' show VideoPlayerController;

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/media/media_prefetch.dart';
import '../../../../shared/widgets/post/media/post_media.dart'
    show postPhotoHeroTag;
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../engagement/domain/engagement_feature_flag.dart';
import '../../../../shared/widgets/primitives/overlays/app_side_sheet.dart';
import '../../../media/data/image/viewer_photo_io.dart';
import '../../../media/domain/media_feature_flag.dart';
import '../../../media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;
import '../../../media/domain/video_edit.dart';
import '../../data/posts_repository.dart';
import '../../domain/compose_photo_seed.dart';
import '../../domain/composer_attachment_rules.dart' show kFeatureGif;
import '../../domain/posts_feature_flag.dart';
import '../../domain/reply_pickers.dart';
import '../thread/post_detail_screen.dart';
import 'viewer_post_pane.dart';
import 'viewer_wide_chrome.dart';
import 'post_video_viewer.dart';
import 'viewer_display_mode.dart';
import 'viewer_decode.dart';
import '../../../search/domain/search_feature_flags.dart';
import '../shared/loaded_post.dart';
import 'photo_actions_sheet.dart';
import 'photo_bottom_panel.dart';
import 'photo_thumb_strip.dart';

part 'photo_zoom_controller.dart';

/// How far (dp) a one-finger drag at 1x, up or down, must carry the photo on
/// a phone to close the viewer when it is let go.
const double kPhotoDismissDistance = 120;

/// How fast (dp/s) a vertical flick at 1x closes the phone viewer, however
/// short it was.
const double kPhotoDismissVelocity = 800;

/// How far a swipe to close has gone, 0 at rest to 1 at
/// [kPhotoDismissDistance]: the stage and the controls fade with it.
double _dismissProgress(double offset) =>
    (offset.abs() / kPhotoDismissDistance).clamp(0.0, 1.0);

/// The full-screen viewer. The whole photo is shown (contain, never cropped)
/// on black, edge to edge (no SafeArea around it); one tap on it hides every control (buttons, counter,
/// dots, caption, action bar) and the system bars, and the next brings them
/// back. [PostPhotoScreen.chromeVisible] is the one flag all of them follow.
class PostPhotoScreen extends StatefulWidget {
  const PostPhotoScreen({
    super.key,
    required this.postId,
    required this.index,
    this.nearbyVideos = const {},
    this.photoIo = const DefaultViewerPhotoIo(),
    this.createVideoController,
  });
  final String postId;

  /// Makes each clip's player instead of the network one (tests).
  @visibleForTesting
  final VideoPlayerController Function(String url)? createVideoController;

  /// Reads and saves the photo on screen.
  final ViewerPhotoIo photoIo;
  final Map<String, List<int>> nearbyVideos;

  /// One-based index in the original post's media list.
  final int index;

  @override
  State<PostPhotoScreen> createState() => _PostPhotoScreenState();
}

class _PostPhotoScreenState extends State<PostPhotoScreen> {
  final _chrome = ValueNotifier<bool>(true);

  /// The vertical offset of a swipe to close in progress (phones; 0 at rest).
  final _dismiss = ValueNotifier<double>(0);
  final _display = ViewerDisplayMode();
  void _closeViewer() =>
      _display.dismiss(() => closePostPhoto(context, widget.postId));

  /// Whether this device can save a photo to its gallery (read once).
  bool _canSave = false;

  /// The post's media here is a video: its viewer shows and hides its
  /// controls with [_chrome] but keeps the status bar (as X).
  bool _video = false;

  /// A video fills the window: its own controls hold the way out.
  bool _videoFullScreen = false;

  /// Keeps the viewer's subtree (the loaded post, the pages, the zoom) when
  /// a window crosses the phone width and the status bar region comes or
  /// goes around it.
  final _bodyKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _chrome.addListener(_syncSystemUi);
    unawaited(_readCanSave());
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

  /// Hidden controls take the status and navigation bars with them (they
  /// reappear on a swipe from the edge); shown controls bring them back.
  void _syncSystemUi() {
    if (_video) return;
    _display.photo(controlsVisible: _chrome.value);
  }

  @override
  void dispose() {
    _chrome
      ..removeListener(_syncSystemUi)
      ..dispose();
    _dismiss.dispose();
    _display.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The phone (X's phone app) draws Close as a round grey button with a
    // back arrow. The video viewer keeps its phone layout in landscape.
    final size = MediaQuery.sizeOf(context);
    final phone =
        size.width < AppBreakpoints.mobile ||
        (_video && videoViewerPhoneLayout(size));
    // A swipe to close dims the stage as the photo leaves (half at the
    // distance that closes it).
    final body = KeyedSubtree(
      key: _bodyKey,
      child: ValueListenableBuilder<double>(
        valueListenable: _dismiss,
        builder: (context, offset, body) => Scaffold(
          backgroundColor: offset == 0
              ? AppColors.photoBackground
              : AppColors.photoBackground.withValues(
                  alpha: 1 - _dismissProgress(offset) / 2,
                ),
          body: body,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: LoadedPost(
                postId: widget.postId,
                builder: (context, view) {
                  final index = widget.index - 1;
                  if (view.post.media.elementAtOrNull(index)?.contentType ==
                      kVideoContentType) {
                    final discover =
                        isFeatureEnabled(context, kFeatureSearch) &&
                        isFeatureEnabled(context, kFeatureTrendingMedia);
                    if (!_video) {
                      _video = true;
                      // The back button's phone look depends on it.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() {});
                      });
                    }
                    return PostVideoViewer(
                      key: ValueKey((widget.postId, index, discover)),
                      chrome: _chrome,
                      discoveryEnabled: discover,
                      view: view,
                      onClose: _closeViewer,
                      nearbyVideos: widget.nearbyVideos,
                      createController: widget.createVideoController,
                      onFullScreen: (on) =>
                          setState(() => _videoFullScreen = on),
                      index: index,
                    );
                  }
                  return PostPhotoViewer(
                    onClose: _closeViewer,
                    view: view,
                    index: widget.index,
                    chrome: _chrome,
                    dismiss: _dismiss,
                    photoIo: widget.photoIo,
                    canSave: _canSave,
                    onPageChanged: (page) => context.replace(
                      AppRouter.postPhotoPath(view.post.postId, page + 1),
                    ),
                  );
                },
              ),
            ),
            if (!_videoFullScreen)
              Positioned.fill(
                child: _DismissFade(
                  dismiss: _dismiss,
                  child: _ChromeFade(
                    chrome: _chrome,
                    child: SafeArea(
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: PhotoCloseButton(
                          phone: phone,
                          onPressed: _closeViewer,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    // On a phone, white status bar icons over the black stage, whatever the
    // app's theme. Status bar fields only: the navigation bar fields stay
    // null, so the viewer leaves the nav bar as the app set it (Android
    // skips nulls). Wider windows keep the app's own style.
    if (!phone) return body;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: body,
    );
  }
}

/// Fades [child] out as a swipe to close carries the photo away (gone at
/// [kPhotoDismissDistance]); fully shown at rest.
class _DismissFade extends StatelessWidget {
  const _DismissFade({required this.dismiss, required this.child});

  final ValueListenable<double> dismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: dismiss,
    child: child,
    builder: (context, offset, child) =>
        Opacity(opacity: 1 - _dismissProgress(offset), child: child),
  );
}

/// Fades [child] with [chrome]; while hidden it takes no touches, no focus
/// and is out of the semantics tree (the picture itself carries the "show
/// controls" action then).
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

void closePostPhoto(BuildContext context, String postId) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRouter.postPath(postId));
  }
}

/// The top-start close/back button of the photo and video viewers, a round
/// grey pill: a back arrow on phones, a cross in the top row of wider
/// windows.
class PhotoCloseButton extends StatelessWidget {
  const PhotoCloseButton({
    super.key,
    required this.phone,
    required this.onPressed,
    this.tooltip = 'Close media',
  });

  final bool phone;
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Padding(
    padding: phone
        ? kPhotoPhoneHeaderPadding
        : EdgeInsets.symmetric(
            horizontal:
                viewerBarPadding(MediaQuery.sizeOf(context).width) -
                kPhotoTapInset,
            vertical: (AppPostsLayout.viewerBar - AppSpacing.minTapTarget) / 2,
          ),
    child: ViewerRoundButton(
      tooltip: tooltip,
      onPressed: onPressed,
      // X's back arrow on phones (the app has no Dz left arrow).
      icon: phone ? DzIcons.left : DzIcons.close,
      iconSize: phone ? AppIconSize.actionViewer : null,
    ),
  );
}

/// The full-screen photo stage and chrome used by [PostPhotoScreen] and
/// Explore's viewer: zoomable photos, horizontal gallery paging, thumbnail
/// strip, ALT and More menu; on a phone the long-press actions sheet and
/// [PhotoBottomPanel], wider the arrows, the counter and the post beside it.
class PostPhotoViewer extends StatefulWidget {
  const PostPhotoViewer({
    super.key,
    required this.view,
    required this.index,
    required this.chrome,
    this.dismiss,
    this.photoIo = const DefaultViewerPhotoIo(),
    this.canSave = false,
    this.onPageChanged,
    this.onClose,
    this.enableHero = true,
    this.onZoomChanged,
    this.label,
    this.pager,
  });
  final pb.PostView view;

  /// One-based initial media index in [view].
  final int index;
  final ValueNotifier<bool> chrome;

  /// The offset of a swipe to close in progress (the screen's stage and
  /// Close fade with it). Null disables vertical swipe-to-dismiss (e.g.
  /// inside a vertical pager such as Explore's viewer).
  final ValueNotifier<double>? dismiss;
  final ViewerPhotoIo photoIo;

  /// Whether this device can save a photo to its gallery.
  final bool canSave;

  /// Called with the zero-based page index when the gallery turns a page.
  /// When null, the viewer tracks the active photo locally without replacing
  /// the route.
  final ValueChanged<int>? onPageChanged;

  /// Called when Escape or swipe-to-dismiss closes the viewer. Defaults to
  /// [closePostPhoto].
  final VoidCallback? onClose;

  /// Whether to wrap each photo in the post card's [Hero] tag.
  final bool enableHero;

  /// Called when the active photo enters or leaves zoomed state.
  final ValueChanged<bool>? onZoomChanged;

  /// Stands in the top row beside the counter on tablets and desktop (which
  /// Explore feed the post came from).
  final Widget? label;

  /// The posts before and after, in Explore's viewer: two arrows on tablets
  /// and desktop, and the up and down keys.
  final ViewerPager? pager;

  @override
  State<PostPhotoViewer> createState() => _PostPhotoViewerState();
}

class _PostPhotoViewerState extends State<PostPhotoViewer>
    with SingleTickerProviderStateMixin {
  /// The height the bottom panel (with the dots and the safe area under it)
  /// takes while it is shown; the photo is contained in the area above it,
  /// as on X.
  final _panelInset = ValueNotifier<double>(0);

  bool _showDetails = true;

  /// Tablets and desktop: ALT is on, for every photo that has alt text.
  bool _altShown = false;
  bool _zoomed = false;

  /// The photo is being loaded for Post Photo or Share: another hold (and
  /// so another Post Photo or Share) is ignored until it is done.
  bool _busy = false;
  late int _currentIndex;
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.index;
    final last = math.max(0, widget.view.post.media.length - 1);
    _pages = PageController(initialPage: (_currentIndex - 1).clamp(0, last));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prefetchAdjacent((_currentIndex - 1).clamp(0, last));
    });
  }

  void _prefetchAdjacent(int page) {
    final media = widget.view.post.media;
    for (final offset in const [1, -1]) {
      final target = page + offset;
      if (target < 0 || target >= media.length) continue;
      prefetchMediaRef(context, media[target], includeFull: true);
    }
  }

  /// Paging is allowed only while the picture is not zoomed in past its
  /// opening fit, so a pan on a zoomed picture never turns the page.
  void _onZoomed(bool zoomed) {
    if (zoomed != _zoomed) {
      setState(() => _zoomed = zoomed);
      widget.onZoomChanged?.call(zoomed);
    }
  }

  void _toggleChrome() => widget.chrome.value = !widget.chrome.value;

  void _close() => _dismissal.dismiss(
    widget.onClose ?? () => closePostPhoto(context, widget.view.post.postId),
  );

  @override
  void didUpdateWidget(covariant PostPhotoViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _currentIndex = widget.index;
      if (_zoomed) {
        _zoomed = false;
        widget.onZoomChanged?.call(false);
      }
      final target = widget.index - 1;
      if (_pages.hasClients &&
          target >= 0 &&
          target < widget.view.post.media.length &&
          _pages.page?.round() != target) {
        _pages.jumpToPage(target);
      }
    }
  }

  @override
  void dispose() {
    _springBack.dispose();
    _panelInset.dispose();
    _pages.dispose();
    super.dispose();
  }

  /// Where a swipe to close has carried the finger, also under reduced
  /// motion (when the photo itself stays put).
  double _dragOffset = 0;
  double _springFrom = 0;
  final _dismissal = ViewerDismissal();
  late final AnimationController _springBack = AnimationController(
    vsync: this,
    duration: AppMotion.expoOutShort,
  )..addListener(_onSpringBack);

  void _onSpringBack() {
    final dismiss = widget.dismiss;
    if (dismiss == null) return;
    dismiss.value =
        _springFrom * (1 - AppMotion.expoOut.transform(_springBack.value));
  }

  /// A one-finger drag at 1x on a phone: the page follows it (not under
  /// reduced motion) and the stage and controls fade.
  void _onDismissDrag(double offset) {
    final dismiss = widget.dismiss;
    if (dismiss == null) return;
    _springBack.stop();
    _dragOffset = offset;
    if (!MediaQuery.disableAnimationsOf(context)) dismiss.value = offset;
  }

  /// The drag let go: far or fast enough, up or down, closes the viewer;
  /// otherwise the page springs back (jumps under reduced motion).
  void _onDismissEnd(double velocity) {
    final dismiss = widget.dismiss;
    final offset = _dragOffset;
    _dragOffset = 0;
    if (dismiss == null) return;
    if (offset.abs() >= kPhotoDismissDistance ||
        velocity.abs() >= kPhotoDismissVelocity) {
      _close();
      return;
    }
    if (dismiss.value == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      dismiss.value = 0;
      return;
    }
    _springFrom = dismiss.value;
    unawaited(_springBack.forward(from: 0));
  }

  /// What the hold sheet may offer for [item], or null when nothing (a GIF
  /// is shown as a still frame: no posting, saving or sharing one frame of
  /// it).
  ({bool post, bool save, bool share})? _sheetFor(
    BuildContext context,
    common.MediaRef item,
  ) {
    if (item.contentType == kGifContentType) return null;
    final post =
        isFeatureEnabled(context, kFeaturePosts) &&
        ReplyPickers(
          mediaFlag: isFeatureEnabled(context, kFeatureMedia),
          gifFlag: isFeatureEnabled(context, kFeatureGif),
          mediaSub: context.read<PostsRepository>().subFeatureEnabled(
            kPostsSubFeatureMedia,
          ),
          gifSub: context.read<PostsRepository>().subFeatureEnabled(
            kFeatureGif,
          ),
        ).photo;
    final options = (
      post: post,
      save: widget.canSave,
      share: widget.photoIo.canShare,
    );
    return options.post || options.save || options.share ? options : null;
  }

  /// A hold on the photo: the sheet, then what was chosen in it. [context]
  /// is under `appViewerTheme`, so the sheet is the viewers' black.
  Future<void> _hold(
    BuildContext context,
    common.MediaRef item,
    ({bool post, bool save, bool share}) options,
  ) async {
    if (_busy) return;
    final action = await showPhotoActionsSheet(
      context,
      canPost: options.post,
      canSave: options.save,
      canShare: options.share,
    );
    if (!mounted || action == null || _busy) return;
    switch (action) {
      case PhotoSheetAction.post:
        await _postPhoto(item);
      case PhotoSheetAction.save:
        await _save(item);
      case PhotoSheetAction.share:
        await _share(item);
    }
  }

  Future<void> _postPhoto(common.MediaRef item) =>
      _withPhotoBytes(item, (bytes) {
        // The viewer stays mounted under the composer, so its restore on
        // leaving does not run: bring the controls, and with them the system
        // bars, back before the composer shows.
        widget.chrome.value = true;
        unawaited(
          context.push(AppRouter.composePath, extra: ComposePhotoSeed(bytes)),
        );
      });

  Future<void> _share(common.MediaRef item) {
    // The viewer's rect: an iPad's share popover needs an anchor.
    final box = context.findRenderObject() as RenderBox?;
    final anchor = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    return _withPhotoBytes(
      item,
      (bytes) => widget.photoIo.share(bytes, anchor: anchor),
    );
  }

  /// Post Photo and Share: hands the photo's bytes to [use]. When they can't
  /// be had (offline, still loading, not an image) one snackbar says so.
  Future<void> _withPhotoBytes(
    common.MediaRef item,
    FutureOr<void> Function(Uint8List bytes) use,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    _busy = true;
    try {
      final bytes = await widget.photoIo.bytesOf(item.url);
      if (!mounted) return;
      // Awaited inside the try: `share` may also throw before its future.
      await use(bytes);
    } on Object {
      if (!mounted) return;
      messenger.showAppSnack('Could not load the photo.');
    } finally {
      _busy = false;
    }
  }

  /// Without room for the pane: the post and its replies in a side sheet over
  /// the photo, instead of a page pushed over it.
  void _showPostSheet(BuildContext context) => showAppSideSheet<void>(
    context: context,
    semanticLabel: 'Post',
    builder: (_) => PostDetailScreen(postId: widget.view.post.postId),
  );

  /// Arrows and keys: turn the page; [_onPage] then updates the location.
  void _move(int offset) {
    final next = _currentIndex + offset;
    if (next < 1 || next > widget.view.post.media.length) return;
    if (!_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(next - 1);
    } else {
      unawaited(
        _pages.animateToPage(
          next - 1,
          duration: AppMotion.expoOutShort,
          curve: AppMotion.expoOut,
        ),
      );
    }
  }

  /// The ⋮ menu's Save photo: the photo's bytes to the gallery (a browser
  /// downloads them), and a snackbar either way, also when the viewer was closed meanwhile (the
  /// messenger is the app's, above the viewer).
  Future<void> _save(common.MediaRef item) async {
    final messenger = ScaffoldMessenger.of(context);
    final io = widget.photoIo;
    final download = !widget.canSave && io.canDownload;
    var message = download ? 'Photo downloaded.' : 'Saved to gallery.';
    try {
      final bytes = await io.bytesOf(item.url);
      // Awaited inside the try: `save` may also throw before its future.
      await (download ? io.download(bytes) : io.save(bytes));
    } on Object {
      message = download
          ? 'Could not download the photo.'
          : 'Could not save the photo to your gallery.';
    }
    messenger.showAppSnack(message);
  }

  int? _mouseStartPage;

  void _mouseDown(PointerDownEvent e) {
    _mouseStartPage =
        e.kind == PointerDeviceKind.mouse &&
            e.buttons == kPrimaryButton &&
            !_zoomed &&
            _pages.hasClients
        ? _pages.page?.round()
        : null;
  }

  void _mouseMove(PointerMoveEvent e) {
    if (_mouseStartPage == null || !_pages.hasClients) return;
    final position = _pages.position;
    position.jumpTo(
      (position.pixels - e.delta.dx).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _mouseEnd(PointerEvent e) {
    final start = _mouseStartPage;
    _mouseStartPage = null;
    if (start == null || !_pages.hasClients) return;
    final moved = (_pages.page ?? start.toDouble()) - start;
    // A fifth of a page is enough to turn it, as a fling would.
    final target = moved > .2
        ? start + 1
        : moved < -.2
        ? start - 1
        : start;
    final last = widget.view.post.media.length - 1;
    unawaited(
      _pages.animateToPage(
        target.clamp(0, last),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.expoOutShort,
        curve: AppMotion.expoOut,
      ),
    );
  }

  /// A page turn (swipe, drag, arrow or key). Replaces the selected-image
  /// location so Close still returns to the post. On a phone, where no
  /// counter shows it, the new page is announced to screen readers.
  void _onPage(int page) {
    if (page + 1 == _currentIndex) return;
    final media = widget.view.post.media;
    if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          'Photo ${page + 1} of ${media.length}',
          Directionality.of(context),
        ),
      );
    }
    // A spring-back in flight ends here: a video page replaces this viewer
    // (and its controller), which would leave the stage faded.
    _springBack.stop();
    widget.dismiss?.value = 0;
    if (media[page].contentType == kVideoContentType) {
      widget.chrome.value = true;
    }
    if (widget.onPageChanged != null) {
      widget.onPageChanged!(page);
    } else {
      setState(() {
        _currentIndex = page + 1;
        if (_zoomed) {
          _zoomed = false;
          widget.onZoomChanged?.call(false);
        }
      });
    }
    _prefetchAdjacent(page);
  }

  /// The bottom of the controls: reports its height, so the photo can keep
  /// clear of it.
  Widget _bottom(Widget child) => Align(
    // Keyed: the arrows before it come and go (zoom, gallery ends) and must
    // not take over its element.
    key: const ValueKey('photo-panel'),
    alignment: Alignment.bottomCenter,
    child: _SizeReporter(
      onHeight: (height) =>
          _panelInset.value = height + MediaQuery.paddingOf(context).bottom,
      onGone: () {
        if (mounted) _panelInset.value = 0;
      },
      child: child,
    ),
  );

  void _viewPost() =>
      unawaited(context.push(AppRouter.postPath(widget.view.post.postId)));

  /// A phone's controls (X's phone app), over the photo: More options (Save
  /// photo, View post) at the top end, across from the screen's Close, and
  /// the panel with the gallery's thumbnail strip. No arrows or counter: the
  /// strip and swiping turn the page.
  Widget _phoneControls(List<common.MediaRef> media, bool engagement) {
    final item = media[_currentIndex - 1];
    return SafeArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: AlignmentDirectional.topEnd,
            child: Padding(
              padding: kPhotoPhoneHeaderPadding,
              child: PhotoMoreMenu(
                onViewPost: _viewPost,
                // A GIF is shown as a still frame: no saving one frame of an
                // animation.
                onSave: widget.canSave && item.contentType != kGifContentType
                    ? () => unawaited(_save(item))
                    : null,
              ),
            ),
          ),
          _bottom(
            PhotoBottomPanel(
              view: widget.view,
              engagement: engagement,
              phone: true,
              altText: item.altText,
              strip: media.length > 1 && !_zoomed
                  ? PhotoThumbStrip(
                      media: media,
                      current: _currentIndex - 1,
                      onSelect: (i) => _move(i - (_currentIndex - 1)),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  /// Tablets and desktop: everything stands around the photo and only the
  /// two arrows on it. The top row holds the counter, ALT, More options and
  /// Hide or Show post; under the photo are the alt text while ALT is on and
  /// the thumbnails, then what the post beside it ([pane]) would show: one
  /// row while that is hidden, the panel where a window has no room for it.
  Widget _wideControls(
    BuildContext context, {
    required List<common.MediaRef> media,
    required bool pane,
    required bool engagement,
  }) {
    final item = media[_currentIndex - 1];
    final options = _sheetFor(context, item);
    final still = item.contentType == kGifContentType;
    final canSave = widget.canSave || widget.photoIo.canDownload;
    final alt = item.altText.trim();
    // The pages run with the reading direction (the PageView mirrors in a
    // right-to-left language), so Previous sits at the start and its chevron
    // points toward the start.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget edge(AlignmentGeometry side, Widget child) => Align(
      alignment: side,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.smd),
        child: child,
      ),
    );
    final next = !_zoomed && _currentIndex < media.length
        ? ViewerRoundButton(
            tooltip: 'Next image',
            onPressed: () => _move(1),
            icon: rtl ? DzIcons.back : DzIcons.chevronRight,
            size: AppPostsLayout.viewerArrow,
          )
        : null;
    final pager = _zoomed ? null : widget.pager;
    final hidden = pane && !_showDetails;
    // A phone on its side has no height for the thumbnails.
    final strip = media.length > 1 && !_short(context)
        ? PhotoThumbStrip(
            media: media,
            current: _currentIndex - 1,
            onSelect: (i) => _move(i - (_currentIndex - 1)),
            thumb: hidden
                ? AppPostsLayout.viewerThumbRow
                : AppPostsLayout.viewerThumb,
          )
        : null;
    final controls = SafeArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_zoomed && _currentIndex > 1)
            edge(
              AlignmentDirectional.centerStart,
              ViewerRoundButton(
                tooltip: 'Previous image',
                onPressed: () => _move(-1),
                icon: rtl ? DzIcons.chevronRight : DzIcons.back,
                size: AppPostsLayout.viewerArrow,
              ),
            ),
          if (pager != null)
            edge(
              AlignmentDirectional.centerEnd,
              ViewerPagerArrows(pager: pager, noun: 'post', middle: next),
            )
          else if (next != null)
            edge(AlignmentDirectional.centerEnd, next),
          Align(
            alignment: Alignment.topCenter,
            child: ViewerTopBar(
              title: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.smd,
                children: [
                  ?widget.label,
                  if (media.length > 1)
                    ViewerTitle('$_currentIndex of ${media.length}'),
                ],
              ),
              actions: [
                if (alt.isNotEmpty)
                  AltChip(
                    shown: _altShown,
                    onPressed: () => setState(() => _altShown = !_altShown),
                  ),
                PhotoMoreMenu(
                  onViewPost: _viewPost,
                  onSave: canSave && !still
                      ? () => unawaited(_save(item))
                      : null,
                  onPost: options?.post ?? false
                      ? () => unawaited(_postPhoto(item))
                      : null,
                  onShare: options?.share ?? false
                      ? () => unawaited(_share(item))
                      : null,
                ),
              ],
              post: ViewerPostButton(
                shown: pane && _showDetails,
                onPressed: () => pane
                    ? setState(() => _showDetails = !_showDetails)
                    : _showPostSheet(context),
              ),
            ),
          ),
          _bottom(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_altShown && alt.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      0,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppPostsLayout.viewerAltCardMax,
                      ),
                      child: AltCard(text: alt),
                    ),
                  ),
                if (strip != null && !hidden)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.smd,
                    ),
                    child: strip,
                  ),
                if (hidden)
                  ViewerPostRow(
                    view: widget.view,
                    engagement: engagement,
                    middle: strip == null
                        ? null
                        : SizedBox(
                            width: math.min(
                              media.length * strip.box,
                              MediaQuery.sizeOf(context).width / 3,
                            ),
                            child: strip,
                          ),
                  )
                else if (!pane)
                  PhotoBottomPanel(view: widget.view, engagement: engagement),
              ],
            ),
          ),
        ],
      ),
    );
    if (!_short(context)) return controls;
    // The top row is over the photo here: a scrim, so white reads on any.
    return Stack(
      fit: StackFit.expand,
      children: [
        const Align(
          alignment: Alignment.topCenter,
          child: IgnorePointer(
            child: SizedBox(
              height: AppPostsLayout.photoScrimTopHeight,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AppGradients.photoScrimTop),
              ),
            ),
          ),
        ),
        controls,
      ],
    );
  }

  /// A phone on its side: as wide as a tablet, but the photo keeps the whole
  /// height.
  bool _short(BuildContext context) =>
      MediaQuery.sizeOf(context).height < AppPostsLayout.viewerMinHeight;

  /// Tablets and desktop: the photo in the space the controls leave, and the
  /// whole area while they are hidden.
  Widget _betweenControls(BuildContext context, Widget content) =>
      ListenableBuilder(
        listenable: Listenable.merge([_panelInset, widget.chrome]),
        builder: (context, child) => AnimatedPadding(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.chromeFade,
          curve: Curves.easeOut,
          padding: !widget.chrome.value
              ? EdgeInsets.zero
              : EdgeInsets.only(
                  top: _short(context)
                      ? 0
                      : MediaQuery.paddingOf(context).top +
                            AppPostsLayout.viewerBar,
                  bottom: _panelInset.value,
                  left: _sideMargin(context),
                  right: _sideMargin(context),
                ),
          child: child,
        ),
        child: content,
      );

  /// Room for the arrows beside the photo while the post is hidden.
  double _sideMargin(BuildContext context) =>
      _hasPane(context) && !_showDetails ? AppPostsLayout.viewerSideMargin : 0;

  bool _hasPane(BuildContext context) =>
      ViewerPostPane.widthFor(MediaQuery.sizeOf(context).width) != null;

  Widget _page(BuildContext context, int i, List<common.MediaRef> media) {
    final item = media[i];
    if (item.contentType == kVideoContentType) {
      // The selected video has its own vertical viewer. While swiping a
      // gallery only its poster should appear on the neighbouring page.
      return item.thumbUrl.isEmpty ||
              VideoLabel.warnings(item.videoLabels).isNotEmpty
          ? const SizedBox.expand()
          : AppNetworkImage(
              item.thumbUrl,
              fit: BoxFit.contain,
              placeholder: const SizedBox.shrink(),
              errorBuilder: (_) => const SizedBox.shrink(),
            );
    }
    // Opening a viewer must not silently start an animated GIF.
    final url = item.contentType == kGifContentType ? item.thumbUrl : item.url;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final rawPicture = url.isEmpty
        ? const Center(
            child: DzIcon(DzIcons.image, color: AppColors.onPhotoBackground),
          )
        : AppNetworkImage(
            url,
            fit: BoxFit.contain,
            decodeWidth: viewerDecodeWidth(
              viewport: MediaQuery.sizeOf(context),
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              width: item.width,
              height: item.height,
            ),
            placeholder: const Center(child: AppSpinner(size: AppIconSize.xl)),
            errorBuilder: (_) => const Center(
              child: DzIcon(DzIcons.image, color: AppColors.onPhotoBackground),
            ),
          );
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final heroPostId = widget.view.post.postId;
    final picture = widget.enableHero && !reduceMotion && heroPostId.isNotEmpty
        ? Hero(tag: postPhotoHeroTag(heroPostId, i), child: rawPicture)
        : rawPicture;
    // A phone (X) also has swipe up or down to close and the hold sheet.
    // [sheetContext] is under `appViewerTheme` there, for the sheet.
    Widget photoPage(BuildContext sheetContext) {
      final options = phone ? _sheetFor(sheetContext, item) : null;
      final hold = options == null
          ? null
          : () => unawaited(_hold(sheetContext, item, options));
      final canDismiss = phone && widget.dismiss != null;
      final photo = _ZoomablePhoto(
        key: ValueKey('photo-$i'),
        aspect: item.width > 0 && item.height > 0
            ? item.width / item.height
            : 0,
        onTap: _toggleChrome,
        onZoomed: _onZoomed,
        onDismissDrag: canDismiss ? _onDismissDrag : null,
        onDismissEnd: canDismiss ? _onDismissEnd : null,
        // With nothing to offer a hold still does nothing: it never acts as
        // the tap that hides the controls.
        onLongPress: phone ? (hold ?? () {}) : null,
        // Its description is the page's.
        child: ExcludeSemantics(child: picture),
      );
      return Semantics(
        image: true,
        button: true,
        label: item.altText.isEmpty
            ? 'Image ${i + 1} of ${media.length}'
            : item.altText,
        // The one way for a screen reader to bring the controls back once
        // they are hidden (and to hide them again).
        hint: 'Double tap to show or hide the controls',
        onTap: _toggleChrome,
        // The hold sheet, where it has something to offer.
        onLongPress: hold,
        // Screen readers turn the page with these (there are no arrows on a
        // phone).
        customSemanticsActions: {
          if (i > 0)
            CustomSemanticsAction(label: 'Previous photo'): () => _move(-1),
          if (i < media.length - 1)
            CustomSemanticsAction(label: 'Next photo'): () => _move(1),
        },
        // On a phone (X) the photo always takes the whole screen, under the
        // controls, so hiding them does not move it; a swipe to close
        // carries it. Wider, it sits between the controls while they are
        // shown and takes the whole area when they are hidden.
        child: phone
            ? (widget.dismiss == null
                  ? photo
                  : ValueListenableBuilder<double>(
                      valueListenable: widget.dismiss!,
                      child: photo,
                      builder: (context, offset, photo) => Transform.translate(
                        offset: Offset(0, i == _currentIndex - 1 ? offset : 0),
                        child: photo,
                      ),
                    ))
            : _betweenControls(context, photo),
      );
    }

    return phone
        ? Theme(
            data: appViewerTheme,
            child: Builder(builder: photoPage),
          )
        : photoPage(context);
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.view.post.media;
    if (_currentIndex < 1 || _currentIndex > media.length) {
      return const Center(
        child: Text(
          'This image is not available.',
          style: TextStyle(color: AppColors.onPhotoBackground),
        ),
      );
    }
    // The window decides, not the viewer's own box: under 600 dp the phone's
    // controls; from 840 dp the post stands beside the photo; between them
    // "Show post" opens it in a side sheet.
    final window = MediaQuery.sizeOf(context).width;
    final phone = window < AppBreakpoints.mobile;
    final paneWidth = ViewerPostPane.widthFor(window);
    final engagement = isFeatureEnabled(context, kFeatureEngagement);
    final controls = _ChromeFade(
      chrome: widget.chrome,
      child: phone
          ? _phoneControls(media, engagement)
          : Theme(
              data: appViewerTheme,
              child: Builder(
                builder: (context) => _wideControls(
                  context,
                  media: media,
                  pane: paneWidth != null,
                  engagement: engagement,
                ),
              ),
            ),
    );
    return Focus(
      autofocus: true,
      // For the shortcuts alone: Tab goes to the buttons.
      skipTraversal: true,
      onKeyEvent: (_, event) => _onKey(context, event),
      child: Row(
        children: [
          Expanded(
            child: Stack(
              children: [
                // The picture fills the whole area, edge to edge.
                Positioned.fill(
                  // A mouse drag is turned into a page drag here: the zoom
                  // area's gesture claims it first otherwise.
                  child: Listener(
                    onPointerDown: _mouseDown,
                    onPointerMove: _mouseMove,
                    onPointerUp: _mouseEnd,
                    onPointerCancel: _mouseEnd,
                    child: PageView.builder(
                      controller: _pages,
                      physics: _zoomed
                          ? const NeverScrollableScrollPhysics()
                          : const PageScrollPhysics(),
                      itemCount: media.length,
                      onPageChanged: _onPage,
                      itemBuilder: (context, i) => _page(context, i, media),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: widget.dismiss == null
                      ? controls
                      : _DismissFade(dismiss: widget.dismiss!, child: controls),
                ),
              ],
            ),
          ),
          if (paneWidth != null && _showDetails)
            _SlidingPane(
              chrome: widget.chrome,
              width: paneWidth,
              child: SafeArea(
                left: false,
                child: ViewerPostPane(
                  postId: widget.view.post.postId,
                  width: paneWidth,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Escape closes the viewer; the arrow keys turn the page, but not while a
  /// reply is typed beside the photo (they move its caret).
  KeyEventResult _onKey(BuildContext context, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (viewerIsTyping) return KeyEventResult.ignored;
    final turn = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => widget.pager?.previous,
      LogicalKeyboardKey.arrowDown => widget.pager?.next,
      _ => null,
    };
    if (turn != null) {
      turn();
      return KeyEventResult.handled;
    }
    if (step == 0) return KeyEventResult.ignored;
    // The pages mirror in a right-to-left language: the left arrow then moves
    // to the next image.
    _move(Directionality.of(context) == TextDirection.rtl ? -step : step);
    return KeyEventResult.handled;
  }
}

/// Reports its child's height after layout (and 0 when it leaves the tree),
/// so the viewer can keep the photo clear of the bottom panel at any text
/// scale.
class _SizeReporter extends StatefulWidget {
  const _SizeReporter({
    required this.child,
    required this.onHeight,
    required this.onGone,
  });

  final Widget child;
  final ValueChanged<double> onHeight;
  final VoidCallback onGone;

  @override
  State<_SizeReporter> createState() => _SizeReporterState();
}

class _SizeReporterState extends State<_SizeReporter> {
  double _last = -1;

  void _measure() {
    if (!mounted) return;
    final height = context.size?.height ?? 0;
    if (height != _last) {
      _last = height;
      widget.onHeight(height);
    }
  }

  @override
  void dispose() {
    // After this frame (not while the tree is torn down); the viewer's
    // callback checks that it is still mounted.
    final gone = widget.onGone;
    WidgetsBinding.instance.addPostFrameCallback((_) => gone());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    // Also when the child resizes on its own (an opened caption, text
    // scale): the notifier reports it, and the height is read after layout.
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        return false;
      },
      child: SizeChangedLayoutNotifier(child: widget.child),
    );
  }
}

/// The details pane beside the photo. It is part of the controls: while they
/// are hidden its width closes to nothing (the photo takes it) with a fade,
/// the pane sliding out to the right behind the shrinking edge, and it opens
/// again with them. Reduced motion skips the animation. It stays mounted, so
/// its scroll position survives, but takes no touches, focus or semantics
/// while closed.
class _SlidingPane extends StatelessWidget {
  const _SlidingPane({
    required this.chrome,
    required this.width,
    required this.child,
  });

  final ValueListenable<bool> chrome;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.chromeFade;
    return ValueListenableBuilder<bool>(
      valueListenable: chrome,
      child: child,
      builder: (context, visible, child) => AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        width: visible ? width : 0,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(),
        child: OverflowBox(
          alignment: AlignmentDirectional.centerEnd,
          minWidth: width,
          maxWidth: width,
          child: IgnorePointer(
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
        ),
      ),
    );
  }
}
