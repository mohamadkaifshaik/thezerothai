import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/auth/data/auth_repository.dart';
import '../shared/widgets/primitives/buttons/app_pill_button.dart';

/// How long to wait before offering a retry, never a sign-out deadline.
const Duration kRestoredSessionTimeout = Duration(seconds: 5);

/// Only an SDK event can authorize a cache claim. In particular, currentUser
/// can still be null while the web SDK is loading a persisted account.
///
/// Each lookup releases its subscription before Retry becomes available.
/// Retry starts another lookup without repeating Firebase initialization.
/// [onWaiting] receives null to disable Retry once startup resumes.
Future<String?> readRestoredSession(
  AuthRepository authRepository, {
  required void Function(void Function()? retry) onWaiting,
  Duration timeout = kRestoredSessionTimeout,
}) async {
  while (true) {
    try {
      final events = StreamIterator(authRepository.authStateChanges());
      try {
        if (await events.moveNext().timeout(timeout)) {
          return events.current?.uid;
        }
      } finally {
        await events.cancel();
      }
    } catch (_) {
      // Timeout, subscription and cancellation failures cannot confirm sign-out.
    }
    final retry = Completer<void>();
    onWaiting(() {
      if (!retry.isCompleted) retry.complete();
    });
    await retry.future;
    onWaiting(null);
  }
}

/// No Navigator here: leave the initial deep link for the real router.
class SessionRestoreApp extends StatelessWidget {
  const SessionRestoreApp({super.key, required this.retry});

  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: appLightTheme,
    darkTheme: appDarkTheme,
    builder: (context, _) => Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    retry == null ? 'Checking your session…' : 'We couldn’t confirm your session yet. Try again to continue.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppPillButton(
                    label: 'Retry',
                    onPressed: retry,
                    busy: retry == null,
                    busySemanticsLabel: 'Checking your session',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
