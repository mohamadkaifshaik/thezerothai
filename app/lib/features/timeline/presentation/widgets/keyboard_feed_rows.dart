import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/post/card/post_keyboard_actions.dart';

/// Where `j` and `k` leave the selected row: a little below the top of the
/// feed, so the header above it never covers it.
const kKeyboardFeedRowAlignment = 0.08;

/// The `j` / `k` selection of one feed's rows (roadmap P2-2, W8). Each built
/// row registers itself through a [KeyboardFeedRow]; [move] focuses the next
/// or previous selectable row and scrolls it into view.
class FeedKeyboardRows {
  final Map<int, _KeyboardFeedRowState> _rows = {};

  /// Moves the selection by [step] (+1 or -1) among the [itemCount] rows,
  /// skipping the rows [selectable] refuses (gaps). With no selected row on
  /// screen the first visible row is selected. Says whether a row was
  /// selected.
  bool move(
    int step, {
    required int itemCount,
    required bool Function(int index) selectable,
    required bool reduceMotion,
  }) {
    if (itemCount == 0) return false;
    final current = _currentIndex();
    int target;
    if (current == null) {
      final first = _firstVisibleIndex();
      if (first == null) return false;
      target = first;
      while (target < itemCount && !selectable(target)) {
        target++;
      }
    } else {
      target = current + step;
      while (target >= 0 && target < itemCount && !selectable(target)) {
        target += step;
      }
    }
    if (target < 0 || target >= itemCount) return current != null;
    final row = _rows[target];
    if (row == null || !row.mounted) return false;
    row.select(reduceMotion: reduceMotion);
    return true;
  }

  /// The focused row while it is still on screen.
  int? _currentIndex() {
    for (final entry in _rows.entries) {
      final row = entry.value;
      if (row.mounted && row._node.hasFocus && row._onScreen()) {
        return entry.key;
      }
    }
    return null;
  }

  /// The indices of the built rows that are on screen now, top first, or
  /// null when no row registered (a feed drawn by its own sliver), so the
  /// caller can tell "nothing visible" from "not tracked here".
  List<int>? visibleIndices() {
    if (_rows.isEmpty) return null;
    final indices = _rows.keys.toList()..sort();
    return [
      for (final index in indices)
        if (_rows[index]!.mounted && _rows[index]!._onScreen()) index,
    ];
  }

  /// The built row nearest the top of its viewport that is still visible.
  int? _firstVisibleIndex() {
    final indices = _rows.keys.toList()..sort();
    for (final index in indices) {
      final row = _rows[index]!;
      if (row.mounted && row._onScreen()) return index;
    }
    return null;
  }
}

/// One feed row that `j` / `k` can select: it takes the focus, draws a focus
/// ring and opens with Enter. While selected, `l` likes, `r` replies and `b`
/// bookmarks it through its own action bar's callbacks (a key whose button
/// the post does not offer does nothing). Not a Tab stop (the card's own
/// buttons are).
class KeyboardFeedRow extends StatefulWidget {
  const KeyboardFeedRow({
    super.key,
    required this.rows,
    required this.index,
    required this.onOpen,
    required this.child,
  });

  final FeedKeyboardRows rows;
  final int index;
  final VoidCallback onOpen;
  final Widget child;

  @override
  State<KeyboardFeedRow> createState() => _KeyboardFeedRowState();
}

class _KeyboardFeedRowState extends State<KeyboardFeedRow> {
  final FocusNode _node = FocusNode(
    debugLabel: 'KeyboardFeedRow',
    skipTraversal: true,
  );
  bool _focused = false;
  final PostKeyboardActionsSlot _actions = PostKeyboardActionsSlot();

  @override
  void initState() {
    super.initState();
    widget.rows._rows[widget.index] = this;
  }

  @override
  void didUpdateWidget(KeyboardFeedRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rows != widget.rows || oldWidget.index != widget.index) {
      _unregister(oldWidget);
      widget.rows._rows[widget.index] = this;
    }
  }

  @override
  void dispose() {
    _unregister(widget);
    _node.dispose();
    super.dispose();
  }

  void _unregister(KeyboardFeedRow from) {
    if (identical(from.rows._rows[from.index], this)) {
      from.rows._rows.remove(from.index);
    }
  }

  /// Overlaps the viewport of its scroll view (or the window without one).
  bool _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final scrollable = Scrollable.maybeOf(context);
    final viewport = scrollable?.context.findRenderObject();
    if (viewport is RenderBox && viewport.attached && viewport.hasSize) {
      final area = viewport.localToGlobal(Offset.zero) & viewport.size;
      // A row whose last pixels peek under the header is behind, not on.
      return rect.bottom > area.top + 1 && rect.top < area.bottom - 1;
    }
    final view = View.of(context);
    final window = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    return rect.overlaps(window);
  }

  void select({required bool reduceMotion}) {
    _node.requestFocus();
    Scrollable.ensureVisible(
      context,
      alignment: kKeyboardFeedRowAlignment,
      duration: reduceMotion ? Duration.zero : AppMotion.chromeFade,
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      // Enter on one of the card's own buttons presses that button.
      if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
      widget.onOpen();
      return KeyEventResult.handled;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final actions = _actions.actions;
    final VoidCallback? action = switch (event.character) {
      'l' => actions?.onLike,
      'r' => actions?.onReply,
      'b' => actions?.onBookmark,
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      onKeyEvent: _onKey,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: _focused
              ? Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                )
              : null,
        ),
        child: PostKeyboardActionsScope(slot: _actions, child: widget.child),
      ),
    );
  }
}
