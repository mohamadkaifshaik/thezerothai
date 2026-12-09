import 'package:material_ui/material_ui.dart';

/// A `TabBarView` page of a `NestedScrollView` body that keeps its list and
/// scroll offset while another page is shown.
///
/// Only the page on screen is attached to the nested view's inner controller:
/// the coordinator moves every position attached to it, so a hidden page left
/// attached would scroll along with the visible one. The page's `Scrollable`
/// keeps one controller of its own for its whole life, and that controller
/// attaches and detaches the same position as the page is shown and hidden.
///
/// Do not swap the page's `PrimaryScrollController` instead. That rebuilds the
/// list, and `NestedScrollView` restores a rebuilt list's offset only while
/// its header is fully scrolled away, so a reader who had brought the header
/// back to change tab lands at the top.
class NestedTabPage extends StatefulWidget {
  const NestedTabPage({
    super.key,
    required this.tabs,
    required this.index,
    required this.child,
  });

  /// The pager this is page [index] of.
  final TabController tabs;
  final int index;
  final Widget child;

  @override
  State<NestedTabPage> createState() => _NestedTabPageState();
}

class _NestedTabPageState extends State<NestedTabPage>
    with AutomaticKeepAliveClientMixin {
  final _PageScrollController _controller = _PageScrollController();
  ScrollController? _nested;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _listen(widget.tabs);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _nested = PrimaryScrollController.maybeOf(context);
    _follow();
  }

  @override
  void didUpdateWidget(NestedTabPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabs != widget.tabs) {
      _unlisten(oldWidget.tabs);
      _listen(widget.tabs);
    }
    _follow();
  }

  void _listen(TabController tabs) {
    tabs.addListener(_follow);
    tabs.animation?.addListener(_follow);
  }

  void _unlisten(TabController tabs) {
    tabs.removeListener(_follow);
    tabs.animation?.removeListener(_follow);
  }

  /// A tapped tab takes over at once, before it has slid in: a drag in that
  /// moment must move it, not the list that is leaving. A swipe hands over
  /// when the page is more than half across.
  void _follow() {
    final tabs = widget.tabs;
    final shown = tabs.indexIsChanging
        ? tabs.index
        : (tabs.animation?.value ?? tabs.index).round();
    _controller.follow(_nested, active: shown == widget.index);
  }

  @override
  void dispose() {
    _unlisten(widget.tabs);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PrimaryScrollController(
      controller: _controller,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: widget.child,
    );
  }
}

/// One page's controller. Its positions are made by the nested view's inner
/// controller and attached to it only while the page is shown.
class _PageScrollController extends ScrollController {
  ScrollController? _nested;
  bool _active = false;

  void follow(ScrollController? nested, {required bool active}) {
    if (identical(nested, _nested) && active == _active) return;
    for (final position in positions) {
      _leave(position);
    }
    _nested = nested;
    _active = active;
    for (final position in positions) {
      _join(position);
    }
  }

  void _join(ScrollPosition position) {
    final nested = _nested;
    if (!_active || nested == null) return;
    if (!nested.positions.contains(position)) nested.attach(position);
  }

  void _leave(ScrollPosition position) {
    final nested = _nested;
    if (nested == null || !nested.positions.contains(position)) return;
    // A fling must not go on moving a page nobody sees. Stopped after the
    // frame: ending a scroll tells listeners, which may rebuild.
    if (position case final ScrollActivityDelegate delegate
        when position.isScrollingNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (positions.contains(position) && !_active) {
          position.beginActivity(IdleScrollActivity(delegate));
        }
      });
    }
    nested.detach(position);
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) =>
      _nested?.createScrollPosition(physics, context, oldPosition) ??
      super.createScrollPosition(physics, context, oldPosition);

  @override
  void attach(ScrollPosition position) {
    super.attach(position);
    _join(position);
  }

  @override
  void detach(ScrollPosition position) {
    final nested = _nested;
    if (nested != null && nested.positions.contains(position)) {
      nested.detach(position);
    }
    super.detach(position);
  }
}
