import 'dart:async';

import 'package:flutter/foundation.dart';

import 'analytics_event.dart';
import 'telemetry_adapters.dart';
import 'telemetry_inputs.dart';
import 'telemetry_interfaces.dart';

enum DeviceCleanupStage { reports, analytics, flags, lastAccount }

enum DeviceCleanupOutcome { succeeded, recovered, failed, skipped }

/// The one place that decides whether crash reports and usage statistics are
/// collected.
///
/// Collecting a kind is on only when ALL of these hold:
/// 1. the platform is supported (Android),
/// 2. a uid is signed in,
/// 3. that kind's flag is in `GetMe.enabled_features`, and
/// 4. consent is stored "on" for that uid and kind.
///
/// The decision is a synchronous in-memory value ([crashCollecting],
/// [usageCollecting]); [recordError] and the other entry points read it before
/// touching an adapter, so nothing is reported while it is off. Every adapter
/// call (each "off" included, with `deleteUnsentReports`) runs on one queue, in
/// the order it was decided. Flags belong to the signed-in account: any uid
/// change drops them until that account's next `GetMe`, so an A to B switch is
/// off at once.
///
/// Apply at bootstrap right after `Firebase.initializeApp`
/// ([applyAtBootstrap]), then call [onAuthChanged] and [onEnabledFeatures]
/// (every `GetMe`); consent changes arrive through the consent source. 0 RPCs.
class TelemetryController {
  TelemetryController({
    required TelemetryAdapters adapters,
    required bool platformSupported,
    TelemetryConsentSource consent = const NoTelemetryConsent(),
    TelemetryFlagMemory? memory,
    TelemetryLastUidStore? lastUid,
    void Function(String message)? debugLog,
    bool transientStorage = false,
  }) : _crash = adapters.crash,
       _analytics = adapters.analytics,
       _platformSupported = platformSupported,
       _consent = consent,
       _memory = memory ?? InMemoryTelemetryFlagMemory(),
       _lastUid = lastUid ?? InMemoryTelemetryLastUidStore(),
       _debugLog = debugLog ?? _defaultDebugLog,
       _transientStorage = transientStorage {
    _consentSub = _consent.changes.listen((_) => _decide());
  }

  /// True when this launch runs on an in-memory cache because the one on disk
  /// failed: stored consent, flags and the last uid are absent, not "no".
  /// Collection still starts off (fail closed), but nothing irreversible is
  /// done on that absence: the "off" decision keeps the SDK's unsent reports,
  /// and a missing last-uid record does not reset the analytics ID. The
  /// deletion before "on" (L-1) and a reset for a recorded other account
  /// still run.
  final bool _transientStorage;

  /// One report held until crash collecting first turns on this session
  /// ([recordWhenCollecting]); null once sent or when there is none.
  ({Object error, StackTrace stack})? _held;
  bool _heldUsed = false;

  final CrashReporter _crash;
  final UsageAnalytics _analytics;
  final bool _platformSupported;
  final TelemetryConsentSource _consent;
  final TelemetryFlagMemory _memory;
  final TelemetryLastUidStore _lastUid;
  final void Function(String message) _debugLog;
  late final StreamSubscription<void> _consentSub;

  String? _uid;
  int _session = 0;
  TelemetryFlags _flags = TelemetryFlags.off;

  // What the adapters were last told; null until the first (bootstrap) apply,
  // so that apply always reaches the SDK.
  bool? _appliedCrash;
  bool? _appliedUsage;

  // Every adapter call runs after the previous one.
  Future<void> _queue = Future<void>.value();

  bool get crashCollecting =>
      _platformSupported &&
      _uid != null &&
      _flags.crash &&
      _consent.crashConsented(_uid!);

  bool get usageCollecting =>
      _platformSupported &&
      _uid != null &&
      _flags.analytics &&
      _consent.usageConsented(_uid!);

  /// Applies the stored decision of the account the auth SDK restored (null
  /// when nobody is signed in) and always reaches the SDKs, because their
  /// native state persists across launches. Call right after
  /// `Firebase.initializeApp`, before the first frame. Stored flags that
  /// cannot be read (a broken cache database) count as off until the next
  /// `GetMe`; start-up never fails here.
  Future<void> applyAtBootstrap(String? restoredUid) async {
    _session++;
    _uid = restoredUid;
    TelemetryFlags? stored;
    if (restoredUid != null) {
      try {
        stored = await _memory.read(restoredUid);
      } catch (_) {
        // Fail closed: off, like a uid with no record.
      }
    }
    _flags = stored ?? TelemetryFlags.off;
    // The reset goes first here: stored flags and consent can switch usage
    // on right away, and the SDK's own automatic events must not run under
    // the previous account's ID.
    if (restoredUid != null) _noteSignIn(restoredUid);
    _decide(force: true);
    await _queue;
  }

  /// The signed-in uid changed (null is a sign-out). A different uid drops the
  /// previous account's flags until its own `GetMe`.
  void onAuthChanged(String? uid) {
    if (uid == _uid) return;
    _session++;
    _uid = uid;
    _flags = TelemetryFlags.off;
    _decide();
    if (uid != null) _noteSignIn(uid);
  }

  /// A fresh `GetMe` of the current account.
  void onEnabledFeatures(Set<String> enabledFeatures) {
    _flags = TelemetryFlags.fromFeatures(enabledFeatures);
    final uid = _uid;
    if (uid != null) {
      final flags = _flags;
      unawaited(_enqueue(() => _memory.write(uid, flags)));
    }
    _decide();
  }

  /// Reports through the crash adapter, only while collecting. Completes when
  /// the adapter has it (immediately when dropped).
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    bool fatal = false,
  }) {
    if (!crashCollecting) return Future<void>.value();
    return _enqueue(() => _crash.record(error, stack, fatal: fatal));
  }

  /// Like [recordError], but a report that comes while not collecting is held
  /// in memory and sent once, the first time crash collecting turns on this
  /// session (after the "on" call). Never collecting: it is dropped with the
  /// process. One report per session: later calls are ignored. Same payload
  /// rules as every report (the crash adapter sends the type only).
  void recordWhenCollecting(Object error, StackTrace stack) {
    if (_heldUsed) return;
    _heldUsed = true;
    if (crashCollecting) {
      unawaited(recordError(error, stack));
    } else {
      _held = (error: error, stack: stack);
    }
  }

  /// [FlutterErrorDetails] carry a `context` and an information collector that
  /// can hold text; only the exception and stack are forwarded.
  Future<void> recordFlutterError(FlutterErrorDetails details) =>
      recordError(details.exception, details.stack ?? StackTrace.empty);

  /// Usage statistics, only while collecting.
  Future<void> logEvent(AnalyticsEvent event) {
    if (!usageCollecting) return Future<void>.value();
    return _enqueue(() => _analytics.log(event));
  }

  Future<void> logScreen(String name) {
    if (!usageCollecting) return Future<void>.value();
    return _enqueue(() => _analytics.screen(name));
  }

  /// F11 /: reset the device's analytics id. Allowed while off, because
  /// deletion and account switches happen then too.
  Future<void> resetDevice() => _enqueue(_analytics.resetDevice);

  /// In-app deletion of [uid] (the consent keys go through the consent
  /// store): drop the reports not yet sent, reset the analytics ID and forget
  /// the uid's flags and last-uid record. Allowed while off.
  Future<Map<DeviceCleanupStage, DeviceCleanupOutcome>> forgetDevice(
    String uid,
  ) async {
    final session = _session;
    final stages = <DeviceCleanupStage, Future<void> Function()>{
      DeviceCleanupStage.reports: _crash.deleteUnsentReports,
      DeviceCleanupStage.analytics: _analytics.resetDevice,
      DeviceCleanupStage.flags: () => _memory.forget(uid),
      DeviceCleanupStage.lastAccount: () => _lastUid.forget(uid),
    };
    final results = <DeviceCleanupStage, DeviceCleanupOutcome>{};
    // One queue entry keeps a new account's adapter writes behind cleanup.
    await _enqueue(() async {
      for (final retry in [false, true]) {
        for (final entry in stages.entries) {
          final stage = entry.key;
          if (retry && results[stage] != DeviceCleanupOutcome.failed) continue;
          if (_session != session || (_uid != null && _uid != uid)) {
            results[stage] ??= DeviceCleanupOutcome.skipped;
            continue;
          }
          try {
            await entry.value();
            results[stage] = retry
                ? DeviceCleanupOutcome.recovered
                : DeviceCleanupOutcome.succeeded;
          } catch (_) {
            // Never retain or report adapter exceptions containing account data.
            results[stage] = DeviceCleanupOutcome.failed;
          }
        }
      }
    });
    return Map.unmodifiable(results);
  }

  Future<void> dispose() {
    _session++;
    return _consentSub.cancel();
  }

  /// F11: a different account than the last one on this device gets a fresh
  /// analytics ID. Queued right after the "off" decision of the switch and ahead
  /// of anything the new uid can log (its flags are off until its own `GetMe`),
  /// so the reset runs before that account's first event. No record yet (F12)
  /// or an unreadable one counts as a different account and resets; the
  /// same uid again resets nothing.
  void _noteSignIn(String uid) {
    unawaited(
      _enqueue(() async {
        String? last;
        var readFailed = false;
        try {
          last = await _lastUid.read();
        } catch (_) {
          readFailed = true; // fail closed: reset below
        }
        // On transient storage an absent or unreadable record says nothing
        // about the last account, so the ID is kept; a recorded other uid
        // (a switch within this session) still resets.
        final unknown = readFailed || last == null;
        final differs = unknown ? !_transientStorage : last != uid;
        if (differs) {
          try {
            await _analytics.resetDevice();
          } catch (_) {
            // Never breaks sign-in; the uid is recorded below anyway.
          }
        }
        if (differs || unknown) {
          try {
            await _lastUid.write(uid);
          } catch (_) {
            // The next sign-in finds no record and resets again.
          }
        }
      }),
    );
  }

  void _decide({bool force = false}) {
    final crash = crashCollecting;
    final usage = usageCollecting;
    if (force || crash != _appliedCrash) {
      _appliedCrash = crash;
      _debugLog('telemetry: crash reports ${crash ? 'on' : 'off'}');
      // Step 1 (L-1): reports from before consent never
      // upload. A no-op once native collection is on, so safe in every state.
      if (crash) unawaited(_enqueue(_crash.deleteUnsentReports));
      unawaited(_enqueue(() => _crash.setCollecting(crash)));
      if (!crash && !_transientStorage) {
        unawaited(_enqueue(_crash.deleteUnsentReports));
      }
      final held = _held;
      if (crash && held != null) {
        _held = null;
        unawaited(_enqueue(() => _crash.record(held.error, held.stack)));
      }
    }
    if (force || usage != _appliedUsage) {
      _appliedUsage = usage;
      _debugLog('telemetry: usage statistics ${usage ? 'on' : 'off'}');
      unawaited(_enqueue(() => _analytics.setCollecting(usage)));
    }
  }

  Future<void> _enqueue(Future<void> Function() call) {
    final next = _queue.then((_) => call()).catchError((Object _) {
      // A failing SDK call must never break the app or loop back into the
      // error hooks; the next decision applies again.
    });
    _queue = next;
    return next;
  }

  static void _defaultDebugLog(String message) {
    if (kDebugMode) debugPrint(message);
  }
}
