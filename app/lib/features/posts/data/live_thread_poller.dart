import 'dart:async';

/// Adaptive, visibility-aware live poller for an open post thread (`ThreadScreen`).
///
/// Mirrors the zero-idle-cost polling schedule proven in `TimerThreadPoller`:
/// - **Hot** (0–40 s after open, reply sent, or FCM push): polls every **8 s**
/// - **Warm** (40–160 s): polls every **20 s**
/// - **Cool** (160–300 s): polls every **60 s**
/// - **Idle** (>= 5 min): stops completely (0 background RPCs).
///
/// Any foreground push ([onPush]) or local reply ([onReplyPosted]) resets the
/// idle clock to hot and triggers a single 1 s debounced silent refresh.
/// Calling [setVisible(false)] cancels all timers immediately.
class LiveThreadPoller {
  LiveThreadPoller({
    required Future<bool> Function() onPoll,
    DateTime Function()? clock,
    this.hotInterval = const Duration(seconds: 8),
    this.warmInterval = const Duration(seconds: 20),
    this.coolInterval = const Duration(seconds: 60),
    this.hotWindow = const Duration(seconds: 40),
    this.warmWindow = const Duration(seconds: 160),
    this.idleCutoff = const Duration(minutes: 5),
    this.pushDebounce = const Duration(seconds: 1),
  }) : _onPoll = onPoll,
       _clock = clock ?? DateTime.now;

  final Future<bool> Function() _onPoll;
  final DateTime Function() _clock;
  final Duration hotInterval;
  final Duration warmInterval;
  final Duration coolInterval;
  final Duration hotWindow;
  final Duration warmWindow;
  final Duration idleCutoff;
  final Duration pushDebounce;

  DateTime? _lastActivity;
  Timer? _pollTimer;
  Timer? _pushTimer;
  bool _visible = false;
  bool _inFlight = false;
  bool _disposed = false;

  /// Starts or pauses polling based on screen/app visibility.
  void setVisible(bool visible) {
    if (_disposed || _visible == visible) return;
    _visible = visible;
    if (!_visible) {
      _cancelTimers();
      return;
    }
    _lastActivity = _clock();
    _scheduleNext();
  }

  /// A foreground social push arrived: reset to hot and pull after [pushDebounce].
  void onPush() {
    if (_disposed || !_visible) return;
    _lastActivity = _clock();
    _pollTimer?.cancel();
    _pollTimer = null;
    _pushTimer?.cancel();
    _pushTimer = Timer(pushDebounce, () {
      _pushTimer = null;
      unawaited(_runPoll());
    });
  }

  /// The user posted a reply in this thread: keep polling hot for follow-up replies.
  void onReplyPosted() {
    if (_disposed || !_visible) return;
    _lastActivity = _clock();
    _scheduleNext();
  }

  void _scheduleNext() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_disposed || !_visible) return;
    final last = _lastActivity ?? _clock();
    final elapsed = _clock().difference(last);
    if (elapsed >= idleCutoff) return;
    final delay = elapsed < hotWindow
        ? hotInterval
        : elapsed < warmWindow
        ? warmInterval
        : coolInterval;
    _pollTimer = Timer(delay, () {
      _pollTimer = null;
      unawaited(_runPoll());
    });
  }

  Future<void> _runPoll() async {
    if (_disposed || !_visible || _inFlight) return;
    _inFlight = true;
    var hadActivity = false;
    try {
      hadActivity = await _onPoll();
    } on Object {
      // Silent: transient failures never disrupt reading a thread.
    } finally {
      _inFlight = false;
    }
    if (_disposed || !_visible) return;
    if (hadActivity) {
      _lastActivity = _clock();
    }
    _scheduleNext();
  }

  void _cancelTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _pushTimer?.cancel();
    _pushTimer = null;
  }

  void dispose() {
    _disposed = true;
    _visible = false;
    _cancelTimers();
  }
}
