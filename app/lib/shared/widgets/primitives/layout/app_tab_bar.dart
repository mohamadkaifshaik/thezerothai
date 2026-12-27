import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_geometry.dart';
import '../buttons/app_ink_well.dart';
import 'app_main_column.dart';

/// One tab of an [AppTabBar]: a text label.
@immutable
class AppTab {
  const AppTab({required this.label, this.key});

  final String label;

  /// Optional identity for measuring or revealing a particular tab.
  final Key? key;
}

/// The one tab row of the app: 48dp tall (it grows with the text scale) over a
/// hairline, the chosen label w700 in the primary text colour, the others w600
/// in the secondary one, and a short bar under the middle of the chosen tab.
/// Selection therefore reads from weight and the bar, never colour alone.
///
/// The tabs share the width equally; a label too long for its share takes what
/// it needs from the others. Where they do not all fit, or with
/// [startAligned], they keep their natural width, start at the leading edge
/// and scroll.
///
/// The bar slides from tab to tab, following [controller] (a swipe between
/// pages included) when one is given, else easing to a new [selectedIndex]; it
/// jumps under reduce-motion.
///
/// One tab is valid (Home shows only "Following"). It is not a `TabBar`: it
/// works without a `TabController`, inside pinned slivers. It announces each
/// tab as a selected / unselected button of one mutually exclusive group, and
/// the arrow keys move the selection while a tab has focus.
///
/// For two or three views of the same list on a track, see
/// `AppSegmentedChoice`.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.semanticLabel,
    this.controller,
    this.startAligned = false,
  }) : assert(tabs.length > 0, 'a tab bar needs at least one tab');

  final List<AppTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Drives the bar while its pages animate or are swiped
  /// (`controller.animation`); null eases it on [selectedIndex] changes.
  final TabController? controller;

  /// Never spread over the width (a search's many tabs).
  final bool startAligned;

  /// Spoken name of the whole group.
  final String? semanticLabel;

  /// The painter of the hairline under the row.
  @visibleForTesting
  static const hairlineKey = ValueKey('app-tab-bar-hairline');

  static const double _sidePadding = 4;
  static const double _labelPadding = 4;
  static const double _hairline = 1;

  /// The height of the bar at the ambient text scale, hairline included. A
  /// pinned sliver header that holds the bar reserves exactly this.
  static double heightFor(BuildContext context) {
    final label = AppTextStyles.dzTab(Theme.of(context), selected: true);
    final line =
        MediaQuery.textScalerOf(context).scale(label.fontSize ?? 15) *
        (label.height ?? 1.33);
    return math
            .max(AppSpacing.minTapTarget, line + 2 * AppSpacing.smd)
            .ceilToDouble() +
        _hairline;
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(List<double>? widths) => _TabRow(
      widths: widths,
      tabs: tabs,
      selectedIndex: selectedIndex,
      onChanged: onChanged,
      controller: controller,
      semanticLabel: semanticLabel,
    );
    if (startAligned) return bar(null);
    return LayoutBuilder(
      builder: (context, box) =>
          bar(_shares(context, box.maxWidth - 2 * _sidePadding)),
    );
  }

  /// The width of each tab in [width]; null when the labels do not all fit.
  List<double>? _shares(BuildContext context, double width) {
    final style = AppTextStyles.dzTab(Theme.of(context), selected: true);
    final needs = [
      for (final tab in tabs)
        2 * _labelPadding +
            TextPainter.computeWidth(
              text: TextSpan(text: tab.label, style: style),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
              maxLines: 1,
            ).ceilToDouble(),
    ];
    if (needs.fold<double>(0, (sum, need) => sum + need) > width) return null;
    // What is left is shared again until every label has room.
    var share = width / tabs.length;
    for (var i = 0; i < tabs.length; i++) {
      final long = needs.where((need) => need > share).toList();
      if (long.isEmpty || long.length == tabs.length) break;
      final left = width - long.fold<double>(0, (sum, need) => sum + need);
      share = left / (tabs.length - long.length);
    }
    return [for (final need in needs) math.max(need, share)];
  }
}

/// The hairline under the row, drawn past the column on both sides by [bleed]
/// (the `AppMainColumn`'s bleed), so it spans the pane.
class _HairlinePainter extends CustomPainter {
  const _HairlinePainter({required this.bleed, required this.color});

  final double bleed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTRB(
      -bleed,
      size.height - AppTabBar._hairline,
      size.width + bleed,
      size.height,
    ),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_HairlinePainter old) =>
      bleed != old.bleed || color != old.color;
}

class _TabRow extends StatefulWidget {
  const _TabRow({
    required this.widths,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    required this.controller,
    required this.semanticLabel,
  });

  /// Of each tab; null: their natural widths, scrolling.
  final List<double>? widths;
  final List<AppTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final TabController? controller;
  final String? semanticLabel;

  @override
  State<_TabRow> createState() => _TabRowState();
}

class _TabRowState extends State<_TabRow> with SingleTickerProviderStateMixin {
  /// How long the bar takes to slide without a controller.
  static const Duration _slide = Duration(milliseconds: 250);

  final GlobalKey _rowKey = GlobalKey();
  late List<GlobalKey> _cellKeys;

  /// The bar's position as a fractional tab index when there is no
  /// controller.
  late final AnimationController _own;

  int get _active => widget.controller?.index ?? widget.selectedIndex;

  void _onControllerTick() {
    if (!mounted) return;
    setState(() {});
    _reveal();
  }

  /// The tab last brought into view.
  int? _revealed;

  /// Brings the chosen tab to the middle of a row that scrolls, when some of
  /// it is out of view. Only the row moves, not the page around it.
  void _reveal() {
    if (widget.widths != null || _revealed == _active) return;
    final opening = _revealed == null;
    _revealed = _active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _active >= _cellKeys.length) return;
      final cell = _cellKeys[_active].currentContext;
      final box = cell?.findRenderObject();
      if (cell == null || box == null) return;
      final position = Scrollable.of(cell).position;
      final viewport = RenderAbstractViewport.of(box);
      final atStart = viewport.getOffsetToReveal(box, 0).offset;
      final atEnd = viewport.getOffsetToReveal(box, 1).offset;
      if (position.pixels <= atStart && position.pixels >= atEnd) return;
      unawaited(
        position.ensureVisible(
          box,
          alignment: .5,
          duration: opening || MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : _slide,
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _own = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
    widget.controller?.addListener(_onControllerTick);
    _keys();
    _reveal();
  }

  void _keys() {
    _cellKeys = [for (final _ in widget.tabs) GlobalKey()];
  }

  @override
  void didUpdateWidget(_TabRow old) {
    super.didUpdateWidget(old);
    if (old.tabs.length != widget.tabs.length) {
      _keys();
      _revealed = null;
    }
    _reveal();
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_onControllerTick);
      widget.controller?.addListener(_onControllerTick);
    }
    if (widget.controller == null &&
        old.selectedIndex != widget.selectedIndex) {
      final target = widget.selectedIndex.toDouble();
      if (MediaQuery.disableAnimationsOf(context)) {
        _own.value = target;
      } else {
        _own.animateTo(target, duration: _slide, curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerTick);
    _own.dispose();
    super.dispose();
  }

  void _move(int delta) {
    final next = (widget.selectedIndex + delta).clamp(
      0,
      widget.tabs.length - 1,
    );
    if (next != widget.selectedIndex) widget.onChanged(next);
  }

  Widget _cell(BuildContext context, int i) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tab = widget.tabs[i];
    final selected = i == _active;
    void choose() {
      HapticFeedback.selectionClick();
      widget.onChanged(i);
    }

    return Semantics(
      key: tab.key,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: tab.label,
      onTap: choose,
      excludeSemantics: true,
      child: AppInkWell(
        key: _cellKeys[i],
        onTap: choose,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: AppSpacing.minTapTarget),
          child: Padding(
            // Two scrolling labels stand 24 apart.
            padding: EdgeInsets.symmetric(
              horizontal: widget.widths == null
                  ? AppSpacing.smd
                  : AppTabBar._labelPadding,
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                tab.label,
                maxLines: 1,
                style: AppTextStyles.dzTab(theme, selected: selected).copyWith(
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final widths = widget.widths;
    final cells = [
      for (var i = 0; i < widget.tabs.length; i++) _cell(context, i),
    ];
    Widget row = CustomPaint(
      key: _rowKey,
      foregroundPainter: _BarPainter(
        position: widget.controller?.animation ?? _own,
        reduce: MediaQuery.disableAnimationsOf(context),
        color: colors.selectedIndicator,
        rowKey: _rowKey,
        cellKeys: _cellKeys,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, cell) in cells.indexed)
            widths == null ? cell : SizedBox(width: widths[i], child: cell),
        ],
      ),
    );
    row = widths != null
        ? Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTabBar._sidePadding,
            ),
            child: row,
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // The first label stands 16 from the edge.
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: row,
          );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1),
        },
        child: CustomPaint(
          key: AppTabBar.hairlineKey,
          painter: _HairlinePainter(
            bleed: AppMainColumnBleed.of(context),
            color: colors.hairline,
          ),
          child: SizedBox(
            width: double.infinity,
            height: AppTabBar.heightFor(context),
            child: row,
          ),
        ),
      ),
    );
  }
}

/// The short bar under the chosen tab: between the tabs on each side of the
/// fractional [position], so it slides as the pages move. Repaints on
/// [position] only (no rebuild).
class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.position,
    required this.reduce,
    required this.color,
    required this.rowKey,
    required this.cellKeys,
  }) : super(repaint: position);

  final Animation<double> position;
  final bool reduce;
  final Color color;
  final GlobalKey rowKey;
  static const double _width = 36;
  static const double _height = 3;

  final List<GlobalKey> cellKeys;

  /// The middle of tab [i] in the row's coordinates; null before layout.
  double? _middle(int i, RenderBox row) {
    final box = cellKeys[i].currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset(box.size.width / 2, 0), ancestor: row).dx;
  }

  Rect? _rectAt(double at, RenderBox row, Size size) {
    final last = cellKeys.length - 1;
    final clamped = (reduce ? at.roundToDouble() : at).clamp(
      0.0,
      last.toDouble(),
    );
    final from = clamped.floor();
    final a = _middle(from, row);
    final b = _middle(math.min(from + 1, last), row);
    if (a == null || b == null) return null;
    return Rect.fromLTWH(
      a + (b - a) * (clamped - from) - _width / 2,
      size.height - _height,
      _width,
      _height,
    );
  }

  /// The rect painted last (row coordinates), for [debugTabBarRect].
  Rect? lastRect;

  @override
  void paint(Canvas canvas, Size size) {
    final row = rowKey.currentContext?.findRenderObject();
    if (row is! RenderBox || !row.hasSize) return;
    final rect = _rectAt(position.value, row, size);
    lastRect = rect;
    if (rect == null) return;
    const radius = Radius.circular(_height);
    canvas.drawRRect(
      RRect.fromRectAndCorners(rect, topLeft: radius, topRight: radius),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.position != position ||
      old.reduce != reduce ||
      old.color != color ||
      !identical(old.cellKeys, cellKeys);
}

/// The bar last painted by the [AppTabBar] whose row paints with
/// [renderObject] (a `RenderCustomPaint`), in global coordinates; null for
/// any other render object or before the first paint.
@visibleForTesting
Rect? debugTabBarRect(RenderObject renderObject) {
  if (renderObject is! RenderCustomPaint) return null;
  final painter = renderObject.foregroundPainter;
  if (painter is! _BarPainter) return null;
  final rect = painter.lastRect;
  if (rect == null) return null;
  return rect.shift(renderObject.localToGlobal(Offset.zero));
}

/// Marks a sliver that spans the whole pane: a screen that wraps its slivers
/// in the reading column's padding (the Home feed) leaves these alone.
abstract interface class PaneWideSliver {}

/// The tab bar of a main screen as a pinned sliver: it stays at the top when
/// the floating top bar above it hides on scroll down. The bar sits in the
/// reading column ([ShellGeometry.readableInset]) and its hairline spans the
/// pane, as in the unpinned layout.
class AppPinnedTabBarSliver extends StatelessWidget implements PaneWideSliver {
  const AppPinnedTabBarSliver({super.key, required this.child});

  /// The [AppTabBar] (or a binding that builds one).
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final extent = AppTabBar.heightFor(context);
    // The surface of the top bar above it, so there is no seam.
    final color = Theme.of(context).colorScheme.surface.withValues(alpha: 0.88);
    // The status bar: the tablet pane has no outer SafeArea, so with the top
    // bar scrolled away this header would pin under it.
    final topInset = MediaQuery.paddingOf(context).top;
    // Read here: a sliver layout builder cannot depend on inherited widgets.
    final column = ShellGeometry.readableMaxWidth(
      context,
      otherwise: AppBreakpoints.mobile,
    );
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final inset = math.max(0.0, (constraints.crossAxisExtent - column) / 2);
        // Where the header sits in the viewport: under the top bar while it is
        // shown (the bar already took the inset), at 0 once it floated away.
        final top =
            constraints.viewportMainAxisExtent -
            constraints.remainingPaintExtent;
        final reserve = math.max(0.0, topInset - top);
        return SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedBarDelegate(
            extent: extent + reserve,
            reserve: reserve,
            inset: inset,
            color: color,
            child: child,
          ),
        );
      },
    );
  }
}

class _PinnedBarDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedBarDelegate({
    required this.extent,
    required this.reserve,
    required this.inset,
    required this.color,
    required this.child,
  });

  final double extent;

  /// The top part of [extent] kept clear for the status bar.
  final double reserve;
  final double inset;
  final Color color;
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  bool shouldRebuild(_PinnedBarDelegate old) =>
      extent != old.extent ||
      reserve != old.reserve ||
      inset != old.inset ||
      color != old.color ||
      !identical(child, old.child);

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      ColoredBox(
        color: color,
        child: Padding(
          padding: EdgeInsets.only(left: inset, right: inset, top: reserve),
          child: AppMainColumnBleed(bleed: inset, child: child),
        ),
      );
}

/// One page of a [TabBarView] kept alive while swiped out of sight: its
/// state, cubit, cached rows and scroll offset survive a tab change, so going
/// back to a tab asks nothing more.
class AppKeepAliveTabPage extends StatefulWidget {
  const AppKeepAliveTabPage({super.key, required this.child});

  final Widget child;

  @override
  State<AppKeepAliveTabPage> createState() => _AppKeepAliveTabPageState();
}

class _AppKeepAliveTabPageState extends State<AppKeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
