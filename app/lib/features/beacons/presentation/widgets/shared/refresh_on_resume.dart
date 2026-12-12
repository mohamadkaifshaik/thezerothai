import 'package:flutter/widgets.dart';

/// Calls [onRefresh] when the app comes back to the foreground and the list
/// was last refreshed more than [staleAfter] ago. Plan statuses are never
/// derived from the clock on the device, so a list left open for hours
/// would otherwise show plans that started or ended as still open.
///
/// The first build counts as a refresh (the screen loads on open); every
/// resume past [staleAfter] calls [onRefresh] once. Works the same on
/// Android, iOS and web (a tab coming back into view is `resumed`).
class RefreshOnResume extends StatefulWidget {
  const RefreshOnResume({
    super.key,
    required this.onRefresh,
    required this.child,
    this.staleAfter = const Duration(minutes: 5),
    this.clock,
  });

  final VoidCallback onRefresh;
  final Widget child;
  final Duration staleAfter;

  /// The clock (tests); `DateTime.now` otherwise.
  final DateTime Function()? clock;

  @override
  State<RefreshOnResume> createState() => _RefreshOnResumeState();
}

class _RefreshOnResumeState extends State<RefreshOnResume> {
  late final AppLifecycleListener _listener;
  late DateTime _last;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _last = _now();
    _listener = AppLifecycleListener(onResume: _resumed);
  }

  void _resumed() {
    if (!mounted) return;
    final now = _now();
    if (now.difference(_last) < widget.staleAfter) return;
    _last = now;
    widget.onRefresh();
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
