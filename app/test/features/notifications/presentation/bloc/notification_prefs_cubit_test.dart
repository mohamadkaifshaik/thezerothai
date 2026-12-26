import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/domain/notification_prefs.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/notification_prefs_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

class _MockRepo extends Mock implements NotificationsRepository {}

class _SeqUuid extends Fake implements Uuid {
  int n = 0;

  @override
  String v4({V4Options? config, Map<String, dynamic>? options}) =>
      'key-${n++}-0123456789abcdef';
}

const _server = NotificationPushPrefs(
  plans: true,
  mentionsReplies: false,
  likesReposts: true,
  followers: true,
  messages: false,
);

void main() {
  late _MockRepo repo;
  late int disabledCalls;

  setUpAll(() => registerFallbackValue(_server));

  setUp(() {
    repo = _MockRepo();
    disabledCalls = 0;
  });

  NotificationPrefsCubit build() => NotificationPrefsCubit(
    repository: repo,
    uid: 'uid-a',
    onFeatureDisabled: () => disabledCalls++,
    uuid: _SeqUuid(),
  );

  group('load', () {
    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'shows the server values',
      setUp: () =>
          when(() => repo.getPushPrefs()).thenAnswer((_) async => _server),
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const NotificationPrefsState(),
        const NotificationPrefsState(
          status: NotificationPrefsStatus.ready,
          prefs: _server,
        ),
      ],
    );

    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'a failure is the error state, then Retry loads again',
      setUp: () {
        var calls = 0;
        when(() => repo.getPushPrefs()).thenAnswer((_) async {
          if (calls++ == 0) throw const NetworkException('offline');
          return _server;
        });
      },
      build: build,
      act: (cubit) async {
        await cubit.load();
        await cubit.load();
      },
      expect: () => [
        const NotificationPrefsState(),
        isA<NotificationPrefsState>()
            .having((s) => s.status, 'status', NotificationPrefsStatus.failed)
            .having((s) => s.loadError, 'error', isA<NetworkException>())
            .having((s) => s.prefs, 'prefs', isNull),
        isA<NotificationPrefsState>().having(
          (s) => s.status,
          'status',
          NotificationPrefsStatus.loading,
        ),
        const NotificationPrefsState(
          status: NotificationPrefsStatus.ready,
          prefs: _server,
        ),
      ],
    );

    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'FEATURE_DISABLED is "not available" and asks for the flags',
      setUp: () =>
          when(() => repo.getPushPrefs())
              .thenThrow(const FeatureDisabledException('off')),
      build: build,
      act: (cubit) => cubit.load(),
      skip: 1,
      expect: () => [
        const NotificationPrefsState(
          status: NotificationPrefsStatus.unavailable,
        ),
      ],
      verify: (_) => expect(disabledCalls, 1),
    );
  });

  group('setGroup', () {
    test(
      'before the load answered nothing is sent (no save from defaults)',
      () async {
        final cubit = build();
        await cubit.setGroup(NotificationPrefsGroup.postsPeople, on: false);
        verifyNever(
          () => repo.updatePushPrefs(
            idempotencyKey: any(named: 'idempotencyKey'),
            prefs: any(named: 'prefs'),
          ),
        );
        await cubit.close();
      },
    );

    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'sends every group from the server values with one changed',
      setUp: () =>
          when(
            () => repo.updatePushPrefs(
              idempotencyKey: any(named: 'idempotencyKey'),
              prefs: any(named: 'prefs'),
            ),
          ).thenAnswer(
            (i) async => i.namedArguments[#prefs] as NotificationPushPrefs,
          ),
      build: build,
      seed: () => const NotificationPrefsState(
        status: NotificationPrefsStatus.ready,
        prefs: _server,
      ),
      act: (cubit) =>
          cubit.setGroup(NotificationPrefsGroup.postsPeople, on: false),
      expect: () => [
        // Saving: the switch still shows the server's ON.
        const NotificationPrefsState(
          status: NotificationPrefsStatus.ready,
          prefs: _server,
          saving: NotificationPrefsGroup.postsPeople,
        ),
        NotificationPrefsState(
          status: NotificationPrefsStatus.ready,
          prefs: _server.withGroup(NotificationPrefsGroup.postsPeople, false),
        ),
      ],
      verify: (_) {
        verify(
          () => repo.updatePushPrefs(
            idempotencyKey: 'key-0-0123456789abcdef',
            prefs: const NotificationPushPrefs(
              plans: true,
              mentionsReplies: false,
              likesReposts: false,
              followers: false,
              messages: false,
              communities: false,
            ),
          ),
        ).called(1);
      },
    );

    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'a failure keeps the server values; the retry reuses the key',
      setUp: () {
        var calls = 0;
        when(
          () => repo.updatePushPrefs(
            idempotencyKey: any(named: 'idempotencyKey'),
            prefs: any(named: 'prefs'),
          ),
        ).thenAnswer((i) async {
          if (calls++ == 0) throw const NetworkException('offline');
          return i.namedArguments[#prefs] as NotificationPushPrefs;
        });
      },
      build: build,
      seed: () => const NotificationPrefsState(
        status: NotificationPrefsStatus.ready,
        prefs: _server,
      ),
      act: (cubit) async {
        await cubit.setGroup(NotificationPrefsGroup.plans, on: false);
        await cubit.setGroup(NotificationPrefsGroup.plans, on: false);
      },
      skip: 1,
      expect: () => [
        isA<NotificationPrefsState>()
            .having((s) => s.prefs, 'prefs', _server)
            .having((s) => s.saving, 'saving', isNull)
            .having((s) => s.error, 'error', isA<NetworkException>())
            .having((s) => s.serial, 'serial', 1),
        isA<NotificationPrefsState>().having(
          (s) => s.saving,
          'saving',
          NotificationPrefsGroup.plans,
        ),
        isA<NotificationPrefsState>().having(
          (s) => s.prefs?.plans,
          'plans',
          isFalse,
        ),
      ],
      verify: (_) {
        verify(
          () => repo.updatePushPrefs(
            idempotencyKey: 'key-0-0123456789abcdef',
            prefs: any(named: 'prefs'),
          ),
        ).called(2);
      },
    );

    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'one change at a time, and no change to the value it already has',
      setUp: () =>
          when(
            () => repo.updatePushPrefs(
              idempotencyKey: any(named: 'idempotencyKey'),
              prefs: any(named: 'prefs'),
            ),
          ).thenAnswer((i) async {
            await Future<void>.delayed(Duration.zero);
            return i.namedArguments[#prefs] as NotificationPushPrefs;
          }),
      build: build,
      seed: () => const NotificationPrefsState(
        status: NotificationPrefsStatus.ready,
        prefs: _server,
      ),
      act: (cubit) async {
        await cubit.setGroup(NotificationPrefsGroup.plans, on: true);
        final first = cubit.setGroup(NotificationPrefsGroup.plans, on: false);
        await cubit.setGroup(NotificationPrefsGroup.messages, on: true);
        await first;
      },
      verify: (_) {
        verify(
          () => repo.updatePushPrefs(
            idempotencyKey: any(named: 'idempotencyKey'),
            prefs: any(named: 'prefs'),
          ),
        ).called(1);
      },
    );

    blocTest<NotificationPrefsCubit, NotificationPrefsState>(
      'FEATURE_DISABLED on save is "not available" and asks for the flags',
      setUp: () => when(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      ).thenThrow(const FeatureDisabledException('off')),
      build: build,
      seed: () => const NotificationPrefsState(
        status: NotificationPrefsStatus.ready,
        prefs: _server,
      ),
      act: (cubit) => cubit.setGroup(NotificationPrefsGroup.plans, on: false),
      skip: 1,
      expect: () => [
        isA<NotificationPrefsState>()
            .having(
              (s) => s.status,
              'status',
              NotificationPrefsStatus.unavailable,
            )
            .having((s) => s.serial, 'serial', 1),
      ],
      verify: (_) => expect(disabledCalls, 1),
    );
  });

  group('P1-9 quiet hours and pause', () {
    const quiet = QuietHours(
      startMinute: 22 * 60,
      endMinute: 7 * 60,
      timeZone: 'UTC+01:00',
    );
    final now = DateTime.now().toUtc();

    Future<NotificationPrefsCubit> ready() async {
      when(() => repo.getPushPrefs()).thenAnswer((_) async => _server);
      final cubit = build();
      await cubit.load();
      return cubit;
    }

    void echo() =>
        when(
          () => repo.updatePushPrefs(
            idempotencyKey: any(named: 'idempotencyKey'),
            prefs: any(named: 'prefs'),
          ),
        ).thenAnswer(
          (i) async => i.namedArguments[#prefs] as NotificationPushPrefs,
        );

    test('setQuietHours saves every group with the window', () async {
      final cubit = await ready();
      echo();
      final states = <NotificationPrefsState>[];
      final sub = cubit.stream.listen(states.add);
      await cubit.setQuietHours(quiet);
      await sub.cancel();
      expect(states.first.savingSchedule, isTrue);
      expect(states.first.busy, isTrue);
      expect(cubit.state.savingSchedule, isFalse);
      expect(cubit.state.prefs, _server.withQuietHours(quiet));
      final sent =
          verify(
                () => repo.updatePushPrefs(
                  idempotencyKey: any(named: 'idempotencyKey'),
                  prefs: captureAny(named: 'prefs'),
                ),
              ).captured.single
              as NotificationPushPrefs;
      expect(sent.quietHours, quiet);
      expect(sent.plans, _server.plans);
      expect(sent.messages, _server.messages);
      await cubit.close();
    });

    test('setQuietHours with the same value sends nothing', () async {
      final cubit = await ready();
      await cubit.setQuietHours(null);
      verifyNever(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      );
      await cubit.close();
    });

    test('setPause pauses from now, capped at 30 days, and resumes', () async {
      final cubit = await ready();
      echo();
      await cubit.setPause(const Duration(hours: 8), now: now);
      expect(cubit.state.prefs!.pausedUntil, now.add(const Duration(hours: 8)));
      await cubit.setPause(const Duration(days: 90), now: now);
      expect(cubit.state.prefs!.pausedUntil, now.add(kMaxNotificationPause));
      await cubit.setPause(null);
      expect(cubit.state.prefs!.pausedUntil, isNull);
      // Resuming when not paused sends nothing more.
      await cubit.setPause(null);
      verify(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      ).called(3);
      await cubit.close();
    });

    test('a failed save keeps the server values and reports it', () async {
      final cubit = await ready();
      when(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      ).thenThrow(const NetworkException('offline'));
      await cubit.setQuietHours(quiet);
      expect(cubit.state.prefs, _server);
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.error, isA<NetworkException>());
      expect(cubit.state.serial, 1);
      await cubit.close();
    });

    test('nothing starts while another save runs', () async {
      final cubit = await ready();
      final gate = Completer<NotificationPushPrefs>();
      when(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      ).thenAnswer((_) => gate.future);
      final first = cubit.setQuietHours(quiet);
      await cubit.setPause(const Duration(hours: 1), now: now);
      await cubit.setGroup(NotificationPrefsGroup.plans, on: false);
      gate.complete(_server.withQuietHours(quiet));
      await first;
      verify(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      ).called(1);
      await cubit.close();
    });
  });

  group('M1: bound to the account', () {
    for (final saving in [false, true]) {
      for (final error in [
        const FeatureDisabledException('off'),
        const NetworkException('offline'),
        StateError('unexpected'),
      ]) {
        test('late ${error.runtimeType} after a switch is ignored on '
            '${saving ? "save" : "load"}', () async {
          var current = 'uid-a';
          final answer = Completer<NotificationPushPrefs>();
          when(() => repo.getPushPrefs())
              .thenAnswer((_) async => saving ? _server : answer.future);
          when(
            () => repo.updatePushPrefs(
              idempotencyKey: any(named: 'idempotencyKey'),
              prefs: any(named: 'prefs'),
            ),
          ).thenAnswer((_) => answer.future);
          final cubit = NotificationPrefsCubit(
            repository: repo,
            uid: current,
            currentUid: () => current,
            onFeatureDisabled: () => disabledCalls++,
          );
          addTearDown(cubit.close);
          if (saving) await cubit.load();
          final request = saving
              ? cubit.setGroup(NotificationPrefsGroup.plans, on: false)
              : cubit.load();
          final before = cubit.state;
          current = 'uid-b';
          answer.completeError(error);
          await request;
          expect(cubit.state, same(before));
          expect(disabledCalls, 0);
        });
      }
    }

    test('a load answer after an account switch is dropped', () async {
      var current = 'uid-a';
      final answer = Completer<NotificationPushPrefs>();
      when(() => repo.getPushPrefs()).thenAnswer((_) => answer.future);
      final cubit = NotificationPrefsCubit(
        repository: repo,
        uid: 'uid-a',
        currentUid: () => current,
      );
      final load = cubit.load();
      current = 'uid-b';
      answer.complete(_server);
      await load;
      expect(cubit.state.prefs, isNull);
      await cubit.close();
    });

    test('no save once the session belongs to another account', () async {
      var current = 'uid-a';
      final cubit = NotificationPrefsCubit(
        repository: repo,
        uid: 'uid-a',
        currentUid: () => current,
      );
      cubit.emit(
        const NotificationPrefsState(
          status: NotificationPrefsStatus.ready,
          prefs: _server,
        ),
      );
      current = 'uid-b';
      await cubit.setGroup(NotificationPrefsGroup.plans, on: false);
      verifyNever(
        () => repo.updatePushPrefs(
          idempotencyKey: any(named: 'idempotencyKey'),
          prefs: any(named: 'prefs'),
        ),
      );
      await cubit.close();
    });
  });
}
