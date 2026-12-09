import 'package:material_ui/material_ui.dart';

/// Pull to refresh for a [NestedScrollView] whose body is a pager of lists
/// (Home's timelines, Explore's tabs).
///
/// A list's own [RefreshIndicator] never sees the overscroll of a nested
/// scroll, so this one wraps the whole view and refreshes the page on screen:
/// the page that a [NestedRefreshTarget] marks active. With no such page,
/// pulling shows nothing.
class NestedRefresh extends StatefulWidget {
  const NestedRefresh({super.key, required this.child});

  /// The [NestedScrollView].
  final Widget child;

  @override
  State<NestedRefresh> createState() => _NestedRefreshState();
}

class _NestedRefreshState extends State<NestedRefresh> {
  Object? _owner;
  Future<void> Function()? _refresh;

  void _claim(Object owner, Future<void> Function() refresh) {
    _owner = owner;
    _refresh = refresh;
  }

  void _release(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _refresh = null;
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () => _refresh?.call() ?? Future<void>.value(),
    // The nested view's own scroll is depth 0, the pager's 1 (horizontal),
    // a page's list 2. Deeper scrolls (a carousel in a post) and sideways
    // ones never start a refresh.
    notificationPredicate: (notification) =>
        _refresh != null &&
        notification.depth <= 2 &&
        notification.metrics.axis == Axis.vertical,
    child: widget.child,
  );
}

/// A page of the pager under a [NestedRefresh]: while [active] (on screen),
/// pulling down refreshes it with [onRefresh]. Without a [NestedRefresh]
/// above, it does nothing.
class NestedRefreshTarget extends StatefulWidget {
  const NestedRefreshTarget({
    super.key,
    required this.active,
    required this.onRefresh,
    required this.child,
  });

  final bool active;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<NestedRefreshTarget> createState() => _NestedRefreshTargetState();
}

class _NestedRefreshTargetState extends State<NestedRefreshTarget> {
  _NestedRefreshState? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.findAncestorStateOfType<_NestedRefreshState>();
    if (scope != _scope) {
      _scope?._release(this);
      _scope = scope;
    }
  }

  @override
  void dispose() {
    _scope?._release(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Each build: the page may have turned active or inactive, or been given
    // a new callback.
    final scope = _scope;
    if (scope != null) {
      widget.active
          ? scope._claim(this, () => widget.onRefresh())
          : scope._release(this);
    }
    return widget.child;
  }
}
