import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/storage/cache_database_open.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/states/splash_screen.dart';
import '../core/widgets/states/service_paused_view.dart';
import '../shared/widgets/primitives/buttons/app_pill_button.dart';
import 'app_config.dart';

enum StartupStage {
  emulator('prepare local sign-in'),
  firebase('connect to sign-in'),
  authentication('set up sign-in'),
  storage('open local storage'),
  consent('read your privacy settings'),
  telemetry('apply your privacy settings');

  const StartupStage(this.action);
  final String action;
}

/// One sequential bootstrap. A retry never replays earlier stages or wiring.
class StartupSteps {
  StartupSteps._(this._update, this._timeout, this._storageTimeout);

  final void Function(String? message, VoidCallback? retry) _update;
  final Duration _timeout;
  final Duration _storageTimeout;
  bool _disposed = false;
  Completer<void>? _retry;

  // Restore owns its subscription and its shorter, non-destructive deadline.
  void sessionWaiting(VoidCallback? retry) {
    if (_disposed) return;
    _update(
      retry == null
          ? null
          : 'We couldn’t confirm your session yet. Try again to continue.',
      retry,
    );
  }

  Future<T> run<T>(
    StartupStage stage,
    Future<T> Function() start, {
    Future<void> Function(T)? discard,
  }) async {
    Future<T>? pending;
    try {
      for (var attempt = 0; ; attempt++) {
        if (_disposed) throw StateError('Startup closed');
        try {
          // An SDK call or cache claim can outlive its deadline. Rejoin it
          // on retry unless it failed, even if it failed during the prompt.
          pending ??= Future<T>.sync(start).onError<Object>((error, stack) {
            pending = null;
            Error.throwWithStackTrace(error, stack);
          });
          final value = await pending!.timeout(_timeoutOf(stage));
          if (_disposed) throw StateError('Startup closed');
          return value;
        } on AppConfigError {
          rethrow;
        } catch (_) {
          if (_disposed || attempt == 1) rethrow;
          final retry = _retry = Completer<void>();
          _update('We couldn’t ${stage.action}. Try again to continue.', () {
            if (!retry.isCompleted) retry.complete();
          });
          await retry.future;
          _retry = null;
          if (!_disposed) _update(null, null);
        }
      }
    } catch (_) {
      // A late result after the last deadline has no application owner.
      if (discard != null) {
        unawaited(pending?.then(discard).catchError((Object _) {}));
      }
      rethrow;
    }
  }

  /// The storage stage has its own deadline (audit M6): with the shell's
  /// 10 s it timed out exactly when the cache fallback chain (6 s on disk,
  /// then 4 s in memory) was about to answer, so a stalled web worker showed
  /// an error instead of starting on the session cache.
  Duration _timeoutOf(StartupStage stage) =>
      stage == StartupStage.storage ? _storageTimeout : _timeout;

  void _dispose() {
    _disposed = true;
    final retry = _retry;
    if (retry != null && !retry.isCompleted) retry.complete();
  }
}

/// No Navigator or Router until startup succeeds. The initial platform
/// location belongs to the real router, including after a retry.
class StartupShell extends StatefulWidget {
  const StartupShell({
    super.key,
    required this.start,
    this.timeout = const Duration(seconds: 10),
    this.storageTimeout,
    this.onFirstFrame,
  });

  final Future<Widget> Function(StartupSteps) start;
  final Duration timeout;

  /// The storage stage's deadline; null means [kStorageStageTimeout], the
  /// whole cache fallback chain plus a margin.
  final Duration? storageTimeout;
  final VoidCallback? onFirstFrame;

  @override
  State<StartupShell> createState() => _StartupShellState();
}

class _StartupShellState extends State<StartupShell> {
  late final _steps = StartupSteps._(
    _update,
    widget.timeout,
    widget.storageTimeout ?? kStorageStageTimeout,
  );
  Widget? _app;
  String? _message;
  VoidCallback? _retry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onFirstFrame?.call();
      unawaited(_start());
    });
  }

  Future<void> _start() async {
    try {
      final app = await widget.start(_steps);
      if (mounted) setState(() => _app = app);
    } on AppConfigError {
      if (!mounted) return;
      _update(
        'This version of DZEROTH is configured incorrectly. Update the app or contact support.',
        null,
      );
    } catch (_) {
      // Replaying partial application wiring could duplicate listeners.
      if (!mounted) return;
      _update(
        'We couldn’t start DZEROTH. Reopen the app or reload this page to try again.',
        null,
      );
    }
  }

  void _update(String? message, VoidCallback? retry) {
    setState(() {
      _message = message;
      _retry = retry;
    });
  }

  @override
  void dispose() {
    _steps._dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    if (_app != null) return _app!;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appLightTheme,
      darkTheme: appDarkTheme,
      builder: (context, _) => message == null
          ? Semantics(
              liveRegion: true,
              label: 'Starting DZEROTH',
              child: const SplashScreen(),
            )
          : Scaffold(
              body: StatusViewport(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(message, textAlign: TextAlign.center),
                      if (_retry != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppPillButton(
                          label: 'Retry',
                          autofocus: true,
                          onPressed: _retry,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
