/// Off the web there is no tab to close: does nothing.
class UnloadGuard {
  /// Whether the guard is on.
  bool get active => false;

  /// Turns the guard on or off.
  set active(bool value) {}

  /// Removes the guard for good.
  void dispose() {}
}
