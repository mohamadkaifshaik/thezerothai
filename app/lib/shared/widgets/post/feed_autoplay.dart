import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../features/settings/presentation/bloc/data_usage_cubit.dart';
import 'video_dock.dart';

/// How much of a tile must be on screen for it to start by itself.
const double kAutoplayVisibleFraction = 0.5;

/// The fastest a list may move (logical pixels a second) for a new clip to
/// start on it: a slow drag or a list held under the finger starts the clip
/// most on screen, as on X; a fling or a quick swipe does not.
const double kAutoplayMaxScrollSpeed = 800;

/// How soon to look again while a list moves fast: a list that stops under
/// a still finger sends no more scroll events, and its clip should start.
const Duration _recheckWhileFast = Duration(milliseconds: 100);

/// Feed autoplay, as on X and Instagram: the video most on screen (at least
/// half of it) plays muted and looped, one at a time; GIFs at least half on
/// screen animate. Nothing new starts while a list moves fast (see
/// [kAutoplayMaxScrollSpeed]), the playing
/// video pauses once under half of it shows, and a tile fully off screen
/// drops what it loaded. Settings > Data usage > Autoplay (and Data saver)
/// decide whether anything starts; see [autoplayAllowed].
///
/// The next video loads (without playing) before it arrives: once any of it
/// shows, or, with none showing, while it is within a screen below the
/// list's visible area (feeds build that far ahead). Even while the list
/// moves fast, so a clip a swipe brings in starts as soon as the list slows
/// instead of a network round trip and a buffer later. One loads ahead at a
/// time; it is dropped once it leaves that reach, its route is covered or
/// its tab hidden.
///
/// One per app ([FeedAutoplayScope]); without a scope nothing autoplays.
class FeedAutoplay {
  FeedAutoplay({VideoPlayerController Function(Uri url)? createController})
    : _create = createController ?? _network;

  static VideoPlayerController _network(Uri url) =>
      VideoPlayerController.networkUrl(
        url,
        // A silent clip scrolling past must not stop the viewer's music.
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );

  final VideoPlayerController Function(Uri url) _create;

  /// A player for an autoplaying clip.
  VideoPlayerController controllerFor(String url) => _create(Uri.parse(url));

  /// Sound for autoplayed videos this session: muted until the viewer
  /// unmutes one, then on for the next ones too (as on X).
  final ValueNotifier<bool> muted = ValueNotifier(true);

  final _tiles = <AutoplayTile, List<ScrollableState>>{};
  final _gifs = <AutoplayTile>{};
  AutoplayTile? _video;

  /// The video loading ahead of playing.
  AutoplayTile? _ahead;

  /// Where each followed list was at the last look, and how fast it moved.
  final _motion = <ScrollPosition, ({double pixels, Duration at, bool fast})>{};
  Timer? _recheck;
  bool _queued = false;
  bool _disposed = false;

  /// The mini-player is playing ([VideoDock]): no feed clip plays (the one
  /// that was is stopped); GIFs and loading ahead carry on.
  bool get suspended => _suspended;
  bool _suspended = false;
  set suspended(bool value) {
    if (value == _suspended) return;
    _suspended = value;
    schedule();
  }

  void register(AutoplayTile tile) {
    _tiles[tile] = const [];
    refresh(tile);
  }

  /// Follows the tile's scroll views again (one may have been replaced).
  void refresh(AutoplayTile tile) {
    if (!_tiles.containsKey(tile)) return;
    _detach(tile);
    final scrollables = <ScrollableState>[];
    var scrollable = Scrollable.maybeOf(tile.context);
    while (scrollable != null) {
      scrollables.add(scrollable);
      scrollable.position.addListener(schedule);
      scrollable.position.isScrollingNotifier.addListener(schedule);
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    _tiles[tile] = scrollables;
    schedule();
  }

  void unregister(AutoplayTile tile) {
    _detach(tile);
    _tiles.remove(tile);
    _gifs.remove(tile);
    if (_video == tile) _video = null;
    if (_ahead == tile) _ahead = null;
    schedule();
  }

  void _detach(AutoplayTile tile) {
    for (final scrollable in _tiles[tile] ?? const <ScrollableState>[]) {
      scrollable.position.removeListener(schedule);
      scrollable.position.isScrollingNotifier.removeListener(schedule);
    }
  }

  /// Looks again after this frame (cheap to call often).
  void schedule() {
    if (_queued || _disposed) return;
    _queued = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => _evaluate())
      ..ensureVisualUpdate();
  }

  void _evaluate() {
    _queued = false;
    if (_disposed) return;
    final shown = <AutoplayTile, double>{};
    for (final MapEntry(key: tile, value: scrollables) in _tiles.entries) {
      shown[tile] = tile.mounted && tile.onStage
          ? _visibleFraction(tile.context, scrollables)
          : 0;
    }
    final fast = _movingFast();
    double eligible(AutoplayTile tile) =>
        tile.canAutoplay ? shown[tile] ?? 0 : 0;
    // How far below the visible area each tile off screen sits, for those
    // within a screen of it.
    final below = <AutoplayTile, double>{};
    for (final MapEntry(key: tile, value: scrollables) in _tiles.entries) {
      if ((shown[tile] ?? 0) > 0 || !tile.mounted || !tile.onStage) continue;
      final distance = _distanceBelow(tile.context, scrollables);
      if (distance != null) below[tile] = distance;
    }
    bool withinReach(AutoplayTile tile) =>
        tile.canAutoplay && (eligible(tile) > 0 || below.containsKey(tile));
    double playable(AutoplayTile tile) => _suspended ? 0 : eligible(tile);

    final current = _video;
    if (current != null && playable(current) < kAutoplayVisibleFraction) {
      _video = null;
      current.setAutoplay(false);
    }
    if (_video == null && !fast) {
      AutoplayTile? best;
      for (final tile in _tiles.keys) {
        if (tile.autoplayKind != AutoplayKind.video) continue;
        final fraction = playable(tile);
        // The first one wins a tie: the one higher up the list.
        if (fraction >= kAutoplayVisibleFraction &&
            (best == null || fraction > playable(best))) {
          best = tile;
        }
      }
      if (best != null) {
        _video = best;
        if (_ahead == best) _ahead = null;
        best.setAutoplay(true);
      }
    }

    // Load the next video before it arrives, moving or not.
    final ahead = _ahead;
    if (ahead != null && (ahead == _video || !withinReach(ahead))) {
      _ahead = null;
      // Settings that now forbid it, or a load that failed: drop it even if
      // it is still on screen.
      if (ahead != _video) ahead.release();
    }
    if (_ahead == null) {
      AutoplayTile? next;
      for (final tile in _tiles.keys) {
        if (tile.autoplayKind != AutoplayKind.video ||
            tile == _video ||
            !tile.canPreload) {
          continue;
        }
        final fraction = eligible(tile);
        if (fraction > 0 && (next == null || fraction > eligible(next))) {
          next = tile;
        }
      }
      // None showing: the nearest one below the visible area.
      if (next == null) {
        for (final MapEntry(key: tile, value: distance) in below.entries) {
          if (tile.autoplayKind != AutoplayKind.video ||
              tile == _video ||
              !tile.canAutoplay ||
              !tile.canPreload) {
            continue;
          }
          if (next == null || distance < below[next]!) next = tile;
        }
      }
      if (next != null) {
        _ahead = next;
        next.preload();
      }
    }

    for (final tile in _tiles.keys) {
      if (tile.autoplayKind != AutoplayKind.gif) continue;
      final fraction = eligible(tile);
      final on =
          fraction > 0 &&
          (_gifs.contains(tile) ||
              (fraction >= kAutoplayVisibleFraction && !fast));
      if (on == _gifs.contains(tile)) continue;
      on ? _gifs.add(tile) : _gifs.remove(tile);
      tile.setAutoplay(on);
    }

    for (final tile in _tiles.keys.toList()) {
      if ((shown[tile] ?? 0) == 0 && tile != _video && tile != _ahead) {
        tile.release();
      }
    }
  }

  /// Whether any followed list is moving faster than
  /// [kAutoplayMaxScrollSpeed] since the last look. While one is, looks again
  /// shortly, so a list that stops under a still finger starts its clip.
  bool _movingFast() {
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final positions = {
      for (final scrollables in _tiles.values)
        for (final scrollable in scrollables) scrollable.position,
    };
    _motion.removeWhere((position, _) => !positions.contains(position));
    var any = false;
    for (final position in positions) {
      final pixels = position.hasPixels ? position.pixels : 0.0;
      final last = _motion[position];
      var fast = false;
      if (position.isScrollingNotifier.value && last != null) {
        final moved = (pixels - last.pixels).abs();
        final elapsed = now - last.at;
        fast = elapsed > Duration.zero
            ? moved * Duration.microsecondsPerSecond / elapsed.inMicroseconds >
                  kAutoplayMaxScrollSpeed
            // Within one frame: any movement is too fast to judge.
            : moved > 0 || last.fast;
      }
      _motion[position] = (pixels: pixels, at: now, fast: fast);
      any |= fast;
    }
    _recheck?.cancel();
    _recheck = any ? Timer(_recheckWhileFast, schedule) : null;
    return any;
  }

  /// The share of [context]'s box inside every enclosing scroll view and the
  /// window (0 when not laid out).
  static double _visibleFraction(
    BuildContext context,
    List<ScrollableState> scrollables,
  ) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return 0;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final area = rect.width * rect.height;
    if (area <= 0) return 0;
    final view = View.of(context);
    var visible = rect.intersect(
      Offset.zero & (view.physicalSize / view.devicePixelRatio),
    );
    for (final scrollable in scrollables) {
      final viewport = scrollable.context.findRenderObject();
      if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
        continue;
      }
      visible = visible.intersect(
        MatrixUtils.transformRect(
          viewport.getTransformTo(null),
          Offset.zero & viewport.size,
        ),
      );
    }
    if (visible.width <= 0 || visible.height <= 0) return 0;
    return visible.width * visible.height / area;
  }

  /// How far (logical pixels) [context]'s box starts below the visible area
  /// of every enclosing scroll view and the window, when that is at most the
  /// area's height (one screen) and the box is across from it, not off to a
  /// side in a sideways row; else null.
  static double? _distanceBelow(
    BuildContext context,
    List<ScrollableState> scrollables,
  ) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final view = View.of(context);
    var visible = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    for (final scrollable in scrollables) {
      final viewport = scrollable.context.findRenderObject();
      if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
        continue;
      }
      visible = visible.intersect(
        MatrixUtils.transformRect(
          viewport.getTransformTo(null),
          Offset.zero & viewport.size,
        ),
      );
    }
    if (visible.width <= 0 || visible.height <= 0) return null;
    if (rect.right <= visible.left || rect.left >= visible.right) return null;
    final distance = rect.top - visible.bottom;
    return distance >= 0 && distance <= visible.height ? distance : null;
  }

  void dispose() {
    _disposed = true;
    _recheck?.cancel();
    for (final tile in _tiles.keys.toList()) {
      _detach(tile);
    }
    _tiles.clear();
    muted.dispose();
  }
}

enum AutoplayKind { video, gif }

/// A media tile that [FeedAutoplay] may start and stop.
abstract interface class AutoplayTile {
  BuildContext get context;
  bool get mounted;
  AutoplayKind get autoplayKind;

  /// Its route is showing and its tab is not hidden.
  bool get onStage;

  /// The settings allow it and nothing about the tile forbids it (a hidden
  /// sensitive video, a GIF the viewer stopped).
  bool get canAutoplay;

  void setAutoplay(bool on);

  /// It can load its clip ahead of playing and has not loaded it yet.
  bool get canPreload;

  /// Load the clip without playing it, so [setAutoplay] can start it at once.
  void preload();

  /// It is fully off screen (or may no longer autoplay): drop what autoplay
  /// loaded.
  void release();
}

/// Whether Settings > Data usage lets feeds start videos and GIFs: only once
/// the saved choice is read (a saved "Never" must win at launch), never
/// without the settings, and never with reduced motion.
bool autoplayAllowed(BuildContext context) =>
    context.select<DataUsageCubit?, bool>(
      (cubit) => cubit != null && cubit.state.loaded && cubit.state.mayAutoplay,
    ) &&
    !MediaQuery.disableAnimationsOf(context);

/// Joins a tile to the app's [FeedAutoplay]. Tiles call [watchAutoplay] in
/// `build` and [autoplayChanged] when [canAutoplay] changes otherwise.
mixin AutoplayTileState<T extends StatefulWidget> on State<T>
    implements AutoplayTile {
  FeedAutoplay? _autoplay;
  bool _onStage = true;
  bool _allowed = false;

  /// The app's coordinator, when this tile has joined it.
  FeedAutoplay? get autoplay => _autoplay;

  /// False for players that are not feed tiles (the full-screen viewer).
  bool get joinsAutoplay => true;

  /// The settings allow autoplay (as of the last build).
  bool get autoplaySettingAllows => _allowed;

  @override
  bool get onStage => _onStage;

  @override
  bool get canPreload => false;

  @override
  void preload() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onStage =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final scope = joinsAutoplay ? FeedAutoplayScope.maybeOf(context) : null;
    if (scope != _autoplay) {
      _autoplay?.unregister(this);
      _autoplay = scope;
      scope?.register(this);
    } else {
      scope?.refresh(this);
    }
  }

  /// Reads the settings; call from `build`.
  void watchAutoplay(BuildContext context) {
    final allowed = autoplayAllowed(context);
    if (allowed == _allowed) return;
    _allowed = allowed;
    _autoplay?.schedule();
  }

  void autoplayChanged() => _autoplay?.schedule();

  @override
  void dispose() {
    _autoplay?.unregister(this);
    _autoplay = null;
    super.dispose();
  }
}

/// Provides the app's [FeedAutoplay]. [createController] replaces the
/// network player (tests).
class FeedAutoplayScope extends StatefulWidget {
  const FeedAutoplayScope({
    super.key,
    required this.child,
    this.createController,
  });

  final Widget child;
  final VideoPlayerController Function(Uri url)? createController;

  static FeedAutoplay? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_FeedAutoplayInherited>()?.autoplay;

  @override
  State<FeedAutoplayScope> createState() => _FeedAutoplayScopeState();
}

class _FeedAutoplayScopeState extends State<FeedAutoplayScope> {
  late final _autoplay = FeedAutoplay(
    createController: widget.createController,
  );

  VideoDock? _dock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dock = VideoDockScope.maybeOf(context);
    if (dock == _dock) return;
    _dock?.removeListener(_syncDock);
    _dock = dock?..addListener(_syncDock);
    _syncDock();
  }

  void _syncDock() => _autoplay.suspended = _dock?.shown ?? false;

  @override
  void dispose() {
    _dock?.removeListener(_syncDock);
    _autoplay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _FeedAutoplayInherited(autoplay: _autoplay, child: widget.child);
}

class _FeedAutoplayInherited extends InheritedWidget {
  const _FeedAutoplayInherited({required this.autoplay, required super.child});

  final FeedAutoplay autoplay;

  @override
  bool updateShouldNotify(_FeedAutoplayInherited old) =>
      autoplay != old.autoplay;
}
