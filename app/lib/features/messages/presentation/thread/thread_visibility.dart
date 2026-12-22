import 'package:flutter/widgets.dart';

/// Tells a thread whether the person can see it: the app is in front and no
/// other page covers the thread. A thread that is not seen polls slowly or not
/// at all, and marks nothing read.
mixin ThreadVisibility<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  bool _appVisible = true;
  bool _routeVisible = true;

  /// Called on each change of the app or the page, also with the same answer.
  void onVisible(bool visible);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Covered by another page (a profile, the group's info): not on screen.
    _routeVisible = TickerMode.valuesOf(context).enabled;
    onVisible(_appVisible && _routeVisible);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is a system sheet or an unfocused desktop window: still on
    // screen. Hidden (tab hidden on the web, app in the background) is not.
    if (state != AppLifecycleState.inactive) {
      _appVisible = state == AppLifecycleState.resumed;
    }
    onVisible(_appVisible && _routeVisible);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
