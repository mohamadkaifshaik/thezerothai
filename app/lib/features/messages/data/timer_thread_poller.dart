import 'dart:async';

import '../../../core/network/app_exception.dart';
import '../../../core/network/rate_limit_hold.dart';
import '../domain/thread_poller.dart';

/// Poll cadence of an open thread.
///
/// With push coverage: 30 s while hot (within 2 min), 45 s while warm, stops at 5 min.
/// Without push coverage (adaptive burst fallback):
/// - 0–30 s after input or a new message: 4 s (active back-and-forth)
/// - 30–90 s: 10 s
/// - 90–180 s: 30 s
/// - 180–300 s: 60 s
/// - >= 300 s (5 min): stops.
const Duration kThreadBurstInterval = Duration(seconds: 4);
const Duration kThreadBurstWindow = Duration(seconds: 30);
const Duration kThreadCoolInterval = Duration(seconds: 10);
const Duration kThreadCoolWindow = Duration(seconds: 90);
const Duration kThreadWarmFallbackInterval = Duration(seconds: 30);
const Duration kThreadWarmFallbackWindow = Duration(seconds: 180);
const Duration kThreadIdleTailInterval = Duration(seconds: 60);
const Duration kThreadHotInterval = kThreadBurstInterval;
const Duration kThreadHotIntervalWithPush = Duration(seconds: 30);
const Duration kThreadWarmInterval = Duration(seconds: 45);
const Duration kThreadHotWindow = Duration(minutes: 2);
const Duration kThreadIdleStop = Duration(minutes: 5);

/// [ThreadPoller] on a [Timer]. Pure Dart: time comes from [monotonic] (the
/// same shape as `RateLimitHold`'s clock) and visibility is an input.
///
/// - Hot (input or a new message within 2 min): every 15 s, or 30 s when
///   [pushRegistered] / [pushCoverage] (Android with push that reaches this
///   thread; the caller decides, the poller does not detect the platform). Warm: every 45 s. Idle for 5 min: stops.
/// - Hidden: no timers, no pulls. Visible again: one immediate pull.
/// - While the [RateLimitHold] is set nothing is pulled; the next
///   attempt waits for the hold to clear.
/// - One pull at a time. A push or resume during a pull is coalesced into a
///   single follow-up pull; a timer tick during a pull is dropped.
class TimerThreadPoller implements ThreadPoller {
  TimerThreadPoller({
    required Future<PollResult> Function() pull,
    required RateLimitHold rateLimitHold,
    Duration Function()? monotonic,
    this.pushRegistered = false,
    this.pushCoverage,
    bool visible = true,
    void Function(Object error, StackTrace stack)? onError,
  }) : _pull = pull,
       _hold = rateLimitHold,
       _elapsed = monotonic ?? _stopwatchClock(),
       _onError = onError,
       _visible = visible;

  final Future<PollResult> Function() _pull;
  final RateLimitHold _hold;
  final Duration Function() _elapsed;
  final void Function(Object error, StackTrace stack)? _onError;

  /// Push is registered: the hot interval is 30 s instead of 15 s.
  final bool pushRegistered;

  /// Asked on every schedule, and overrides [pushRegistered] when set: true
  /// while a push can reach this thread (not when it is muted, a
  /// request, or the flag is off), so the interval follows the thread.
  final bool Function()? pushCoverage;

  bool _visible;
  bool _started = false;
  bool _stoppedIdle = false;
  bool _disposed = false;
  bool _inFlight = false;
  bool _followUp = false;
  Duration _lastActivity = Duration.zero;
  Timer? _timer;
  Duration? _due;

  @override
  bool get isRunning => _started && !_stoppedIdle && !_disposed;

  bool get _hasPushCoverage => pushCoverage?.call() ?? pushRegistered;

  Duration _nextDelay() {
    final idle = _elapsed() - _lastActivity;
    if (_hasPushCoverage) {
      return idle < kThreadHotWindow
          ? kThreadHotIntervalWithPush
          : kThreadWarmInterval;
    }
    if (idle < kThreadBurstWindow) return kThreadBurstInterval;
    if (idle < kThreadCoolWindow) return kThreadCoolInterval;
    if (idle < kThreadWarmFallbackWindow) return kThreadWarmFallbackInterval;
    return kThreadIdleTailInterval;
  }

  @override
  void start() {
    if (_disposed) return;
    _started = true;
    _stoppedIdle = false;
    _lastActivity = _elapsed();
    _schedule();
  }

  @override
  void stop() {
    _started = false;
    _stoppedIdle = false;
    _followUp = false;
    _cancelTimer();
  }

  @override
  void noteInput() {
    if (_disposed || !_started) return;
    _lastActivity = _elapsed();
    if (_stoppedIdle) {
      _stoppedIdle = false;
      _schedule();
      return;
    }
    // Shorten a pending slower wait; never push a due poll later.
    final due = _due;
    if (due != null && due > _elapsed() + _nextDelay()) _schedule();
  }

  @override
  void setVisible(bool visible) {
    if (_disposed || visible == _visible) return;
    _visible = visible;
    if (!visible) {
      _followUp = false;
      _cancelTimer();
      return;
    }
    _trigger();
  }

  @override
  void onPush() {
    if (_disposed || !_started || !_visible) return;
    _trigger();
  }

  @override
  void dispose() {
    _disposed = true;
    _started = false;
    _followUp = false;
    _cancelTimer();
  }

  // Immediate pull for a push or a resume.
  void _trigger() {
    if (!_started) return;
    if (_inFlight) {
      _followUp = true;
      return;
    }
    if (_holdLeft() != null) {
      // Keep an armed timer: it already waits for the hold.
      if (_timer == null) _schedule();
      return;
    }
    unawaited(_poll());
  }

  Duration? _holdLeft() => _hold.check()?.retryAfter;

  void _schedule() {
    _cancelTimer();
    if (_disposed || !_started || !_visible || _stoppedIdle || _inFlight) {
      return;
    }
    var delay = _nextDelay();
    final held = _holdLeft();
    if (held != null && held > delay) delay = held;
    _due = _elapsed() + delay;
    _timer = Timer(delay, _onTick);
  }

  void _onTick() {
    _timer = null;
    _due = null;
    if (_disposed || !_started || !_visible) return;
    if (_elapsed() - _lastActivity >= kThreadIdleStop) {
      _stoppedIdle = true;
      return;
    }
    if (_inFlight) return;
    if (_holdLeft() != null) {
      _schedule();
      return;
    }
    unawaited(_poll());
  }

  Future<void> _poll() async {
    _inFlight = true;
    try {
      final result = await _pull();
      if (result.newMessages) {
        _lastActivity = _elapsed();
        _stoppedIdle = false;
      }
    } on RateLimitedException catch (error) {
      _hold.record(error);
    } catch (error, stack) {
      _onError?.call(error, stack);
    } finally {
      _inFlight = false;
    }
    if (_disposed || !_started || !_visible) return;
    if (_followUp) {
      _followUp = false;
      _trigger();
      if (_inFlight) return;
    }
    _schedule();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
    _due = null;
  }
}

Duration Function() _stopwatchClock() {
  final stopwatch = Stopwatch()..start();
  return () => stopwatch.elapsed;
}
