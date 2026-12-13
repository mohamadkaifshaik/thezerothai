import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, SemanticsService;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/media/media_cache_key.dart';
import '../../../../shared/media/media_prefetch.dart';
import '../../../../shared/widgets/post/media/post_media.dart'
    show postPhotoHeroTag;
import '../../../../core/widgets/layout/tablet_layout.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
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
import 'post_video_viewer.dart';
import 'viewer_decode.dart';
import '../../../search/domain/search_feature_flags.dart';
import '../shared/loaded_post.dart';
import 'photo_actions_sheet.dart';
import 'photo_bottom_panel.dart';
import 'photo_thumb_strip.dart';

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
  });
  final String postId;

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
  bool _changedSystemUi = false;

  /// Whether this device can save a photo to its gallery (read once).
  bool _canSave = false;

  /// The post's media here is a video: its viewer shows and hides its
  /// controls with [_chrome] but keeps the status bar (as X).
  bool _video = false;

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
    _changedSystemUi = true;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        _chrome.value ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
  }

  @override
  void dispose() {
    _chrome
      ..removeListener(_syncSystemUi)
      ..dispose();
    _dismiss.dispose();
    // Leaving the viewer always restores the bars.
    if (_changedSystemUi) {
      // The app never sets a system UI mode itself, so this is Flutter's
      // default: manual with every overlay shown.
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        ),
      );
    }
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
                      onClose: () => closePostPhoto(context, widget.postId),
                      nearbyVideos: widget.nearbyVideos,
                      index: index,
                    );
                  }
                  return PostPhotoViewer(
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
                        onPressed: () => closePostPhoto(context, widget.postId),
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

/// The top-start close/back button of the photo and video viewers: a round
/// grey back-arrow pill on phones, and a pearl-wash close button on wider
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
        : const EdgeInsets.all(AppSpacing.sm),
    child: _PhotoButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icons.close,
      // X's back arrow (the app has no Dz left arrow).
      glyph: phone
          ? const Icon(
              Icons.arrow_back,
              size: AppIconSize.actionViewer,
              color: AppColors.onPhotoBackground,
            )
          : null,
      fill: phone ? AppPhotoPanel.pill : null,
    ),
  );
}

/// A round control over the black stage: a pearl wash (or [fill]) and a
/// white glyph (the PostPhoto designs).
class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.glyph,
    this.fill,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;

  /// Drawn instead of [icon] (the phone's Dz glyphs).
  final Widget? glyph;

  /// The circle's colour instead of the pearl wash (X's grey on phones).
  final Color? fill;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: glyph ?? Icon(icon),
    style: IconButton.styleFrom(
      minimumSize: const Size.square(AppPostsLayout.photoButton),
      backgroundColor:
          fill ??
          AppColors.onPhotoBackground.withValues(
            alpha: AppPostsLayout.photoButtonTint,
          ),
      foregroundColor: AppColors.onPhotoBackground,
    ),
  );
}

/// "2 / 3" in a pill at the top centre of the stage (tablet and desktop).
class _PhotoCounter extends StatelessWidget {
  const _PhotoCounter({required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.onPhotoBackground.withValues(
        alpha: AppPostsLayout.photoButtonTint,
      ),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs + 2,
      ),
      child: Text(
        '$index / $count',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: AppColors.onPhotoBackground,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// The full-screen photo stage and chrome used by [PostPhotoScreen] and
/// Explore's viewer: zoomable photos, horizontal gallery paging, thumbnail
/// strip (phone) or arrows/counter/details pane (wide), More menu, long-press
/// actions sheet, and [PhotoBottomPanel].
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

  @override
  State<PostPhotoViewer> createState() => _PostPhotoViewerState();
}

class _PostPhotoViewerState extends State<PostPhotoViewer>
    with SingleTickerProviderStateMixin {
  /// The height the bottom panel (with the dots and the safe area under it)
  /// takes while it is shown; the photo is contained in the area above it,
  /// as on X. Zero without a panel (the details pane, or controls hidden).
  final _panelInset = ValueNotifier<double>(0);

  bool _showDetails = true;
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

  void _close() =>
      (widget.onClose ??
      () => closePostPhoto(context, widget.view.post.postId))();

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
  bool _closing = false;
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
    if (_closing || dismiss == null) return;
    if (offset.abs() >= kPhotoDismissDistance ||
        velocity.abs() >= kPhotoDismissVelocity) {
      _closing = true;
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
        await _withPhotoBytes(item, (bytes) {
          // The viewer stays mounted under the composer, so its restore on
          // leaving does not run: bring the controls, and with them the
          // system bars, back before the composer shows.
          widget.chrome.value = true;
          unawaited(
            this.context.push(
              AppRouter.composePath,
              extra: ComposePhotoSeed(bytes),
            ),
          );
        });
      case PhotoSheetAction.save:
        await _save(item);
      case PhotoSheetAction.share:
        // The viewer's rect: an iPad in a narrow window is a "phone" here,
        // and its share popover needs an anchor.
        final box = this.context.findRenderObject() as RenderBox?;
        final anchor = box != null && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null;
        await _withPhotoBytes(
          item,
          (bytes) => widget.photoIo.share(bytes, anchor: anchor),
        );
    }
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
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not load the photo.')),
      );
    } finally {
      _busy = false;
    }
  }

  /// The details pane's width outside the tablet layout (and its cap on
  /// it).
  static const double _paneWidth = 380;

  /// The viewer width the pane needs outside the tablet layout.
  static const double _legacyPaneFrom = 1000;

  /// Band A of the tablet layout: the post and its replies in a side sheet
  /// (code SS) over the photo, instead of a page pushed over it.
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

  /// The ⋮ menu's Save photo: the photo's bytes to the gallery, and a
  /// snackbar either way, also when the viewer was closed meanwhile (the
  /// messenger is the app's, above the viewer).
  Future<void> _save(common.MediaRef item) async {
    final messenger = ScaffoldMessenger.of(context);
    var message = 'Saved to gallery.';
    try {
      final bytes = await widget.photoIo.bytesOf(item.url);
      // Awaited inside the try: `save` may also throw before its future.
      await widget.photoIo.save(bytes);
    } on Object {
      message = 'Could not save the photo to your gallery.';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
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

  /// Everything that sits over the picture and hides on a tap: the top
  /// scrim, previous/next, the post button, the counter and the bottom
  /// panel (author, text, actions, reply bar; beside the details pane it is
  /// not shown, the pane holds the same). A phone (X's phone app) has none
  /// of the scrim, arrows, post button or counter: More options (Save photo,
  /// View post) at the top end, across from the screen's Close, and the
  /// phone panel with the gallery's thumbnail strip.
  Widget _chromeLayer(
    BuildContext context, {
    required List<common.MediaRef> media,
    required bool wide,
    required bool sheet,
    required double window,
    required bool engagement,
  }) {
    final captionShown = !(wide && _showDetails);
    final phone = window < AppBreakpoints.mobile;
    final item = media[_currentIndex - 1];
    // The pages run with the reading direction (the PageView mirrors in a
    // right-to-left language), so Previous sits at the start and its chevron
    // points toward the start.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Light scrims so white controls read over any photo (the phone's
        // round buttons have their own grey).
        if (!phone)
          const PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            height: AppPostsLayout.photoScrimTopHeight,
            child: IgnorePointer(
              child: _Scrim(gradient: AppGradients.photoScrimTop),
            ),
          ),
        SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The phone has no arrows (X): the strip and swiping turn the
              // page.
              if (!phone && !_zoomed && _currentIndex > 1)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.smd),
                    child: _PhotoButton(
                      tooltip: 'Previous image',
                      onPressed: () => _move(-1),
                      icon: rtl ? Icons.chevron_right : Icons.chevron_left,
                    ),
                  ),
                ),
              if (!phone && !_zoomed && _currentIndex < media.length)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.smd),
                    child: _PhotoButton(
                      tooltip: 'Next image',
                      onPressed: () => _move(1),
                      icon: rtl ? Icons.chevron_left : Icons.chevron_right,
                    ),
                  ),
                ),
              if (phone)
                Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: Padding(
                    padding: kPhotoPhoneHeaderPadding,
                    child: PhotoMoreMenu(
                      onViewPost: () => context.push(
                        AppRouter.postPath(widget.view.post.postId),
                      ),
                      // A GIF is shown as a still frame: no saving one frame
                      // of an animation.
                      onSave:
                          widget.canSave && item.contentType != kGifContentType
                          ? () => unawaited(_save(item))
                          : null,
                    ),
                  ),
                ),
              if (!phone) ...[
                PositionedDirectional(
                  top: AppSpacing.sm,
                  end: AppSpacing.sm,
                  child: _PhotoButton(
                    tooltip: wide
                        ? (_showDetails ? 'Hide post' : 'Show post')
                        : sheet
                        ? 'Show post'
                        : 'View post',
                    onPressed: () => wide
                        ? setState(() => _showDetails = !_showDetails)
                        : sheet
                        ? _showPostSheet(context)
                        : context.push(
                            AppRouter.postPath(widget.view.post.postId),
                          ),
                    icon: wide && _showDetails
                        ? Icons.chevron_right
                        : Icons.open_in_new,
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: _PhotoCounter(
                      index: _currentIndex,
                      count: media.length,
                    ),
                  ),
                ),
              ],
              if (captionShown)
                Align(
                  // Keyed: the arrows before it come and go (zoom, gallery
                  // ends) and must not take over its element.
                  key: const ValueKey('photo-panel'),
                  alignment: Alignment.bottomCenter,
                  child: _SizeReporter(
                    onHeight: (height) => _panelInset.value =
                        height + MediaQuery.paddingOf(context).bottom,
                    onGone: () {
                      if (mounted) _panelInset.value = 0;
                    },
                    child: PhotoBottomPanel(
                      view: widget.view,
                      engagement: engagement,
                      phone: phone,
                      altText: item.altText,
                      strip: phone && media.length > 1 && !_zoomed
                          ? PhotoThumbStrip(
                              media: media,
                              current: _currentIndex - 1,
                              onSelect: (i) => _move(i - (_currentIndex - 1)),
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _abovePanel(Widget content) => ListenableBuilder(
    listenable: Listenable.merge([_panelInset, widget.chrome]),
    builder: (context, child) => AnimatedPadding(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.chromeFade,
      curve: Curves.easeOut,
      padding: EdgeInsets.only(
        bottom: widget.chrome.value ? _panelInset.value : 0,
      ),
      child: child,
    ),
    child: content,
  );

  Widget _page(BuildContext context, int i, List<common.MediaRef> media) {
    final item = media[i];
    if (item.contentType == kVideoContentType) {
      // The selected video has its own vertical viewer. While swiping a
      // gallery only its poster should appear on the neighbouring page.
      return item.thumbUrl.isEmpty ||
              VideoLabel.warnings(item.videoLabels).isNotEmpty
          ? const SizedBox.expand()
          : CachedNetworkImage(
              imageUrl: item.thumbUrl,
              cacheKey: stableMediaCacheKey(item.thumbUrl),
              imageRenderMethodForWeb: kMediaRenderMethodForWeb,
              fit: BoxFit.contain,
            );
    }
    // Opening a viewer must not silently start an animated GIF.
    final url = item.contentType == kGifContentType ? item.thumbUrl : item.url;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final rawPicture = url.isEmpty
        ? const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: AppColors.onPhotoBackground,
            ),
          )
        : CachedNetworkImage(
            imageUrl: url,
            cacheKey: stableMediaCacheKey(url),
            imageRenderMethodForWeb: kMediaRenderMethodForWeb,
            fit: BoxFit.contain,
            memCacheWidth: viewerDecodeWidth(
              viewport: MediaQuery.sizeOf(context),
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              width: item.width,
              height: item.height,
            ),
            placeholder: (_, _) =>
                const Center(child: CircularProgressIndicator()),
            errorWidget: (_, _, _) => const Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: AppColors.onPhotoBackground,
              ),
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
        child: picture,
      );
      return Semantics(
        image: true,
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
        // carries it. Wider, it sits in the area above the panel while the
        // controls are shown and takes the whole screen when they are
        // hidden.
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
            : _abovePanel(photo),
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
    // The tablet layout (both flags, 600-1199dp) decides on the window width:
    // the details pane from 840dp (band B), `min(380, 0.4 * W)` wide; below it
    // (band A) "Show post" opens the details in a side sheet. Elsewhere today's
    // rule: the pane from 1000dp of the viewer's width, 380 wide, and "View
    // post" pushes the post (phones, desktop: ruling R-1).
    final tablet = tabletLayoutAt(context);
    final window = MediaQuery.sizeOf(context).width;
    final engagement = isFeatureEnabled(context, kFeatureEngagement);
    // The arrow keys follow the pages, which mirror in a right-to-left
    // language: the left arrow then moves to the next image.
    final dir = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _close,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-dir),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(dir),
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = tablet
                ? window >= AppBreakpoints.expanded
                : constraints.maxWidth >= _legacyPaneFrom;
            final paneWidth = tablet
                ? math.min(_paneWidth, window * .4)
                : _paneWidth;
            final sheet = tablet && !wide;
            final chromeChild = _ChromeFade(
              chrome: widget.chrome,
              child: _chromeLayer(
                context,
                media: media,
                wide: wide,
                sheet: sheet,
                window: window,
                engagement: engagement,
              ),
            );
            return Row(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      // The picture fills the whole area, edge to edge.
                      Positioned.fill(
                        // A mouse drag is turned into a page drag here: the
                        // zoom area's gesture claims it first otherwise.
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
                            itemBuilder: (context, i) =>
                                _page(context, i, media),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: widget.dismiss == null
                            ? chromeChild
                            : _DismissFade(
                                dismiss: widget.dismiss!,
                                child: chromeChild,
                              ),
                      ),
                    ],
                  ),
                ),
                if (wide && _showDetails)
                  _SlidingPane(
                    chrome: widget.chrome,
                    width: paneWidth,
                    child: SafeArea(
                      left: false,
                      child: PostDetailScreen(postId: widget.view.post.postId),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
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

/// A dark gradient behind the top or bottom controls.
class _Scrim extends StatelessWidget {
  const _Scrim({required this.gradient});

  final Gradient gradient;

  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: BoxDecoration(gradient: gradient));
}

/// How a photo of [aspect] (width / height) sits in a [viewport]: the whole
/// photo, never cropped (contain). An unknown aspect (0) fills the viewport
/// and lets the image widget contain it.
@visibleForTesting
Size photoFit(Size viewport, double aspect) {
  if (aspect <= 0 || viewport.isEmpty) return viewport;
  final viewportAspect = viewport.width / viewport.height;
  return aspect >= viewportAspect
      ? Size(viewport.width, viewport.width / aspect)
      : Size(viewport.height * aspect, viewport.height);
}

/// [offset] (from the viewport centre) kept so the [fitted] photo at [scale]
/// never shows a gap inside the [viewport]: on an axis where it overflows it
/// may move up to the overflow, otherwise it stays centred.
@visibleForTesting
Offset clampPhotoOffset(
  Offset offset,
  Size fitted,
  double scale,
  Size viewport,
) {
  double axis(double value, double photo, double view) {
    final limit = math.max(0.0, (photo * scale - view) / 2);
    return value.clamp(-limit, limit);
  }

  return Offset(
    axis(offset.dx, fitted.width, viewport.width),
    axis(offset.dy, fitted.height, viewport.height),
  );
}

/// One photo with its own pan and zoom, as on X. It opens whole (contain,
/// scale 1); double-tap zooms to 2.5x at the tapped point and a second
/// double-tap returns to contain; a pinch zooms 1x to 4x with the pan clamped
/// to the photo, and a pinch below contain snaps back to it. A sideways drag
/// at scale 1 is the page swipe's; an upright one is reported to
/// [onDismissDrag] and [onDismissEnd] where they are set. One tap calls
/// [onTap].
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    super.key,
    required this.aspect,
    required this.child,
    required this.onTap,
    required this.onZoomed,
    this.onDismissDrag,
    this.onDismissEnd,
    this.onLongPress,
  });

  /// Width / height of the photo, 0 when unknown (the image widget contains
  /// it inside the viewport).
  final double aspect;
  final Widget child;
  final VoidCallback onTap;

  /// Whether the photo is zoomed in past contain.
  final ValueChanged<bool> onZoomed;

  /// The running vertical offset (dp, from where the finger went down) of a
  /// one-finger drag at 1x. Null: no swipe to close (tablet, desktop).
  final ValueChanged<double>? onDismissDrag;

  /// That drag let go, with its vertical velocity in dp/s.
  final ValueChanged<double>? onDismissEnd;

  /// A hold on the photo. While set, a hold never counts as a tap, and the
  /// photo's own tap and hold semantics are left to its caller's
  /// [Semantics].
  final VoidCallback? onLongPress;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  static const _maxZoom = 4.0;
  static const _doubleTapZoom = 2.5;

  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _viewport = Size.zero;
  Offset _doubleTapAt = Offset.zero;

  late final AnimationController _anim = AnimationController(vsync: this)
    ..addListener(_tick)
    ..addStatusListener(_onAnimStatus);
  double _fromScale = 1;
  double _toScale = 1;
  Offset _fromOffset = Offset.zero;
  Offset _toOffset = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;
  bool _reportedZoomed = false;

  Size get _fitted => photoFit(_viewport, widget.aspect);

  bool get _zoomedIn => _scale > 1.01;

  void _report() {
    final zoomed = _zoomedIn;
    if (zoomed != _reportedZoomed) {
      _reportedZoomed = zoomed;
      widget.onZoomed(zoomed);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  /// A live pinch may dip a little below contain (it snaps back on release).
  void _setLive(double scale, Offset offset) {
    final s = scale.clamp(0.7, _maxZoom);
    setState(() {
      _scale = s;
      _offset = clampPhotoOffset(offset, _fitted, s, _viewport);
    });
    _report();
  }

  /// Moves to [scale] and [offset], animated unless reduced motion. A new move
  /// replaces one in flight (the controller's one listener reads the target).
  void _goTo(double scale, Offset offset) {
    _anim.stop();
    _fromScale = _scale;
    _fromOffset = _offset;
    _toScale = scale;
    _toOffset = clampPhotoOffset(offset, _fitted, scale, _viewport);
    if (MediaQuery.disableAnimationsOf(context)) {
      _finishMove();
      return;
    }
    _anim
      ..duration = AppMotion.expoOutShort
      ..forward(from: 0);
  }

  void _tick() {
    final t = AppMotion.expoOut.transform(_anim.value);
    setState(() {
      _scale = _fromScale + (_toScale - _fromScale) * t;
      _offset = Offset.lerp(_fromOffset, _toOffset, t)!;
    });
    _report();
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _finishMove();
  }

  void _finishMove() {
    if (!mounted) return;
    setState(() {
      _scale = _toScale;
      _offset = _toOffset;
    });
    _report();
  }

  void _onScaleStart(ScaleStartDetails d) {
    _anim.stop();
    _startScale = _scale;
    _startOffset = _offset;
    _startFocal = d.localFocalPoint - _viewport.center(Offset.zero);
  }

  /// Fingers on the photo, and the global y where a gesture that began with
  /// one finger went down (null once a second finger joins it).
  int _pointers = 0;
  double? _dismissFrom;
  bool _dismissing = false;

  void _onPointerDown(PointerDownEvent e) {
    _pointers++;
    _dismissFrom = _pointers == 1 ? e.position.dy : null;
  }

  void _onPointerGone(PointerEvent e) {
    if (_pointers > 0) _pointers--;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    // One finger pans only a zoomed photo; at contain a sideways drag is the
    // page swipe's (it wins at touch slop) and an upright one closes.
    if (d.pointerCount < 2 && !_zoomedIn) {
      final from = _dismissFrom;
      final onDrag = widget.onDismissDrag;
      if (from != null && onDrag != null) {
        _dismissing = true;
        // In global coordinates: the photo moves with the drag.
        onDrag(d.focalPoint.dy - from);
      }
      return;
    }
    final scale = d.pointerCount < 2 ? _startScale : _startScale * d.scale;
    final focal = d.localFocalPoint - _viewport.center(Offset.zero);
    final ratio = scale.clamp(0.7, _maxZoom) / _startScale;
    _setLive(scale, focal - (_startFocal - _startOffset) * ratio);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_dismissing) {
      _dismissing = false;
      if (d.pointerCount == 0) {
        widget.onDismissEnd?.call(d.velocity.pixelsPerSecond.dy);
      } else {
        // A second finger joined: no closing, the photo goes back.
        widget.onDismissDrag?.call(0);
        widget.onDismissEnd?.call(0);
      }
    }
    if (_scale <= 1.01) _goTo(1, Offset.zero);
  }

  void _onDoubleTap() {
    if (_zoomedIn) {
      _goTo(1, Offset.zero);
      return;
    }
    final focal = _doubleTapAt - _viewport.center(Offset.zero);
    _goTo(
      _doubleTapZoom,
      focal - (focal - _offset) * (_doubleTapZoom / _scale),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = constraints.biggest;
      if (viewport != _viewport) {
        final first = _viewport == Size.zero;
        _viewport = viewport;
        // A new viewport (rotation, the panel changing size, a window
        // resize): the pan may now point past the photo's edge.
        if (!first && _scale > 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(
              () => _offset = clampPhotoOffset(
                _offset,
                _fitted,
                _scale,
                _viewport,
              ),
            );
          });
        }
      }
      final detector = GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The caller's Semantics carries the tap and the hold on a phone.
        excludeFromSemantics: widget.onLongPress != null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
        onDoubleTap: _onDoubleTap,
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onScaleEnd: _onScaleEnd,
        child: ClipRect(
          child: SizedBox.expand(
            child: Center(
              child: Transform.translate(
                offset: _offset,
                child: Transform.scale(
                  scale: _scale,
                  child: SizedBox.fromSize(size: _fitted, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      );
      if (widget.onDismissDrag == null) return detector;
      // Where the finger went down: the scale gesture only starts past its
      // slop, and the drag is measured from the touch.
      return Listener(
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerGone,
        onPointerCancel: _onPointerGone,
        child: detector,
      );
    },
  );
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
