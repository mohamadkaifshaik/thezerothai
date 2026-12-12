import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/creator_insights/presentation/bloc/creator_insights_cubit.dart';
import 'package:dzeroth/features/creator_insights/presentation/bloc/creator_insights_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/creator_insights_fixtures.dart';

void main() {
  late MockCreatorInsightsRepository repo;
  setUp(() => repo = MockCreatorInsightsRepository());

  CreatorInsightsCubit build() => CreatorInsightsCubit(repository: repo);

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'loads the default 28 day window',
    setUp: () =>
        when(() => repo.load(windowDays: 28))
            .thenAnswer((_) async => insightsResponse()),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 28),
      isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 28),
    ],
  );

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'nothing recorded is the empty state',
    setUp: () =>
        when(() => repo.load(windowDays: 28))
            .thenAnswer((_) async => emptyInsights()),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 28),
      const CreatorInsightsState.empty(windowDays: 28),
    ],
  );

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'a failure is the error state, and load retries',
    setUp: () {
      var calls = 0;
      when(() => repo.load(windowDays: 28)).thenAnswer((_) async {
        if (calls++ == 0) throw const NetworkException('offline');
        return insightsResponse();
      });
    },
    build: build,
    act: (c) async {
      await c.load();
      await c.load();
    },
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 28),
      isA<CreatorInsightsError>().having(
        (s) => s.error,
        'error',
        isA<NetworkException>(),
      ),
      const CreatorInsightsState.loading(windowDays: 28),
      isA<CreatorInsightsReady>(),
    ],
  );

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'switching the window reloads with it; the same window is a no-op',
    setUp: () {
      when(() => repo.load(windowDays: 28))
          .thenAnswer((_) async => insightsResponse());
      when(() => repo.load(windowDays: 7))
          .thenAnswer((_) async => insightsResponse(days: 7));
    },
    build: build,
    act: (c) async {
      await c.load();
      await c.selectWindow(7);
      await c.selectWindow(7);
    },
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 28),
      isA<CreatorInsightsReady>(),
      const CreatorInsightsState.loading(windowDays: 7),
      isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 7),
    ],
    verify: (_) {
      verify(() => repo.load(windowDays: 7)).called(1);
    },
  );

  group('per-window cache', () {
    late DateTime start;
    late DateTime now;
    CreatorInsightsCubit cached() =>
        CreatorInsightsCubit(repository: repo, clock: () => now);

    setUp(() {
      start = DateTime.now();
      now = start;
      when(() => repo.load(windowDays: 28))
          .thenAnswer((_) async => insightsResponse());
      when(() => repo.load(windowDays: 7))
          .thenAnswer((_) async => insightsResponse(days: 7));
    });

    blocTest<CreatorInsightsCubit, CreatorInsightsState>(
      'switching back to a fresh window shows its answer without a fetch',
      build: cached,
      act: (c) async {
        await c.load();
        await c.selectWindow(7);
        await c.selectWindow(28);
      },
      expect: () => [
        const CreatorInsightsState.loading(windowDays: 28),
        isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 28),
        const CreatorInsightsState.loading(windowDays: 7),
        isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 7),
        isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 28),
      ],
      verify: (c) {
        verify(() => repo.load(windowDays: 28)).called(1);
        expect(c.fetchedAt(28), start);
      },
    );

    blocTest<CreatorInsightsCubit, CreatorInsightsState>(
      'a stale window is fetched again',
      build: cached,
      act: (c) async {
        await c.load();
        await c.selectWindow(7);
        now = now.add(kInsightsCacheTtl + const Duration(seconds: 1));
        await c.selectWindow(28);
      },
      verify: (_) => verify(() => repo.load(windowDays: 28)).called(2),
    );

    blocTest<CreatorInsightsCubit, CreatorInsightsState>(
      'refresh always fetches and keeps the numbers on screen while it does',
      build: cached,
      act: (c) async {
        await c.load();
        now = now.add(const Duration(minutes: 1));
        await c.refresh();
      },
      expect: () => [
        const CreatorInsightsState.loading(windowDays: 28),
        isA<CreatorInsightsReady>(),
        isA<CreatorInsightsReady>(),
      ],
      verify: (c) {
        verify(() => repo.load(windowDays: 28)).called(2);
        expect(c.fetchedAt(28), start.add(const Duration(minutes: 1)));
      },
    );
  });

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'an unexpected error is the error state, not a spinner forever',
    setUp: () =>
        when(() => repo.load(windowDays: 28)).thenThrow(StateError('boom')),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 28),
      isA<CreatorInsightsError>().having(
        (s) => s.error,
        'error',
        isA<UnknownApiException>(),
      ),
    ],
  );

  test(
    'fast 7 -> 28 -> 7 shows the last pick, whatever order answers land in',
    () async {
      final first7 = Completer<pb.GetCreatorInsightsResponse>();
      final the28 = Completer<pb.GetCreatorInsightsResponse>();
      final second7 = Completer<pb.GetCreatorInsightsResponse>();
      final sevens = [first7, second7];
      when(() => repo.load(windowDays: 7))
          .thenAnswer((_) => sevens.removeAt(0).future);
      when(() => repo.load(windowDays: 28)).thenAnswer((_) => the28.future);
      final c = CreatorInsightsCubit(repository: repo);
      addTearDown(c.close);
      // Starts on 28 (no load yet), so 7, 28, 7 are three fetches.
      unawaited(c.selectWindow(7));
      unawaited(c.selectWindow(28));
      unawaited(c.selectWindow(7));
      second7.complete(insightsResponse(days: 7, impressions: 77));
      the28.complete(insightsResponse(impressions: 28));
      first7.complete(insightsResponse(days: 7, impressions: 7));
      await pumpEventQueue();
      final s = c.state;
      expect(s, isA<CreatorInsightsReady>());
      s as CreatorInsightsReady;
      expect(s.windowDays, 7);
      expect(s.data.current.impressions.toInt(), 77);
    },
  );

  test('closing during a load emits nothing afterwards', () async {
    final pending = Completer<pb.GetCreatorInsightsResponse>();
    when(() => repo.load(windowDays: 28)).thenAnswer((_) => pending.future);
    final c = CreatorInsightsCubit(repository: repo);
    final states = <CreatorInsightsState>[];
    final sub = c.stream.listen(states.add);
    unawaited(c.load());
    await pumpEventQueue();
    await c.close();
    pending.complete(insightsResponse());
    await pumpEventQueue();
    await sub.cancel();
    expect(states, [const CreatorInsightsState.loading(windowDays: 28)]);
  });

  group('refresh and retry (Phase A)', () {
    test(
      'a failed refresh keeps the numbers on screen and reports it once',
      () async {
        var calls = 0;
        when(() => repo.load(windowDays: 28)).thenAnswer((_) async {
          if (calls++ == 0) return insightsResponse(impressions: 42);
          throw const NetworkException('offline');
        });
        final c = build();
        addTearDown(c.close);
        final errors = <AppException>[];
        final sub = c.refreshErrors.listen(errors.add);
        addTearDown(sub.cancel);
        final states = <CreatorInsightsState>[];
        final stateSub = c.stream.listen(states.add);
        addTearDown(stateSub.cancel);

        await c.load();
        await c.refresh();
        await pumpEventQueue();

        expect(c.state, isA<CreatorInsightsReady>());
        expect(
          (c.state as CreatorInsightsReady).data.current.impressions.toInt(),
          42,
        );
        expect(states.whereType<CreatorInsightsError>(), isEmpty);
        expect(errors, [isA<NetworkException>()]);
      },
    );

    test('a refresh with nothing on screen fails as the error state', () async {
      when(() => repo.load(windowDays: 28))
          .thenThrow(const NetworkException('offline'));
      final c = build();
      addTearDown(c.close);
      final errors = <AppException>[];
      final sub = c.refreshErrors.listen(errors.add);
      addTearDown(sub.cancel);

      await c.refresh();
      await pumpEventQueue();

      expect(c.state, isA<CreatorInsightsError>());
      expect(errors, isEmpty);
    });

    test(
      'a failed refresh answered after a window switch is dropped',
      () async {
        final pending = Completer<pb.GetCreatorInsightsResponse>();
        var calls = 0;
        when(() => repo.load(windowDays: 28)).thenAnswer((_) {
          if (calls++ == 0) return Future.value(insightsResponse());
          return pending.future;
        });
        when(() => repo.load(windowDays: 7))
            .thenAnswer((_) async => insightsResponse(days: 7));
        final c = build();
        addTearDown(c.close);
        final errors = <AppException>[];
        final sub = c.refreshErrors.listen(errors.add);
        addTearDown(sub.cancel);

        await c.load();
        unawaited(c.refresh());
        await c.selectWindow(7);
        pending.completeError(const NetworkException('offline'));
        await pumpEventQueue();

        expect(c.state.windowDays, 7);
        expect(c.state, isA<CreatorInsightsReady>());
        expect(errors, isEmpty);
      },
    );

    test(
      'retry asks the server again even with a fresh cached answer',
      () async {
        var now = DateTime(2026, 12, 12, 20);
        var calls = 0;
        when(() => repo.load(windowDays: 28)).thenAnswer((_) async {
          calls++;
          return insightsResponse(impressions: calls);
        });
        final c = CreatorInsightsCubit(repository: repo, clock: () => now);
        addTearDown(c.close);

        await c.load();
        now = now.add(const Duration(minutes: 1)); // still fresh
        await c.retry();

        expect(calls, 2);
        expect(
          (c.state as CreatorInsightsReady).data.current.impressions.toInt(),
          2,
        );
      },
    );

    test('closing ends the refresh error stream', () async {
      final c = build();
      final done = Completer<void>();
      c.refreshErrors.listen(null, onDone: done.complete);
      await c.close();
      await done.future;
      expect(done.isCompleted, isTrue);
    });
  });
}
