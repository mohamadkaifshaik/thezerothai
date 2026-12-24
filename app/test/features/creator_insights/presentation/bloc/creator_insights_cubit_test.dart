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
    'loads the default 14 day window',
    setUp: () =>
        when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .thenAnswer((_) async => insightsResponse()),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 14),
      isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 14),
    ],
  );

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'nothing recorded is the empty state',
    setUp: () =>
        when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .thenAnswer((_) async => emptyInsights()),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 14),
      const CreatorInsightsState.empty(windowDays: 14),
    ],
  );

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'a failure is the error state, and load retries',
    setUp: () {
      var calls = 0;
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) async {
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
      const CreatorInsightsState.loading(windowDays: 14),
      isA<CreatorInsightsError>().having(
        (s) => s.error,
        'error',
        isA<NetworkException>(),
      ),
      const CreatorInsightsState.loading(windowDays: 14),
      isA<CreatorInsightsReady>(),
    ],
  );

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'switching the window reloads with it; the same window is a no-op',
    setUp: () {
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) async => insightsResponse());
      when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
          .thenAnswer((_) async => insightsResponse(days: 7));
    },
    build: build,
    act: (c) async {
      await c.load();
      await c.selectWindow(7);
      await c.selectWindow(7);
    },
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 14),
      isA<CreatorInsightsReady>(),
      const CreatorInsightsState.loading(windowDays: 7),
      isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 7),
    ],
    verify: (_) {
      verify(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
          .called(1);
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
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) async => insightsResponse());
      when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
          .thenAnswer((_) async => insightsResponse(days: 7));
    });

    test('rollback refreshes the selected window once', () async {
      final c = cached();
      addTearDown(c.close);
      await c.load();
      await c.selectWindow(7);
      now = start.subtract(const Duration(minutes: 1));
      await c.refreshIfStale();
      await c.refreshIfStale();
      expect(c.state.windowDays, 7);
      verify(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
          .called(2);
    });

    blocTest<CreatorInsightsCubit, CreatorInsightsState>(
      'switching back to a fresh window shows its answer without a fetch',
      build: cached,
      act: (c) async {
        await c.load();
        await c.selectWindow(7);
        await c.selectWindow(14);
      },
      expect: () => [
        const CreatorInsightsState.loading(windowDays: 14),
        isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 14),
        const CreatorInsightsState.loading(windowDays: 7),
        isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 7),
        isA<CreatorInsightsReady>().having((s) => s.windowDays, 'days', 14),
      ],
      verify: (c) {
        verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .called(1);
        expect(c.fetchedAt(14), start);
      },
    );

    blocTest<CreatorInsightsCubit, CreatorInsightsState>(
      'a stale window is fetched again',
      build: cached,
      act: (c) async {
        await c.load();
        await c.selectWindow(7);
        now = now.add(kInsightsCacheTtl + const Duration(seconds: 1));
        await c.selectWindow(14);
      },
      verify: (_) => verify(
        () => repo.load(windowDays: 14, refresh: any(named: 'refresh')),
      ).called(2),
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
        const CreatorInsightsState.loading(windowDays: 14),
        // Once: the refresh brought the same numbers.
        isA<CreatorInsightsReady>(),
      ],
      verify: (c) {
        verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .called(2);
        expect(c.fetchedAt(14), start.add(const Duration(minutes: 1)));
      },
    );
  });

  blocTest<CreatorInsightsCubit, CreatorInsightsState>(
    'an unexpected error is the error state, not a spinner forever',
    setUp: () =>
        when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .thenThrow(StateError('boom')),
    build: build,
    act: (c) => c.load(),
    expect: () => [
      const CreatorInsightsState.loading(windowDays: 14),
      isA<CreatorInsightsError>().having(
        (s) => s.error,
        'error',
        isA<UnknownApiException>(),
      ),
    ],
  );

  test(
    'fast 7 -> 14 -> 7 shows the last pick, whatever order answers land in',
    () async {
      final first7 = Completer<pb.GetCreatorInsightsResponse>();
      final the14 = Completer<pb.GetCreatorInsightsResponse>();
      final second7 = Completer<pb.GetCreatorInsightsResponse>();
      final sevens = [first7, second7];
      when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
          .thenAnswer((_) => sevens.removeAt(0).future);
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) => the14.future);
      final c = CreatorInsightsCubit(repository: repo);
      addTearDown(c.close);
      // Starts on 14 (no load yet), so 7, 14, 7 are three fetches.
      unawaited(c.selectWindow(7));
      unawaited(c.selectWindow(14));
      unawaited(c.selectWindow(7));
      second7.complete(insightsResponse(days: 7, impressions: 77));
      the14.complete(insightsResponse(impressions: 14));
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
    when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
        .thenAnswer((_) => pending.future);
    final c = CreatorInsightsCubit(repository: repo);
    final states = <CreatorInsightsState>[];
    final sub = c.stream.listen(states.add);
    unawaited(c.load());
    await pumpEventQueue();
    await c.close();
    pending.complete(insightsResponse());
    await pumpEventQueue();
    await sub.cancel();
    expect(states, [const CreatorInsightsState.loading(windowDays: 14)]);
  });

  group('refresh and retry (Phase A)', () {
    test(
      'a failed refresh keeps the numbers on screen and reports it once',
      () async {
        var calls = 0;
        when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .thenAnswer((_) async {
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
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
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
        when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .thenAnswer((_) {
              if (calls++ == 0) return Future.value(insightsResponse());
              return pending.future;
            });
        when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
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
        var now = DateTime.now();
        var calls = 0;
        when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
            .thenAnswer((_) async {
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

  group('server refresh and resume (Phase D)', () {
    test('pull to refresh and Retry ask past the server cache; a load and a '
        'window switch do not', () async {
      final seen = <bool>[];
      when(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      ).thenAnswer((i) async {
        seen.add(i.namedArguments[#refresh] as bool);
        return insightsResponse(days: i.namedArguments[#windowDays] as int);
      });
      final c = build();
      addTearDown(c.close);

      await c.load();
      await c.selectWindow(7);
      await c.refresh();
      await c.retry();

      expect(seen, [false, false, true, true]);
    });

    test('a resume during the first load sends no second call', () async {
      final answer = Completer<pb.GetCreatorInsightsResponse>();
      var calls = 0;
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) {
            calls++;
            return answer.future;
          });
      final c = build();
      addTearDown(c.close);

      final first = c.load();
      await c.refreshIfStale();
      expect(calls, 1);

      answer.complete(insightsResponse());
      await first;
      expect(c.state, isA<CreatorInsightsReady>());
    });

    test('a resume refetches only once the answer is older than the TTL, by '
        "the cubit's clock", () async {
      var now = DateTime.now();
      var calls = 0;
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) async {
            calls++;
            return insightsResponse(impressions: calls);
          });
      final c = CreatorInsightsCubit(repository: repo, clock: () => now);
      addTearDown(c.close);

      await c.load();
      now = now.add(kInsightsCacheTtl - const Duration(seconds: 1));
      await c.refreshIfStale();
      expect(calls, 1);

      now = now.add(const Duration(seconds: 2));
      await c.refreshIfStale();
      expect(calls, 2);
      expect(
        (c.state as CreatorInsightsReady).data.current.impressions.toInt(),
        2,
      );
      verifyNever(() => repo.load(windowDays: 14, refresh: true));
    });

    test('a resume after a window switch from cache still guards the next '
        'fetch', () async {
      // A cache hit supersedes a running fetch, so the in-flight mark must
      // clear with it; otherwise every later resume would be ignored.
      var now = DateTime.now();
      final slow = Completer<pb.GetCreatorInsightsResponse>();
      var calls7 = 0;
      when(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .thenAnswer((_) async => insightsResponse());
      when(() => repo.load(windowDays: 7, refresh: any(named: 'refresh')))
          .thenAnswer((_) {
            calls7++;
            return calls7 == 1
                ? slow.future
                : Future.value(insightsResponse(days: 7));
          });
      final c = CreatorInsightsCubit(repository: repo, clock: () => now);
      addTearDown(c.close);

      await c.load(); // 28 days cached
      unawaited(c.selectWindow(7)); // slow fetch running
      await c.selectWindow(14); // cache hit supersedes it
      now = now.add(kInsightsCacheTtl + const Duration(seconds: 1));
      await c.refreshIfStale();
      verify(() => repo.load(windowDays: 14, refresh: any(named: 'refresh')))
          .called(2);
      slow.complete(insightsResponse(days: 7));
    });
  });
}
