import 'dart:async';
import 'dart:ui' show Size;

import 'package:dzeroth/app/restored_session.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements AuthRepository {}

const _user = AppUser(
  uid: 'uid-1',
  email: 'a@example.com',
  emailVerified: true,
  isPasswordProvider: true,
);

void main() {
  late _MockAuth auth;
  setUp(() => auth = _MockAuth());

  test('the first real auth event is definitive, a user or nobody', () async {
    for (final user in [_user, null]) {
      when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(user));
      final uid = await readRestoredSession(
        auth,
        onWaiting: (_) => fail('unexpected retry'),
      );
      expect(uid, user?.uid);
    }
  });

  test('a slow restore waits for the SDK before releasing the cache', () {
    fakeAsync((async) {
      // Keep cancellation in the fake clock's zone too.
      final events = StreamController<AppUser?>(onCancel: () async {});
      final next = StreamController<AppUser?>(onCancel: () async {});
      var calls = 0;
      void Function()? retryLookup;
      when(() => auth.authStateChanges())
          .thenAnswer((_) => ++calls == 1 ? events.stream : next.stream);
      when(() => auth.currentUser).thenReturn(null);
      var settled = false;
      final prompts = <bool>[];
      readRestoredSession(
        auth,
        onWaiting: (retry) {
          retryLookup = retry;
          prompts.add(retry != null);
        },
      ).then((uid) {
        expect(uid, _user.uid);
        settled = true;
      });
      async.elapse(kRestoredSessionTimeout + const Duration(seconds: 1));
      expect(settled, isFalse);
      expect(prompts, [true]);
      expect(events.hasListener, isFalse);
      events.add(null);
      retryLookup!();
      async.flushMicrotasks();
      expect(next.hasListener, isTrue);
      next.add(_user);
      async.flushMicrotasks();
      expect(settled, isTrue);
      expect(prompts, [true, false]);
      expect(next.hasListener, isFalse);
      expect(events.hasListener, isFalse);
    });
  });

  testWidgets(
    'retry stays reachable in a short window and disables while checking',
    (tester) async {
      tester.view.physicalSize = const Size(600, 300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var retries = 0;
      await tester.pumpWidget(SessionRestoreApp(retry: () => retries++));
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
      await tester.pumpWidget(const SessionRestoreApp(retry: null));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Checking your session…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final failure in ['error', 'empty', 'slow', 'throw']) {
    test('retry after $failure replaces only the failed lookup', () async {
      final first = StreamController<AppUser?>();
      final second = StreamController<AppUser?>();
      addTearDown(second.close);
      var attempts = 0;
      when(() => auth.authStateChanges()).thenAnswer((_) {
        if (++attempts > 1) return second.stream;
        if (failure == 'throw') throw StateError('SDK unavailable');
        return first.stream;
      });
      when(() => auth.currentUser).thenReturn(_user);
      final prompt = Completer<void Function()>();
      final checking = Completer<void>();
      final result = readRestoredSession(
        auth,
        timeout: failure == 'slow' ? Duration.zero : kRestoredSessionTimeout,
        onWaiting: (retry) {
          if (retry == null) {
            checking.complete();
          } else {
            prompt.complete(retry);
          }
        },
      );
      if (failure == 'error') first.addError(StateError('SDK unavailable'));
      if (failure == 'empty') await first.close();
      final retry = await prompt.future;
      expect(first.hasListener, isFalse);
      retry();
      retry();
      await checking.future;
      expect(first.hasListener, isFalse);
      if (!first.isClosed && failure != 'throw') await first.close();
      second.add(null);
      expect(await result, isNull);
      expect(second.hasListener, isFalse);
      expect(attempts, 2);
      verifyNever(() => auth.currentUser);
    });
  }
}
