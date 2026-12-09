import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../features/settings/presentation/bloc/data_usage_cubit.dart';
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

/// Feed clips (Home and its tabs): one plays at a time.
const kFeedAutoplayGroup = 0;

/// The Explore grid's clips: up to [kGridAutoplayMaxPlaying] play at once,
/// never two that touch.
const kGridAutoplayGroup = 1;

/// How many grid clips play at once.
const kGridAutoplayMaxPlaying = 2;

/// Maximum active autoplay controllers kept in a single feed group (1 playing
/// + at most 1 preloaded/paused) so off-screen or partially visible clips
/// cannot exhaust Android hardware MediaCodec decoders.
const kFeedAutoplayMaxControllers = 2;

/// How far (dp) around a grid tile another tile counts as its neighbour:
/// tiles side by side, one above the other or touching at a corner.
const double kGridAutoplayNeighbourReach = 8;

/// Where a grid tile named [key] falls in the grid's draw (lowest first): a
/// fixed scramble (32-bit FNV-1a) of [seed]'s four low bytes, when it is not
/// 0, then of `key.toString()`. The same key and seed give the same rank on
/// every run; another seed reorders the draw (the Explore grid draws one per
/// visit).
@visibleForTesting
int autoplayDrawRank(Object key, {int seed = 0}) {
  var hash = 0x811c9dc5;
  void mix(int unit) {
    hash ^= unit;
    // Times the FNV prime, 2^24 + 0x193, kept within 32 bits (and exact on
    // the web, where numbers are doubles).
    hash = (hash * 0x193 + ((hash << 24) & 0xffffffff)) & 0xffffffff;
  }

  if (seed != 0) {
    for (var shift = 0; shift < 32; shift += 8) {
      mix((seed >> shift) & 0xff);
    }
  }
  key.toString().codeUnits.forEach(mix);
  return hash;
}

/// Feed autoplay, as on X and Instagram: videos play muted and looped, per
/// group ([AutoplayTile.autoplayGroup]). In a feed ([kFeedAutoplayGroup])
/// the video most on screen (at least half of it) plays, one at a time; in
/// the Explore grid ([kGridAutoplayGroup]) up to [kGridAutoplayMaxPlaying]
/// play, never two that touch (the first is picked so that a second can
/// play beside it when the screen allows). GIFs at least half on screen animate. Nothing
/// new starts while a list moves fast (see [kAutoplayMaxScrollSpeed]), a
/// playing video pauses once under half of it shows, and a tile fully off
/// screen drops what it loaded (a grid tile that neither plays nor loads
/// ahead drops it even while it shows). Settings > Data usage > Autoplay
/// (and Data saver) decide whether anything starts; see [autoplayAllowed].
///
/// The next video of each group loads (without playing) before it arrives:
/// once any of it shows, or, with none showing, while it is within a screen
/// below the list's visible area (feeds build that far ahead). Even while
/// the list moves fast, so a clip a swipe brings in starts as soon as the
/// list slows instead of a network round trip and a buffer later. One loads
/// ahead at a time per group (a feed: 1 playing + 1 ahead; the grid: up to
/// [kGridAutoplayMaxPlaying] playing + 1 ahead); it is dropped once it
/// leaves that reach, its route is covered or its tab hidden.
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
  final _attachedPositions = <AutoplayTile, List<ScrollPosition>>{};
  final _gifs = <AutoplayTile>{};

  /// The videos playing, per group, in the order they started.
  final _playing = <int, List<AutoplayTile>>{};

  /// The video loading ahead of playing, per group.
  final _ahead = <int, AutoplayTile>{};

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

  /// The app is backgrounded: pause and release all feed players so hardware
  /// decoders are freed and resume cleanly when foregrounded.
  bool get backgrounded => _backgrounded;
  bool _backgrounded = false;
  set backgrounded(bool value) {
    if (value == _backgrounded) return;
    _backgrounded = value;
    if (value) {
      // No frames are scheduled once the app is paused, so stop and release
      // decoders immediately instead of waiting for a post-frame callback.
      _releaseAllForBackground();
    } else {
      schedule();
    }
  }

  void _releaseAllForBackground() {
    _recheck?.cancel();
    _recheck = null;
    for (final playing in _playing.values) {
      for (final tile in playing.toList()) {
        tile.setAutoplay(false);
      }
      playing.clear();
    }
    _ahead.clear();
    for (final tile in _gifs.toList()) {
      tile.setAutoplay(false);
    }
    _gifs.clear();
    for (final tile in _tiles.keys.toList()) {
      tile.release();
    }
  }

  void register(AutoplayTile tile) {
    _tiles[tile] = const [];
    _attachedPositions[tile] = const [];
    refresh(tile);
  }

  /// Follows the tile's scroll views again (one may have been replaced).
  void refresh(AutoplayTile tile) {
    if (!_tiles.containsKey(tile)) return;
    _detach(tile);
    final scrollables = <ScrollableState>[];
    final positions = <ScrollPosition>[];
    if (tile.mounted) {
      var scrollable = Scrollable.maybeOf(tile.context);
      while (scrollable != null) {
        scrollables.add(scrollable);
        final position = scrollable.position;
        positions.add(position);
        position.addListener(schedule);
        position.isScrollingNotifier.addListener(schedule);
        scrollable = Scrollable.maybeOf(scrollable.context);
      }
    }
    _tiles[tile] = scrollables;
    _attachedPositions[tile] = positions;
    schedule();
  }

  void unregister(AutoplayTile tile) {
    _detach(tile);
    _tiles.remove(tile);
    _gifs.remove(tile);
    for (final playing in _playing.values) {
      playing.remove(tile);
    }
    _ahead.removeWhere((_, ahead) => ahead == tile);
    schedule();
  }

  void _detach(AutoplayTile tile) {
    for (final position
        in _attachedPositions.remove(tile) ?? const <ScrollPosition>[]) {
      position.removeListener(schedule);
      position.isScrollingNotifier.removeListener(schedule);
    }
  }

  /// Re-attaches scroll listeners if any ancestor [ScrollableState] replaced
  /// its [ScrollPosition] (e.g. `HomeTabsView` swapping
  /// `PrimaryScrollController` across `NestedScrollView` tabs).
  void _syncPositions() {
    for (final tile in _tiles.keys.toList()) {
      if (!tile.mounted) continue;
      final scrollables = _tiles[tile] ?? const <ScrollableState>[];
      final attached = _attachedPositions[tile];
      var changed = attached == null || attached.length != scrollables.length;
      if (!changed) {
        for (var i = 0; i < scrollables.length; i++) {
          if (!scrollables[i].mounted ||
              !identical(scrollables[i].position, attached[i])) {
            changed = true;
            break;
          }
        }
      }
      if (!changed) continue;
      _detach(tile);
      final nextScrollables = <ScrollableState>[];
      final nextPositions = <ScrollPosition>[];
      var scrollable = Scrollable.maybeOf(tile.context);
      while (scrollable != null) {
        nextScrollables.add(scrollable);
        final position = scrollable.position;
        nextPositions.add(position);
        position.addListener(schedule);
        position.isScrollingNotifier.addListener(schedule);
        scrollable = Scrollable.maybeOf(scrollable.context);
      }
      _tiles[tile] = nextScrollables;
      _attachedPositions[tile] = nextPositions;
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
    _syncPositions();
    final shown = <AutoplayTile, double>{};
    for (final MapEntry(key: tile, value: scrollables) in _tiles.entries) {
      shown[tile] = !_backgrounded && tile.mounted && tile.onStage
          ? _visibleFraction(tile.context, scrollables)
          : 0;
    }
    final fast = _movingFast();
    // How far below the visible area each tile off screen sits, for those
    // within a screen of it.
    final below = <AutoplayTile, double>{};
    if (!_backgrounded) {
      for (final MapEntry(key: tile, value: scrollables) in _tiles.entries) {
        if ((shown[tile] ?? 0) > 0 || !tile.mounted || !tile.onStage) continue;
        final distance = _distanceBelow(tile.context, scrollables);
        if (distance != null) below[tile] = distance;
      }
    }
    final look = _Look(
      shown: shown,
      below: below,
      fast: fast,
      suspended: _suspended || _backgrounded,
    );

    final groups = {
      for (final tile in _tiles.keys)
        if (tile.autoplayKind == AutoplayKind.video) tile.autoplayGroup,
    };
    // Phase 1: Stop clips that left the play threshold and drop out-of-reach
    // preloads before releasing their decoders.
    for (final group in groups) {
      if (group == kGridAutoplayGroup) {
        _stopGrid(look);
      } else {
        _stopFeed(group, look);
      }
      _dropAhead(group, look);
    }

    // Phase 2: Release off-screen / non-kept controllers BEFORE starting or
    // preloading new clips, so peak hardware decoder usage stays bounded.
    _releaseUnused(look);

    // Phase 3: Start eligible clips and preload the next one.
    for (final group in groups) {
      if (group == kGridAutoplayGroup) {
        _startGrid(look);
      } else {
        _startFeed(group, look);
      }
    }

    for (final tile in _tiles.keys) {
      if (tile.autoplayKind != AutoplayKind.gif) continue;
      final fraction = look.eligible(tile);
      final on =
          fraction > 0 &&
          (_gifs.contains(tile) ||
              (fraction >= kAutoplayVisibleFraction && !fast));
      if (on == _gifs.contains(tile)) continue;
      on ? _gifs.add(tile) : _gifs.remove(tile);
      tile.setAutoplay(on);
    }

    // Final sweep: enforce the strict per-group controller cap after new
    // playing/ahead assignments are finalized.
    _releaseUnused(look);
  }

  /// Releases tiles that are off-screen or exceed the group's controller cap.
  void _releaseUnused(_Look look) {
    final kept = {
      for (final playing in _playing.values) ...playing,
      ..._ahead.values,
    };
    // Off-screen tiles always release (also clearing any transient failure
    // state). Grid tiles that neither play nor preload release if they hold a
    // controller.
    for (final tile in _tiles.keys.toList()) {
      if (kept.contains(tile)) continue;
      final offScreen = (look.shown[tile] ?? 0) == 0;
      if (offScreen ||
          (_inGroup(tile, kGridAutoplayGroup) && tile.hasAutoplayController)) {
        tile.release();
      }
    }
    // Feed groups: cap total active controllers to kFeedAutoplayMaxControllers
    // (e.g. 1 playing + 1 ahead/paused). Evict excess paused partially-visible
    // tiles (least visible first) so hardware decoders never accumulate.
    final feedGroups = {
      for (final tile in _tiles.keys)
        if (tile.autoplayKind == AutoplayKind.video &&
            tile.autoplayGroup != kGridAutoplayGroup)
          tile.autoplayGroup,
    };
    for (final group in feedGroups) {
      final keptCount =
          (_playing[group]?.length ?? 0) + (_ahead[group] != null ? 1 : 0);
      final spareSlots = (kFeedAutoplayMaxControllers - keptCount).clamp(
        0,
        kFeedAutoplayMaxControllers,
      );
      final extras = [
        for (final tile in _tiles.keys)
          if (_inGroup(tile, group) &&
              !kept.contains(tile) &&
              tile.hasAutoplayController)
            tile,
      ];
      if (extras.length <= spareSlots) continue;
      extras.sort(
        (a, b) => (look.shown[b] ?? 0).compareTo(look.shown[a] ?? 0),
      );
      for (var i = spareSlots; i < extras.length; i++) {
        extras[i].release();
      }
    }
  }

  static int? _drawOf(AutoplayTile tile) {
    final key = tile.autoplayKey;
    return key == null ? null : autoplayDrawRank(key, seed: tile.autoplaySeed);
  }

  static bool _inGroup(AutoplayTile tile, int group) =>
      tile.autoplayKind == AutoplayKind.video && tile.autoplayGroup == group;

  /// Stops the feed group's current clip if under half of it shows.
  void _stopFeed(int group, _Look look) {
    final playing = _playing.putIfAbsent(group, () => []);
    final current = playing.firstOrNull;
    if (current != null && look.playable(current) < kAutoplayVisibleFraction) {
      playing.remove(current);
      current.setAutoplay(false);
    }
  }

  /// A feed group: the clip most on screen plays, one at a time, until under
  /// half of it shows; the next loads ahead.
  void _startFeed(int group, _Look look) {
    final playing = _playing.putIfAbsent(group, () => []);
    final current = playing.firstOrNull;
    if (current != null) {
      // Idempotent if already playing; recovers if playback was unexpectedly
      // paused or its player was lost while still on screen.
      current.setAutoplay(true);
    } else if (!look.fast) {
      AutoplayTile? best;
      for (final tile in _tiles.keys) {
        if (!_inGroup(tile, group)) continue;
        final fraction = look.playable(tile);
        // The first one wins a tie: the one higher up the list.
        if (fraction >= kAutoplayVisibleFraction &&
            (best == null || fraction > look.playable(best))) {
          best = tile;
        }
      }
      if (best != null) _start(group, best);
    }

    // Load the next video before it arrives, moving or not.
    if (_ahead[group] != null) return;
    AutoplayTile? next;
    for (final tile in _tiles.keys) {
      if (!_inGroup(tile, group) ||
          playing.contains(tile) ||
          !tile.canPreload) {
        continue;
      }
      final fraction = look.eligible(tile);
      if (fraction > 0 && (next == null || fraction > look.eligible(next))) {
        next = tile;
      }
    }
    // None showing: the nearest one below the visible area.
    if (next == null) {
      for (final MapEntry(key: tile, value: distance) in look.below.entries) {
        if (!_inGroup(tile, group) ||
            playing.contains(tile) ||
            !tile.canAutoplay ||
            !tile.canPreload) {
          continue;
        }
        if (next == null || distance < look.below[next]!) next = tile;
      }
    }
    if (next != null) {
      _ahead[group] = next;
      next.preload();
    }
  }

  void _start(int group, AutoplayTile tile) {
    _playing[group]!.add(tile);
    if (_ahead[group] == tile) _ahead.remove(group);
    tile.setAutoplay(true);
  }

  /// Drops the clip loading ahead once it plays or is out of reach.
  void _dropAhead(int group, _Look look) {
    final ahead = _ahead[group];
    final playing = _playing[group] ?? const [];
    if (ahead == null ||
        (!playing.contains(ahead) && look.withinReach(ahead))) {
      return;
    }
    _ahead.remove(group);
    // Settings that now forbid it, or a load that failed: drop it even if
    // it is still on screen.
    if (!playing.contains(ahead)) ahead.release();
  }

  /// Stops grid clips that fell under half on screen or now touch an earlier
  /// playing clip.
  void _stopGrid(_Look look) {
    const group = kGridAutoplayGroup;
    final rects = <AutoplayTile, Rect?>{};
    Rect? rectOf(AutoplayTile tile) => rects.containsKey(tile)
        ? rects[tile]
        : rects[tile] = tile.mounted ? _globalRect(tile.context) : null;
    bool touch(AutoplayTile a, AutoplayTile b) {
      final ra = rectOf(a);
      final rb = rectOf(b);
      if (ra == null || rb == null) return false;
      return ra
          .inflate(kGridAutoplayNeighbourReach)
          .overlaps(rb.inflate(kGridAutoplayNeighbourReach));
    }

    final playing = _playing.putIfAbsent(group, () => []);
    for (final tile in playing.toList()) {
      final earlier = playing.sublist(0, playing.indexOf(tile));
      if (look.playable(tile) < kAutoplayVisibleFraction ||
          earlier.any((other) => touch(other, tile))) {
        playing.remove(tile);
        tile.setAutoplay(false);
      }
    }
  }

  /// The Explore grid: up to [kGridAutoplayMaxPlaying] clips at least half
  /// on screen play at once, never two neighbours (side by side, one above
  /// the other or corner to corner). The first is the clip most on screen
  /// that leaves a clip apart from it to play too (else the one most on
  /// screen);
  /// the others are drawn in an order fixed by each tile's [AutoplayTile.
  /// autoplayKey], so the pick looks random but holds still. A clip keeps
  /// playing until under half of it shows; only then does its slot go to
  /// another. One more loads ahead, one not beside a playing clip if it can.
  void _startGrid(_Look look) {
    const group = kGridAutoplayGroup;
    final tiles = [
      for (final tile in _tiles.keys)
        if (_inGroup(tile, group)) tile,
    ];
    final rects = <AutoplayTile, Rect?>{};
    Rect? rectOf(AutoplayTile tile) => rects.containsKey(tile)
        ? rects[tile]
        : rects[tile] = tile.mounted ? _globalRect(tile.context) : null;
    bool touch(AutoplayTile a, AutoplayTile b) {
      final ra = rectOf(a);
      final rb = rectOf(b);
      if (ra == null || rb == null) return false;
      return ra
          .inflate(kGridAutoplayNeighbourReach)
          .overlaps(rb.inflate(kGridAutoplayNeighbourReach));
    }

    int byDraw(AutoplayTile a, AutoplayTile b) {
      final ka = _drawOf(a);
      final kb = _drawOf(b);
      if (ka != null && kb != null && ka != kb) return ka.compareTo(kb);
      // Without a key: higher up, then further left.
      final ra = rectOf(a);
      final rb = rectOf(b);
      if (ra == null || rb == null) return 0;
      final top = ra.top.compareTo(rb.top);
      return top != 0 ? top : ra.left.compareTo(rb.left);
    }

    final playing = _playing.putIfAbsent(group, () => []);
    for (final tile in playing) {
      tile.setAutoplay(true);
    }
    if (!look.fast && playing.length < kGridAutoplayMaxPlaying) {
      final waiting = [
        for (final tile in tiles)
          if (!playing.contains(tile) &&
              look.playable(tile) >= kAutoplayVisibleFraction)
            tile,
      ];
      if (playing.isEmpty && waiting.isNotEmpty) {
        // The first: the clip most on screen (then the draw) of those that
        // leave a waiting clip apart from them, so two can play; a clip in
        // the middle touches all eight around it. With no such pair, the
        // clip most on screen alone.
        waiting.sort((a, b) {
          final shown = look.playable(b).compareTo(look.playable(a));
          return shown != 0 ? shown : byDraw(a, b);
        });
        final first = waiting.firstWhere(
          (tile) => waiting.any(
            (other) => !identical(other, tile) && !touch(other, tile),
          ),
          orElse: () => waiting.first,
        );
        waiting.remove(first);
        _start(group, first);
      }
      // The clip loaded ahead goes first: it starts at once.
      final ahead = _ahead[group];
      waiting.sort((a, b) {
        if (identical(a, b)) return 0;
        if (a == ahead) return -1;
        if (b == ahead) return 1;
        return byDraw(a, b);
      });
      for (final tile in waiting) {
        if (playing.length >= kGridAutoplayMaxPlaying) break;
        if (playing.any((other) => touch(other, tile))) continue;
        _start(group, tile);
      }
    }

    if (_ahead[group] != null) return;
    bool free(AutoplayTile tile) =>
        !playing.contains(tile) && tile.canAutoplay && tile.canPreload;
    bool apart(AutoplayTile tile) =>
        playing.every((other) => !touch(other, tile));
    AutoplayTile? pick(bool Function(AutoplayTile) ok) {
      // One showing (the most of it), else the nearest below.
      final showing = [
        for (final tile in tiles)
          if (free(tile) && ok(tile) && look.eligible(tile) > 0) tile,
      ];
      if (showing.isNotEmpty) {
        showing.sort((a, b) {
          final shown = look.eligible(b).compareTo(look.eligible(a));
          return shown != 0 ? shown : byDraw(a, b);
        });
        return showing.first;
      }
      AutoplayTile? next;
      for (final tile in tiles) {
        final distance = look.below[tile];
        if (distance == null || !free(tile) || !ok(tile)) continue;
        if (next == null || distance < look.below[next]!) next = tile;
      }
      return next;
    }

    final next = pick(apart) ?? pick((_) => true);
    if (next != null) {
      _ahead[group] = next;
      next.preload();
    }
  }

  /// [context]'s box in window coordinates (null when not laid out).
  static Rect? _globalRect(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  /// Whether any followed list is moving faster than
  /// [kAutoplayMaxScrollSpeed] since the last look. While one is, looks again
  /// shortly, so a list that stops under a still finger starts its clip.
  bool _movingFast() {
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final positions = {
      for (final attached in _attachedPositions.values) ...attached,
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

/// One look at the tiles: how much of each shows, how far below the screen
/// the near ones sit, and whether a list moves fast.
class _Look {
  const _Look({
    required this.shown,
    required this.below,
    required this.fast,
    required this.suspended,
  });

  final Map<AutoplayTile, double> shown;
  final Map<AutoplayTile, double> below;
  final bool fast;
  final bool suspended;

  double eligible(AutoplayTile tile) => tile.canAutoplay ? shown[tile] ?? 0 : 0;

  bool withinReach(AutoplayTile tile) =>
      tile.canAutoplay && (eligible(tile) > 0 || below.containsKey(tile));

  double playable(AutoplayTile tile) => suspended ? 0 : eligible(tile);
}

enum AutoplayKind { video, gif }

/// A media tile that [FeedAutoplay] may start and stop.
abstract interface class AutoplayTile {
  BuildContext get context;
  bool get mounted;
  AutoplayKind get autoplayKind;

  /// The clips it shares play slots with: [kFeedAutoplayGroup] (one at a
  /// time) or [kGridAutoplayGroup].
  int get autoplayGroup;

  /// A stable name for the tile (its post), from which the grid's choice of
  /// clips is drawn; null where no choice is drawn.
  Object? get autoplayKey;

  /// Mixed into the draw of [autoplayKey]: the Explore grid draws a new one
  /// per visit, so other clips play each time; 0 elsewhere.
  int get autoplaySeed;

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

  /// Whether this tile currently holds an active autoplay video controller.
  bool get hasAutoplayController;

  /// It is fully off screen, may no longer autoplay, or (a grid tile) neither
  /// plays nor loads ahead: drop what autoplay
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
  int get autoplayGroup => kFeedAutoplayGroup;

  @override
  Object? get autoplayKey => null;

  @override
  int get autoplaySeed => 0;

  @override
  bool get canPreload => false;

  @override
  bool get hasAutoplayController => false;

  @override
  void preload() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onStage =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _syncAutoplayRegistration(refreshExisting: true);
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAutoplayRegistration(refreshExisting: false);
  }

  void _syncAutoplayRegistration({required bool refreshExisting}) {
    final scope = joinsAutoplay ? FeedAutoplayScope.maybeOf(context) : null;
    if (scope != _autoplay) {
      _autoplay?.unregister(this);
      _autoplay = scope;
      scope?.register(this);
    } else if (refreshExisting) {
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

class _FeedAutoplayScopeState extends State<FeedAutoplayScope>
    with WidgetsBindingObserver {
  late final _autoplay = FeedAutoplay(
    createController: widget.createController,
  );

  VideoDock? _dock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _autoplay.backgrounded = false;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _autoplay.backgrounded = true;
      case AppLifecycleState.inactive:
        break;
    }
  }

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
    WidgetsBinding.instance.removeObserver(this);
    _dock?.removeListener(_syncDock);
    _autoplay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (_) {
          _autoplay.schedule();
          return false;
        },
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _autoplay.schedule();
            return false;
          },
          child: _FeedAutoplayInherited(
            autoplay: _autoplay,
            child: widget.child,
          ),
        ),
      );
}

class _FeedAutoplayInherited extends InheritedWidget {
  const _FeedAutoplayInherited({required this.autoplay, required super.child});

  final FeedAutoplay autoplay;

  @override
  bool updateShouldNotify(_FeedAutoplayInherited old) =>
      autoplay != old.autoplay;
}
