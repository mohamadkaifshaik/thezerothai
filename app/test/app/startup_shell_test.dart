import 'dart:async';

import 'package:dzeroth/app/startup_shell.dart';
import 'package:dzeroth/app/app_config.dart';
import 'package:dzeroth/core/storage/cache_database_open.dart';
import 'package:dzeroth/core/widgets/states/splash_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const timeout = Duration(seconds: 1);
  const done = MaterialApp(home: Scaffold(body: Text('Ready')));

  testWidgets('short window at double scale retries only transient failures', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 240);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var attempts = 0;
    await tester.pumpWidget(
      StartupShell(
        start: (steps) async {
          await steps.run<void>(StartupStage.authentication, () async {
            if (++attempts == 1) throw StateError('secret endpoint');
            throw const AppConfigError('secret configuration');
          });
          return done;
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.textContaining('configured incorrectly'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'renders first, retries a failed initializer once and keeps the link',
    (tester) async {
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.defaultRouteNameTestValue = '/post/42';
      addTearDown(dispatcher.clearDefaultRouteNameTestValue);
      final events = <String>[];
      await tester.pumpWidget(
        StartupShell(
          onFirstFrame: () => events.add('frame'),
          start: (steps) async {
            await steps.run<void>(StartupStage.firebase, () {
              events.add('firebase');
              if (events.length == 2) throw StateError('sensitive details');
              return Future.value();
            });
            events.add('listeners');
            return MaterialApp(
              routes: {
                '/': (_) => const Text('Home'),
                '/post/42': (_) => const Text('Linked post'),
              },
            );
          },
        ),
      );
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(Navigator), findsNothing);
      await tester.pump();
      expect(events, ['frame', 'firebase']);
      expect(find.textContaining('sensitive'), findsNothing);
      expect(find.bySemanticsLabel('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(events, ['frame', 'firebase', 'firebase', 'listeners']);
      expect(find.text('Linked post'), findsOneWidget);
    },
  );

  testWidgets(
    'storage and telemetry have independent deadlines and one owner',
    (tester) async {
      final storage = Completer<void>();
      final consent = Completer<void>();
      final telemetry = Completer<void>();
      final events = <String>[];
      await tester.pumpWidget(
        StartupShell(
          timeout: timeout,
          storageTimeout: timeout,
          start: (steps) async {
            await steps.run(
              StartupStage.firebase,
              () async => events.add('firebase'),
            );
            await steps.run(StartupStage.storage, () {
              events.add('open');
              return storage.future;
            });
            await steps.run(StartupStage.consent, () {
              events.add('consent');
              return consent.future;
            });
            await steps.run(StartupStage.telemetry, () {
              events.add('telemetry');
              return telemetry.future;
            });
            events.add('listeners');
            return done;
          },
        ),
      );
      await tester.pump();
      await tester.pump(timeout);
      expect(find.textContaining('local storage'), findsOneWidget);
      storage.complete();
      await tester.pump();
      expect(events, ['firebase', 'open']);
      await tester.tap(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(events.last, 'consent');
      await tester.pump(const Duration(milliseconds: 800));
      consent.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Retry'), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('apply your privacy'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      telemetry.complete();
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);
      expect(events, ['firebase', 'open', 'consent', 'telemetry', 'listeners']);
    },
  );

  testWidgets(
    'storage waits for its whole fallback chain, not the shorter shell timeout',
    (tester) async {
      final opened = Completer<void>();
      var finished = false;
      await tester.pumpWidget(
        StartupShell(
          timeout: timeout,
          start: (steps) async {
            await steps.run<void>(StartupStage.storage, () => opened.future);
            finished = true;
            return done;
          },
        ),
      );
      await tester.pump();
      // Past the shell's timeout, inside the fallback chain: no error yet.
      await tester.pump(kCacheOpenTimeout + kInMemoryCacheOpenTimeout);
      expect(find.text('Retry'), findsNothing);
      opened.complete();
      await tester.pumpAndSettle();
      expect(finished, isTrue);
      expect(find.text('Ready'), findsOneWidget);
    },
  );

  testWidgets('a failure during the timeout prompt can still be retried', (
    tester,
  ) async {
    final first = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      StartupShell(
        timeout: timeout,
        start: (steps) async {
          await steps.run(StartupStage.firebase, () {
            calls++;
            return calls == 1 ? first.future : Future<void>.value();
          });
          return done;
        },
      ),
    );
    await tester.pump(timeout);
    first.completeError(StateError('offline'));
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets(
    'stalled open is bounded and a late completion cannot install listeners',
    (tester) async {
      final open = Completer<String>();
      String? discarded;
      var calls = 0;
      var wired = false;
      await tester.pumpWidget(
        StartupShell(
          timeout: timeout,
          storageTimeout: timeout,
          start: (steps) async {
            await steps.run(
              StartupStage.storage,
              () {
                calls++;
                return open.future;
              },
              discard: (value) async {
                discarded = value;
              },
            );
            wired = true;
            return done;
          },
        ),
      );
      await tester.pump(timeout);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(timeout);
      await tester.pump();
      expect(find.textContaining('Reopen'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      open.complete('database');
      await tester.pump();
      expect(calls, 1);
      expect(wired, isFalse);
      expect(discarded, 'database');
    },
  );
}
