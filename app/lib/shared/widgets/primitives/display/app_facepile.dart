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
  }) : assert(overlap >= 0 && overlap < 1);

  final List<AppAvatarStackItem> items;
  final int maxVisible;

  /// The diameter of each avatar, ring included.
  final double size;

  /// The overlap as a share of [size] (0.25: a quarter).
  final double overlap;

  /// The ring's colour: the surface the pile sits on. Null is the page
  /// colour (`colorScheme.surface`).
  final Color? ringColor;
  final double ringWidth;

  /// The distance from one avatar's start edge to the next one's.
  double get pitch => size * (1 - overlap);

  /// The pile's width for [count] avatars.
  double widthFor(int count) => count <= 0 ? 0 : size + (count - 1) * pitch;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(maxVisible).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final ring = ringColor ?? Theme.of(context).colorScheme.surface;
    return ExcludeSemantics(
      child: SizedBox(
        width: widthFor(shown.length),
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Paint order is child order: the last avatar first, so the
            // start-most one is painted last and sits on top.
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
