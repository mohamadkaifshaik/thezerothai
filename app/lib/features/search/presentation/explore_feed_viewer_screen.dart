import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show listEquals, ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/share/share_links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../shared/media/media_cache_key.dart';
import '../../../shared/widgets/post/post_action_bar.dart';
import '../../../shared/widgets/post/post_share_menu.dart';
import '../../../shared/widgets/primitives/app_avatar.dart';
import '../../engagement/domain/engagement_entry.dart';
import '../../engagement/domain/engagement_feature_flag.dart';
import '../../engagement/presentation/widgets/post_engagement_bar.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;
import '../../media/domain/video_edit.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../posts/domain/reply_audience.dart';
import '../../posts/presentation/post_video_viewer.dart';
import '../../posts/presentation/widgets/photo_bottom_panel.dart'
    show PostAuthorFollowControl, kPhotoPhoneHeaderPadding;
import '../domain/explore_feed.dart';
import '../domain/explore_media.dart';
import 'bloc/explore_feed_cubit.dart';
import 'bloc/explore_feed_state.dart';
import 'widgets/explore_feed_tile.dart' show exploreEntryIsSensitive;

/// Settling on one of this many last pages asks the feed for more.
const kExploreViewerLoadMoreAhead = 3;

/// The width of the action rail down the right edge, in dp.
const double kExploreViewerRailWidth = 64;

/// The most of the screen's height the author, label and caption may take;
/// an opened caption scrolls inside it.
const double kExploreViewerInfoMaxFraction = 0.45;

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
/// viewer, near the author.
String exploreFeedSourceLabel(ExploreFeedSource source) => switch (source) {
  ExploreFeedSource.following => 'Following',
  ExploreFeedSource.viral => 'Trending',
  ExploreFeedSource.recommended => 'Suggested',
};

/// Explore's full-screen, swipe-through viewer: a vertical page per entry of
/// the grid's feed, opening at the tapped one and following the feed as it
/// changes (more pages, hidden posts), always on the same post.
///
/// A photo is drawn whole on black; several page sideways with dots. A video
/// is the app's [PostVideoViewer] (its own author panel, actions, controls and
/// mini player); a sensitive one is a placeholder, never fetched. Over a
/// photo sit the action rail (reply, repost, like, bookmark, share, by their
/// flags), the author with Follow, the caption (two lines, then "more") and
/// the feed's label. The "Explore" header with Back stays on top; a tap on
/// the picture hides and shows all of it.
///
/// On a phone the system bars are hidden while it is open. Settling within
/// [kExploreViewerLoadMoreAhead] pages of the end asks the feed for more.
class ExploreFeedViewerScreen extends StatefulWidget {
  const ExploreFeedViewerScreen({
    super.key,
    required this.args,
    this.createVideoController,
  });

  final ExploreFeedViewerArgs args;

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

  /// The header, rail and author are shown; a tap on the picture flips it.
  final _chrome = ValueNotifier<bool>(true);
  bool _changedSystemUi = false;
  bool _closing = false;
  bool _loadMoreQueued = false;

  ExploreFeedCubit get _cubit => widget.args.cubit;

  @override
  void initState() {
    super.initState();
    _entries = _cubit.state.entries;
    _current = _entries.isEmpty
        ? 0
        : widget.args.initialIndex.clamp(0, _entries.length - 1);
    _pages = PageController(initialPage: _current);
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
    _current = page;
    _maybeLoadMore();
  }

  /// The feed changed: stay on the same post (found by id), else on the
  /// page where it was; close when nothing is left.
  void _onEntries(List<ExploreFeedEntry> next) {
    if (next.isEmpty) {
      setState(() => _entries = next);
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
                    onClose: _close,
                    createVideoController: widget.createVideoController,
                  );
                },
              ),
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: _ChromeFade(
                  chrome: _chrome,
                  child: _Header(onBack: _back),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Back and "Explore" at the top, over a light scrim.
class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppGradients.photoScrimTop),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: kPhotoPhoneHeaderPadding,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: const Icon(
                  Icons.arrow_back,
                  color: AppColors.onPhotoBackground,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Explore',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.onPhotoBackground,
                      fontWeight: FontWeight.w700,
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

/// One entry: its picture or video, and (for a photo or a sensitive video)
/// the rail, author and caption over it.
class _ViewerPage extends StatefulWidget {
  const _ViewerPage({
    super.key,
    required this.entry,
    required this.chrome,
    required this.onClose,
    this.createVideoController,
  });

  final ExploreFeedEntry entry;
  final ValueNotifier<bool> chrome;
  final VoidCallback onClose;
  final VideoPlayerController Function(String url)? createVideoController;

  @override
  State<_ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<_ViewerPage> {
  /// The photo on screen of a multi-photo post.
  final _photo = ValueNotifier<int>(0);

  /// The post as the video viewer gets it: the entry's clip is its only
  /// playable one, so its own vertical pager has a single page and every
  /// vertical swipe moves between Explore entries.
  late pb.PostView _clipView = _singleClip(widget.entry);

  @override
  void didUpdateWidget(_ViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry != widget.entry) {
      _clipView = _singleClip(widget.entry);
    }
  }

  @override
  void dispose() {
    _photo.dispose();
    super.dispose();
  }

  void _toggleChrome() => widget.chrome.value = !widget.chrome.value;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final label = _SourceLabel(source: entry.source);
    final video = entry.tile.kind == ExploreMediaKind.video;
    if (video && exploreEntryIsSensitive(entry)) {
      // No picture and no player, but the post's author, caption and
      // actions, as on a photo (Reply opens the post).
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
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _ChromeFade(
              chrome: widget.chrome,
              child: _PhotoInfo(entry: entry, label: label),
            ),
          ),
        ],
      );
    }
    if (video) {
      final header =
          MediaQuery.paddingOf(context).top +
          kPhotoPhoneHeaderPadding.vertical +
          AppSpacing.minTapTarget;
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
          // The video viewer draws its own author and actions: the label
          // sits under the header, across from the AI chip.
          PositionedDirectional(
            top: header,
            end: AppPostsLayout.photoHeaderPadH,
            child: _ChromeFade(chrome: widget.chrome, child: label),
          ),
        ],
      );
    }
    final photos = [
      for (final media in entry.post.post.media)
        if (media.contentType != kVideoContentType) media,
    ];
    // The tile's photo first (not found: the first one).
    final start = photos.indexOf(entry.tile.media);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleChrome,
            child: photos.length > 1
                ? _PhotoPager(
                    photos: photos,
                    start: start < 0 ? 0 : start,
                    current: _photo,
                  )
                : _Photo(
                    media: photos.isEmpty ? entry.tile.media : photos.first,
                    label: 'Image',
                  ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _ChromeFade(
            chrome: widget.chrome,
            child: _PhotoInfo(
              entry: entry,
              label: label,
              dots: photos.length > 1
                  ? ValueListenableBuilder<int>(
                      valueListenable: _photo,
                      builder: (context, current, _) => ExploreViewerDots(
                        key: const ValueKey('explore-viewer-dots'),
                        count: photos.length,
                        current: current,
                      ),
                    )
                  : null,
            ),
          ),
        ),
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

/// The photos of one post, paged sideways; [current] follows the page.
class _PhotoPager extends StatefulWidget {
  const _PhotoPager({
    required this.photos,
    required this.start,
    required this.current,
  });

  final List<common.MediaRef> photos;
  final int start;
  final ValueNotifier<int> current;

  @override
  State<_PhotoPager> createState() => _PhotoPagerState();
}

class _PhotoPagerState extends State<_PhotoPager> {
  late final PageController _pages = PageController(initialPage: widget.start);

  @override
  void initState() {
    super.initState();
    widget.current.value = widget.start;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    return PageView.builder(
      key: const ValueKey('explore-viewer-images'),
      controller: _pages,
      itemCount: count,
      onPageChanged: (page) => widget.current.value = page,
      itemBuilder: (context, i) =>
          _Photo(media: widget.photos[i], label: 'Image ${i + 1} of $count'),
    );
  }
}

/// One photo, whole (contain) on black. A GIF shows its still frame: opening
/// a viewer never starts an animation by itself.
class _Photo extends StatelessWidget {
  const _Photo({required this.media, required this.label});

  final common.MediaRef media;
  final String label;

  @override
  Widget build(BuildContext context) {
    final url = media.contentType == kGifContentType
        ? media.thumbUrl
        : media.url;
    const broken = Center(
      child: Icon(
        Icons.broken_image_outlined,
        color: AppColors.onPhotoBackground,
      ),
    );
    return Semantics(
      image: true,
      label: media.altText.isEmpty ? label : media.altText,
      child: url.isEmpty
          ? broken
          : CachedNetworkImage(
              imageUrl: url,
              cacheKey: stableMediaCacheKey(url),
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
              placeholder: (_, _) =>
                  const ColoredBox(color: AppColors.photoBackground),
              errorWidget: (_, _, _) => broken,
            ),
    );
  }
}

/// The dots under a multi-photo post: one per photo, [current] solid.
class ExploreViewerDots extends StatelessWidget {
  const ExploreViewerDots({
    super.key,
    required this.count,
    required this.current,
  });

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Image ${current + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: SizedBox.square(
                dimension: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.onPhotoBackground.withValues(
                      alpha: i == current ? 1 : 0.4,
                    ),
                  ),
                ),
              ),
            ),
        ],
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

/// Over a photo's bottom: the dots, the label, the author with Follow and
/// the caption on the left, the action rail on the right; clear of the
/// bottom safe area.
class _PhotoInfo extends StatelessWidget {
  const _PhotoInfo({required this.entry, required this.label, this.dots});

  final ExploreFeedEntry entry;
  final Widget label;
  final Widget? dots;

  @override
  Widget build(BuildContext context) {
    final post = entry.post.post;
    final text = post.text.trim();
    final maxInfo =
        MediaQuery.sizeOf(context).height * kExploreViewerInfoMaxFraction;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppGradients.photoScrimBottom),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: AppSpacing.md,
          top: AppSpacing.xl,
          bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxInfo),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label,
                          _AuthorRow(author: post.author),
                          if (text.isNotEmpty) _Caption(text: text),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: kExploreViewerRailWidth,
                  child: _ActionRail(view: entry.post),
                ),
              ],
            ),
            if (dots != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  top: AppSpacing.sm,
                  end: AppSpacing.md,
                ),
                child: dots,
              ),
          ],
        ),
      ),
    );
  }
}

/// Avatar, name and handle (opening the profile) and Follow: Follow only with
/// `graph`, for a known author who is not the viewer.
class _AuthorRow extends StatelessWidget {
  const _AuthorRow({required this.author});

  final common.AuthorSnapshot author;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewerId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    final known =
        author.userId.isNotEmpty && !isUnavailableUserId(author.userId);
    final showFollow =
        isFeatureEnabled(context, kFeatureGraph) &&
        known &&
        author.userId != viewerId;
    final display = author.displayName.trim();
    final handle = author.handle.trim();
    final name = display.isNotEmpty ? display : '@$handle';
    final who = InkWell(
      onTap: known
          ? () => context.push(AppRouter.profileByIdPath(author.userId))
          : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Row(
          children: [
            AppAvatar(
              url: author.avatarUrl,
              name: name,
              radius: AppPhotoPanel.authorAvatar / 2,
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Semantics(
                link: known,
                label: 'Open profile of $name',
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.onPhotoBackground,
                      ),
                    ),
                    if (display.isNotEmpty && handle.isNotEmpty)
                      Text(
                        '@$handle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppPhotoPanel.muted,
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
    if (!showFollow) return who;
    return Row(
      children: [
        Flexible(child: who),
        const SizedBox(width: AppSpacing.sm),
        PostAuthorFollowControl(author: author, photoViewer: true),
      ],
    );
  }
}

/// The caption, two lines and then "more", which opens the rest in place
/// ("less" closes it).
class _Caption extends StatefulWidget {
  const _Caption({required this.text});

  final String text;

  @override
  State<_Caption> createState() => _CaptionState();
}

class _CaptionState extends State<_Caption> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: AppColors.onPhotoBackground);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 2,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              maxLines: _open ? null : 2,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: style,
            ),
            if (long)
              TextButton(
                onPressed: () => setState(() => _open = !_open),
                style: TextButton.styleFrom(
                  foregroundColor: AppPhotoPanel.muted,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(
                    AppSpacing.minTapTarget,
                    AppSpacing.minTapTarget,
                  ),
                  alignment: AlignmentDirectional.centerStart,
                ),
                child: Text(_open ? 'less' : 'more'),
              ),
          ],
        );
      },
    );
  }
}

/// The actions, one above the other down the right edge. With `engagement`
/// it is the app's [PostEngagementBar] (reply, repost, like, bookmark by its
/// flag, share), so likes and reposts are the session's, optimistic and
/// rolled back on failure, with one snackbar; without it only reply and
/// share. Reply opens the post.
class _ActionRail extends StatelessWidget {
  const _ActionRail({required this.view});

  final pb.PostView view;

  @override
  Widget build(BuildContext context) {
    final target = engagementTargetId(view.post);
    if (target.isEmpty) return const SizedBox.shrink();
    void openPost() => unawaited(context.push(AppRouter.postPath(target)));
    // The bar's spread row, in a column this narrow, puts each action on a
    // line of its own.
    if (isFeatureEnabled(context, kFeatureEngagement)) {
      return PostEngagementBar(
        view: view,
        focal: true,
        style: PostActionBarStyle.photoViewerPhone,
        layout: PostActionBarLayout.spread,
        iconSize: AppPhotoPanel.actionIcon,
        onReply: openPost,
      );
    }
    final replies =
        isFeatureEnabled(context, kPostsSubFeatureReplies) &&
        !replyKnownNotAllowed(view);
    final links = ShareLinksScope.maybeOf(context);
    return PostActionBar(
      showDisabled: false,
      style: PostActionBarStyle.photoViewerPhone,
      layout: PostActionBarLayout.spread,
      iconSize: AppPhotoPanel.actionIcon,
      showCounts: false,
      actions: PostActions(
        onReply: replies ? openPost : null,
        onShareAt: links == null
            ? null
            : (anchor) => unawaited(
                showPostShareMenu(
                  context,
                  url: links.postUrl(target),
                  nativeShare: links.nativeShare,
                  anchor: anchor,
                ),
              ),
      ),
    );
  }
}
