import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../shared/widgets/primitives/display/dz_mark.dart';
import '../../icons/dz_icon.dart';
import '../../theme/app_theme.dart';
import 'app_nav_destination.dart';
import 'shell_fab.dart';

export 'app_nav_destination.dart';

/// The navigation rail of the wide layouts: the logo, the destinations, the
/// [create] button and, at the foot, the [account].
///
/// On a tablet it is 80 dp (plus the leading safe-area inset) with a hairline
/// on its trailing edge: each item an icon on a pill over its short name. The
/// destinations of `AppNavGroup.more` open from More, which calls
/// [onMoreFolded] with their indexes and is the selected item on one of their
/// pages. A window too short for all of it loses the logo first, then the
/// names; the items scroll under a [create] button that stays in reach. At a
/// text size where a name does not fit whole, every item is icon-only, with a
/// tooltip.
///
/// [extended] (a desktop) it is a 240 dp column with every destination on a
/// row of its own.
///
/// Every item is announced with its full name and its badge, as selected or
/// not; the selected one has the tinted pill and the accent colour. Keyboard:
/// one Tab stop (the selected item, else the first); the arrow keys move
/// between the items, the create button and the account, and the Tab stop
/// moves with them, so Tab and Shift+Tab leave the rail from wherever the
/// focus is; leaving resets it. Enter or Space activates.
class AppNavRail extends StatefulWidget {
  const AppNavRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.extended = false,
    this.create,
    this.account,
    this.moreHasOwnRows = true,
    this.onMoreFolded,
  });

  final List<AppNavDestination> destinations;

  /// The selected destination, or null when none is (Settings).
  final int? selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool extended;

  /// New post, or the page's own kind of new thing; null hides the button.
  final ShellFabAction? create;

  /// The account that opens the account menu; null hides it.
  final Widget? account;

  /// Whether More has rows of its own. Without them More shows only when
  /// other destinations open from it.
  final bool moreHasOwnRows;

  /// Opens More with the [folded] destinations (indexes into [destinations])
  /// listed first.
  final void Function(BuildContext anchor, List<int> folded)? onMoreFolded;

  @override
  State<AppNavRail> createState() => _AppNavRailState();
}

/// The non-destination stops of the keyboard ring.
enum _Slot { create, account }

const double _gap = 2;
const double _createSize = 52;

class _AppNavRailState extends State<AppNavRail> {
  // One wrapper node per keyboard stop (a destination index or a [_Slot]).
  // A wrapper never takes focus itself; it holds the stop's focusable
  // descendant out of Tab traversal unless the stop is the Tab stop.
  final _stops = <Object, FocusNode>{};

  // The keyboard ring of the last build, in visual order.
  List<Object> _ring = const [];

  // The stop the arrow keys moved to: the Tab stop while the focus stays in
  // the rail (roving tabindex), so Tab and Shift+Tab leave the rail from
  // it. Null: the selected item (else the first) is the Tab stop.
  Object? _roving;

  @override
  void dispose() {
    for (final node in _stops.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _stopNode(Object stop) => _stops.putIfAbsent(
    stop,
    () => FocusNode(
      debugLabel: 'AppNavRail $stop',
      canRequestFocus: false,
      skipTraversal: true,
    ),
  );

  Widget _stop(Object stop, {required bool tabStop, required Widget child}) =>
      Focus(
        focusNode: _stopNode(stop),
        canRequestFocus: false,
        skipTraversal: true,
        descendantsAreTraversable: tabStop,
        // Whatever brings the focus here (the arrows, or a closing menu that
        // gives it back to the stop that opened it: More, the account) makes
        // this stop the Tab stop. Only the state here: the focus manager is
        // mid-update, so the wrappers take the new traversability from the
        // next build.
        onFocusChange: (focused) {
          if (focused && _roving != stop) setState(() => _roving = stop);
        },
        child: child,
      );

  /// Makes [stop] the Tab stop: now (a Tab right after an arrow key, before
  /// the next frame, must already leave from it) and in the next build.
  void _rove(Object stop) {
    for (final MapEntry(key: s, value: node) in _stops.entries) {
      node.descendantsAreTraversable = s == stop;
    }
    if (_roving != stop) setState(() => _roving = stop);
  }

  /// Moves the focus [by] stops along the ring (arrow keys).
  void _move(int by) {
    final current = _ring.indexWhere((s) => _stops[s]?.hasFocus ?? false);
    if (current < 0) return;
    final next = (current + by).clamp(0, _ring.length - 1);
    if (next == current) return;
    final stop = _ring[next];
    final target = _stops[stop]?.descendants
        .where((n) => n.canRequestFocus)
        .firstOrNull;
    if (target == null) return;
    _rove(stop);
    target.requestFocus();
    final context = target.context;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: Duration.zero,
        alignmentPolicy: by > 0
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.paddingOf(context);
    final leading = Directionality.of(context) == TextDirection.ltr
        ? padding.left
        : padding.right;
    final destinations = widget.destinations;
    final more = destinations.indexWhere((d) => d.onActivate != null);
    final folded = <int>[
      if (!widget.extended && more >= 0)
        for (final (i, d) in destinations.indexed)
          if (i != more && d.group == AppNavGroup.more) i,
    ];
    final items = <int>[
      for (final (i, _) in destinations.indexed)
        if (!folded.contains(i) &&
            (i != more || widget.moreHasOwnRows || folded.isNotEmpty))
          i,
    ];
    var selected = widget.selectedIndex;
    if (selected != null && folded.contains(selected)) selected = more;
    _ring = [
      ...items,
      if (widget.create != null) _Slot.create,
      if (widget.account != null) _Slot.account,
    ];
    final Object? tabStop = _roving != null && _ring.contains(_roving)
        ? _roving
        : items.contains(selected)
        ? selected
        : items.firstOrNull;

    void activate(BuildContext anchor, int i) {
      final activate = destinations[i].onActivate;
      if (activate == null) {
        widget.onDestinationSelected(i);
      } else if (folded.isNotEmpty && widget.onMoreFolded != null) {
        widget.onMoreFolded!(anchor, folded);
      } else {
        activate(anchor);
      }
    }

    Widget item(int i, {bool labelled = true}) => _stop(
      i,
      tabStop: i == tabStop,
      child: Builder(
        builder: (anchor) => _Item(
          destination: destinations[i],
          selected: i == selected,
          extended: widget.extended,
          labelled: labelled,
          onTap: () => activate(anchor, i),
        ),
      ),
    );
    final create = switch (widget.create) {
      null => null,
      final create => _stop(
        _Slot.create,
        tabStop: tabStop == _Slot.create,
        child: widget.extended
            ? AppPillButton(
                label: create.tooltip,
                icon: create.icon,
                size: AppButtonSize.large,
                onPressed: create.onPressed,
              )
            : _CreateCircle(create),
      ),
    };
    final account = widget.account == null
        ? null
        : _stop(
            _Slot.account,
            tabStop: tabStop == _Slot.account,
            child: widget.account!,
          );
    // A Material, not a coloured box: the items' ink paints on it.
    return Material(
      color: theme.colorScheme.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: widget.extended
              ? null
              : BorderDirectional(
                  end: BorderSide(color: context.appColors.hairline),
                ),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: leading,
            top: padding.top,
            bottom: padding.bottom,
          ),
          // Leaving the rail gives the Tab stop back to the selected item.
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) {
              if (!focused && _roving != null) setState(() => _roving = null);
            },
            child: Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.arrowUp):
                    DirectionalFocusIntent(TraversalDirection.up),
                SingleActivator(LogicalKeyboardKey.arrowDown):
                    DirectionalFocusIntent(TraversalDirection.down),
              },
              child: Actions(
                actions: {DirectionalFocusIntent: _RovingFocusAction(_move)},
                child: widget.extended
                    ? _extended(
                        context,
                        [for (final i in items) item(i)],
                        create,
                        account,
                      )
                    : LayoutBuilder(
                        builder: (context, box) => _compact(
                          context,
                          box.maxHeight,
                          items,
                          item,
                          create,
                          account,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compact(
    BuildContext context,
    double height,
    List<int> items,
    Widget Function(int, {bool labelled}) item,
    Widget? create,
    Widget? account,
  ) {
    const edge = 14.0;
    const logo = 40.0;
    const logoSlot = logo + 10 + _gap;
    final fixed =
        2 * edge +
        (items.length - 1) * _gap +
        (create == null ? 0 : 10 + _gap + _createSize) +
        (account == null ? 0 : AppSpacing.minTapTarget + _gap);
    final names = _Item.namesFit(context, [
      for (final i in items) widget.destinations[i],
    ]);
    final full = fixed + items.length * _Item.labelledHeight;
    final labelled = names && full <= height;
    final needed = labelled ? full : fixed + items.length * _Item.iconHeight;
    final column = Column(
      spacing: _gap,
      children: [for (final i in items) item(i, labelled: labelled)],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: edge),
      child: Column(
        children: [
          if (needed + logoSlot <= height)
            const Padding(
              padding: EdgeInsets.only(bottom: 10 + _gap),
              child: ExcludeSemantics(child: DzLogo(size: logo)),
            ),
          // Scrolls only when the items do not fit: never an overflow.
          if (needed <= height)
            column
          else
            Expanded(
              child: SingleChildScrollView(primary: false, child: column),
            ),
          if (create != null)
            Padding(
              padding: const EdgeInsets.only(top: 10 + _gap),
              child: create,
            ),
          if (needed <= height) const Spacer(),
          ?account,
        ],
      ),
    );
  }

  Widget _extended(
    BuildContext context,
    List<Widget> items,
    Widget? create,
    Widget? account,
  ) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: SizedBox(
      width: AppSize.railExtended,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.smd,
              18,
              AppSpacing.smd,
              AppSpacing.md,
            ),
            child: ExcludeSemantics(
              child: Row(
                spacing: 12,
                children: [
                  const DzLogo(size: 36),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'DZEROTH',
                        style: AppTextStyles.dzWordmark(Theme.of(context)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  ...items,
                  if (create != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.smd),
                      child: create,
                    ),
                ],
              ),
            ),
          ),
          if (account != null)
            Padding(
              padding: const EdgeInsets.only(top: _gap, bottom: AppSpacing.md),
              child: account,
            ),
        ],
      ),
    ),
  );
}

/// Up and Down move along the rail's ring (roving focus). The stock
/// directional traversal cannot: it skips the nodes held out of Tab
/// traversal, which is every item but the Tab stop. Left and Right keep the
/// stock behaviour (to the pane beside the rail).
class _RovingFocusAction extends Action<DirectionalFocusIntent> {
  _RovingFocusAction(this.move);

  final void Function(int by) move;

  @override
  Object? invoke(DirectionalFocusIntent intent) {
    switch (intent.direction) {
      case TraversalDirection.up:
        move(-1);
      case TraversalDirection.down:
        move(1);
      case TraversalDirection.left:
      case TraversalDirection.right:
        primaryFocus?.focusInDirection(intent.direction);
    }
    return null;
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.destination,
    required this.selected,
    required this.extended,
    required this.labelled,
    required this.onTap,
  });

  final AppNavDestination destination;
  final bool selected;
  final bool extended;

  /// The tablet's name under the icon.
  final bool labelled;
  final VoidCallback onTap;

  static const double labelledHeight = 56;
  static const double iconHeight = AppSpacing.minTapTarget;
  static const double _width = 72;

  static TextStyle _name(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall!.copyWith(
        fontSize: AppFontSize.badge,
        height: 14 / 11,
        fontWeight: AppTypeTokens.weightLabel,
      );

  /// Every name on one line, whole, and no taller than its place.
  static bool namesFit(BuildContext context, List<AppNavDestination> items) {
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(1) > 1.3) return false;
    return items.every(
      (d) =>
          TextPainter.computeWidth(
            text: TextSpan(
              text: d.shortLabel ?? d.label,
              style: _name(context),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          ) <=
          _width,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final color = selected
        ? colors.accentText
        : extended
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;
    final fill = selected ? colors.tealTint : Colors.transparent;
    // The page itself shows what is new there.
    final news = destination.badgeLabel.isNotEmpty && !selected;
    final glyph = destination.glyph(
      context,
      selected: selected,
      size: extended ? 23 : 22,
      color: color,
    );
    final cell = extended
        ? Material(
            color: fill,
            shape: const StadiumBorder(),
            child: AppInkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      glyph,
                      const SizedBox(width: AppSpacing.md),
                      // A large text size makes a long name smaller, never
                      // shorter.
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            destination.label,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: AppFontSize.row,
                              fontWeight: selected
                                  ? AppTypeTokens.weightUi
                                  : AppTypeTokens.weightMedium,
                              color: color,
                            ),
                          ),
                        ),
                      ),
                      if (news) AppCount(destination.badgeLabel),
                    ],
                  ),
                ),
              ),
            ),
          )
        : SizedBox(
            width: _width,
            height: labelled ? labelledHeight : iconHeight,
            child: AppInkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 3,
                children: [
                  Ink(
                    width: 52,
                    height: 30,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: fill,
                    ),
                    child: Center(
                      child: AppNewsDot(
                        shown: news,
                        ringColor: theme.colorScheme.surface,
                        child: glyph,
                      ),
                    ),
                  ),
                  if (labelled)
                    Text(
                      destination.shortLabel ?? destination.label,
                      maxLines: 1,
                      style: _name(context).copyWith(color: color),
                    ),
                ],
              ),
            ),
          );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: destination.onActivate == null,
      label: destination.spokenAs(
        destination.semanticsLabel ?? destination.label,
      ),
      onTap: onTap,
      excludeSemantics: true,
      child: extended || labelled
          ? cell
          : Tooltip(
              message: destination.label,
              excludeFromSemantics: true,
              child: cell,
            ),
    );
  }
}

/// The tablet's round create button.
class _CreateCircle extends StatelessWidget {
  const _CreateCircle(this.action);

  final ShellFabAction action;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return IconButton(
      tooltip: action.tooltip,
      onPressed: action.onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(_createSize),
        minimumSize: const Size.square(_createSize),
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
        backgroundColor: colors.primaryFill,
        foregroundColor: colors.primaryFillLabel,
      ),
      icon: DzIcon(action.icon, size: 23, strokeWidth: 2.2),
    );
  }
}
