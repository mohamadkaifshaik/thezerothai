import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'app_avatar.dart';

/// The most people a [AppFacepile] shows by default.
const int kAppFacepileMax = 3;

/// The default avatar diameter of a [AppFacepile].
const double kAppFacepileSize = 28;

/// How much each avatar overlaps the one before it, as a share of the
/// diameter.
const double kAppFacepileOverlap = 0.25;

/// The ring that separates overlapping avatars.
const double kAppFacepileRing = 2;

/// Overlapping circular avatars ("facepile"): up to [maxVisible] of [items]
/// in a row, each overlapping the one before it by [overlap] of its
/// diameter. The first avatar (the start edge, left in LTR) sits on top and
/// each later one tucks under it (reverse z-order). A [ringColor] ring, in
/// the colour of the surface behind the pile, separates them. With no
/// [items] it draws nothing.
///
/// Decorative: the count or label beside it speaks, so the pile adds no
/// semantics of its own.
class AppFacepile extends StatelessWidget {
  const AppFacepile({
    super.key,
    required this.items,
    this.maxVisible = kAppFacepileMax,
    this.size = kAppFacepileSize,
    this.overlap = kAppFacepileOverlap,
    this.ringColor,
    this.ringWidth = kAppFacepileRing,
    this.total,
  }) : assert(overlap >= 0 && overlap < 1);

  final List<AppFacepileItem> items;
  final int maxVisible;

  /// The diameter of each avatar, ring included.
  final double size;

  /// The overlap as a share of [size] (0.25: a quarter).
  final double overlap;

  /// The ring's colour: the surface the pile sits on. Null is the page
  /// colour (`colorScheme.surface`).
  final Color? ringColor;
  final double ringWidth;

  /// The real number of people when [items] is only some of them: the rest
  /// show as a "+N" bubble, and the pile is announced (the names, then "+N").
  /// Null: the count or label beside the pile speaks for it.
  final int? total;

  /// The distance from one avatar's start edge to the next one's.
  double get pitch => size * (1 - overlap);

  /// The pile's width for [count] avatars.
  double widthFor(int count) => count <= 0 ? 0 : size + (count - 1) * pitch;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(maxVisible).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final extra = math.max(0, (total ?? 0) - shown.length);
    final slots = shown.length + (extra > 0 ? 1 : 0);
    final ring = ringColor ?? Theme.of(context).colorScheme.surface;
    final names = [
      for (final item in shown)
        if (item.name.isNotEmpty) item.name,
      if (extra > 0) '+$extra',
    ];
    return Semantics(
      container: total != null,
      label: total == null || names.isEmpty ? null : names.join(', '),
      excludeSemantics: true,
      child: SizedBox(
        width: widthFor(slots),
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Paint order is child order: the last avatar first, so the
            // start-most one is painted last and sits on top.
            if (extra > 0)
              PositionedDirectional(
                start: shown.length * pitch,
                top: 0,
                child: _More(
                  extra: extra,
                  size: size,
                  ring: ring,
                  ringWidth: ringWidth,
                ),
              ),
            for (var i = shown.length - 1; i >= 0; i--)
              PositionedDirectional(
                key: ValueKey('app-facepile-$i'),
                start: i * pitch,
                top: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ring,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(ringWidth),
                    child: AppAvatar(
                      url: shown[i].url,
                      name: shown[i].name,
                      radius: size / 2 - ringWidth,
                      maxDecodePx: (size * 3).round(),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One person of an [AppFacepile].
@immutable
class AppFacepileItem {
  const AppFacepileItem({this.url = '', this.name = ''});

  final String url;
  final String name;
}

class _More extends StatelessWidget {
  const _More({
    required this.extra,
    required this.size,
    required this.ring,
    required this.ringWidth,
  });

  final int extra;
  final double size;
  final Color ring;
  final double ringWidth;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.surfaceContainerHighest,
        border: Border.all(color: ring, width: ringWidth),
      ),
      child: Text(
        '+$extra',
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: size * 0.32,
          fontWeight: FontWeight.w600,
          height: 1,
          color: colors.onSurface,
        ),
      ),
    );
  }
}
