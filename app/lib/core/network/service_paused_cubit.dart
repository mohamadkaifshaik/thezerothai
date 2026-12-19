import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;

/// Whether the API is reachable (the founder removes the public
/// invoker to pause, and Google's front end then answers HTTP 403).
enum ServicePauseStatus { running, paused, checking }

/// App-wide "the service is paused" flag. `ServicePausedInterceptor` calls
/// [markPaused]; the root shows `ServicePausedView` while it is not
/// [ServicePauseStatus.running]; Retry calls [recheck].
class ServicePausedCubit extends Cubit<ServicePauseStatus> {
  /// [probe] asks the API whether it is still paused (true) or answers again
  /// (false). Without a probe, recovery cannot be confirmed.
  ServicePausedCubit({Future<bool> Function()? probe})
    : _probe = probe,
      super(ServicePauseStatus.running);

  final Future<bool> Function()? _probe;

  int _refusals = 0;
  Future<void>? _inFlight;

  void markPaused() {
    if (isClosed) return;
    // A refusal during Retry invalidates its result without enabling a
    // second concurrent check or briefly exposing the underlying route.
    _refusals++;
    if (state == ServicePauseStatus.running) emit(ServicePauseStatus.paused);
  }

  /// All callers wait for the same check. A stale result leaves Retry
  /// available for a new check started after the most recent refusal.
  Future<void> recheck() {
    final pending = _inFlight;
    if (pending != null) return pending;
    final probe = _probe;
    if (isClosed || state != ServicePauseStatus.paused || probe == null) {
      return Future<void>.value();
    }
    final check = Completer<void>();
    _inFlight = check.future;
    check.complete(_check(probe));
    return check.future;
  }

  Future<void> _check(Future<bool> Function() probe) async {
    final start = _refusals;
    emit(ServicePauseStatus.checking);
    var stillPaused = true;
    try {
      stillPaused = await probe();
    } catch (_) {
      // A failed probe provides no evidence of recovery.
    } finally {
      _inFlight = null;
    }
    if (isClosed) return;
    emit(
      !stillPaused && start == _refusals
          ? ServicePauseStatus.running
          : ServicePauseStatus.paused,
    );
  }
}

/// The public health handler returns 200 when reachable. Authorization
/// failures, server errors and timeouts cannot confirm recovery.
Future<bool> probeServicePaused(
  http.Client client,
  String baseUrl, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  try {
    final response = await client
        .get(Uri.parse('$baseUrl/health'))
        .timeout(timeout);
    return response.statusCode != 200;
  } catch (_) {
    return true;
  }
}
