import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/account/domain/password_change_session_end.dart';
import 'package:flutter_test/flutter_test.dart';

/// Auth audit P1-1: a password change ends the other sessions on the server,
/// and a call that could not go out is retried at the next start-up.
void main() {
  late Map<String, String> settings;
  late DateTime now;
  late int calls;
  late Object? failWith;
  late List<Object> reported;

  PasswordChangeSessionEnd ender() => PasswordChangeSessionEnd(
    endOtherSessions: () async {
      calls++;
      final error = failWith;
      if (error != null) throw error;
    },
    readSetting: (k) async => settings[k],
    writeSetting: (k, v) async => settings[k] = v,
    deleteSetting: (k) async => settings.remove(k),
    clock: () => now,
    onUnexpectedError: (e, _) => reported.add(e),
  );

  setUp(() {
    settings = {};
    now = DateTime.now().toUtc();
    calls = 0;
    failWith = null;
    reported = [];
  });

  test('the record key never contains the uid', () {
    final key = PasswordChangeSessionEnd.keyFor('uid-123');
    expect(key, startsWith(PasswordChangeSessionEnd.kKeyPrefix));
    expect(key, isNot(contains('uid-123')));
    expect(key, isNot(startsWith('account:')));
    expect(PasswordChangeSessionEnd.keyFor('uid-124'), isNot(key));
  });

  test('a change that reaches the server leaves no record', () async {
    await ender().afterPasswordChange('u1');
    expect(calls, 1);
    expect(settings, isEmpty);
  });

  test(
    'offline: the record stays and the next start-up sends it once',
    () async {
      failWith = const NetworkException('offline');
      final e = ender();
      await e.afterPasswordChange('u1');
      expect(calls, 1);
      expect(settings, hasLength(1));

      failWith = null;
      now = now.add(const Duration(minutes: 2));
      await ender().retryPending('u1');
      expect(calls, 2);
      expect(settings, isEmpty);

      await ender().retryPending('u1');
      expect(calls, 2, reason: 'nothing left to send');
    },
  );

  test('another account never sends the record', () async {
    failWith = const NetworkException('offline');
    await ender().afterPasswordChange('u1');
    failWith = null;
    await ender().retryPending('u2');
    expect(calls, 1);
    expect(settings, hasLength(1));
  });

  test('a record older than the window is dropped unsent', () async {
    failWith = const NetworkException('offline');
    await ender().afterPasswordChange('u1');
    failWith = null;
    now = now.add(
      PasswordChangeSessionEnd.kRetryWindow + const Duration(seconds: 1),
    );
    await ender().retryPending('u1');
    expect(calls, 1);
    expect(settings, isEmpty);
  });

  for (final error in <AppException>[
    const ReauthRequiredException('stale'),
    const FeatureDisabledException('off'),
    const UnauthenticatedException('gone'),
    const SessionEndedException(),
  ]) {
    test('a final answer (${error.runtimeType}) drops the record', () async {
      failWith = error;
      await ender().afterPasswordChange('u1');
      expect(settings, isEmpty);
      expect(reported, isEmpty);
    });
  }

  test('an unexpected error is reported, kept, and never thrown', () async {
    failWith = StateError('boom');
    await expectLater(ender().afterPasswordChange('u1'), completes);
    expect(reported, hasLength(1));
    expect(settings, hasLength(1));
  });

  test('a corrupt record is dropped', () async {
    settings[PasswordChangeSessionEnd.keyFor('u1')] = 'not json';
    await ender().retryPending('u1');
    expect(calls, 0);
    expect(settings, isEmpty);
  });

  test('a start-up retry and the change never send at once', () async {
    final e = ender();
    failWith = const NetworkException('offline');
    await e.afterPasswordChange('u1');
    failWith = null;
    await Future.wait([e.retryPending('u1'), e.retryPending('u1')]);
    expect(calls, 2);
  });
}
