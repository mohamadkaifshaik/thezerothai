import 'dart:async';

import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.now().toUtc();

  SubscriptionAccess paid(String uid) => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.plus,
    verification: SubscriptionVerification.verified,
    verifiedAt: start,
    validUntil: start.add(const Duration(hours: 1)),
  );

  SubscriptionAccess free(String uid) => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.free,
    verification: SubscriptionVerification.noSubscription,
  );

  /// Checked too long ago: the tier is uncertain, not free.
  SubscriptionAccess stale(String uid) => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.plus,
    verification: SubscriptionVerification.verified,
    verifiedAt: start.subtract(const Duration(minutes: 20)),
    validUntil: start.add(const Duration(hours: 1)),
  );

  SubscriptionState ready(String uid, SubscriptionAccess access) =>
      SubscriptionState(
        phase: SubscriptionPhase.ready,
        uid: uid,
        access: access,
      );

  SubscriptionState busy(String uid, SubscriptionPhase phase) =>
      SubscriptionState(phase: phase, uid: uid);

  /// Runs [body] with the wiring listening to a fresh stream; returns the
  /// uids it asked to refresh, in order.
  List<String> run(
    void Function(
      void Function(SubscriptionState) emit,
      FakeAsync async,
      SubscriptionProfileRefresh refresh,
    )
    body,
  ) {
    final refreshed = <String>[];
    fakeAsync((async) {
      final states = StreamController<SubscriptionState>.broadcast(sync: true);
      final refresh = SubscriptionProfileRefresh(
        states: states.stream,
        refresh: refreshed.add,
        now: () => start,
      );
      body(states.add, async, refresh);
      async.flushTimers();
      unawaited(refresh.dispose());
      unawaited(states.close());
      async.flushMicrotasks();
    });
    return refreshed;
  }

  group('SubscriptionProfileRefresh: your own tick follows your plan', () {
    test('a purchase (free, purchasing, verifying, paid) reloads the profile '
        'at once and once more after the server tick cache expires', () {
      expect(kTickCacheSettle, greaterThan(const Duration(seconds: 60)));
      expect(
        run((emit, _, _) {
          emit(ready('a', free('a')));
          emit(busy('a', SubscriptionPhase.purchasing));
          emit(busy('a', SubscriptionPhase.verifying));
          emit(ready('a', paid('a')));
        }),
        ['a', 'a'],
      );
    });

    test('the second reload waits for the tick cache', () {
      final refreshed = <String>[];
      fakeAsync((async) {
        final states = StreamController<SubscriptionState>.broadcast(
          sync: true,
        );
        final wiring = SubscriptionProfileRefresh(
          states: states.stream,
          refresh: refreshed.add,
          now: () => start,
        );
        states
          ..add(ready('a', free('a')))
          ..add(ready('a', paid('a')));
        expect(refreshed, ['a'], reason: 'once at once');
        async.elapse(kTickCacheSettle - const Duration(seconds: 1));
        expect(refreshed, ['a'], reason: 'not before the cache expires');
        async.elapse(const Duration(seconds: 1));
        expect(refreshed, ['a', 'a'], reason: 'once more after it');
        async.elapse(const Duration(minutes: 10));
        expect(refreshed, ['a', 'a'], reason: 'and no more');
        unawaited(wiring.dispose());
        unawaited(states.close());
        async.flushMicrotasks();
      });
    });

    test('paid to free (a lapse or a refund) reloads the same way', () {
      expect(
        run((emit, _, _) {
          emit(ready('a', paid('a')));
          emit(ready('a', free('a')));
        }),
        ['a', 'a'],
      );
    });

    test(
      'the first answer of a session and a repeated tier reload nothing',
      () {
        expect(
          run((emit, _, _) {
            emit(busy('a', SubscriptionPhase.loading));
            emit(ready('a', paid('a')));
            emit(busy('a', SubscriptionPhase.loading));
            emit(ready('a', paid('a')));
          }),
          isEmpty,
        );
        expect(
          run((emit, _, _) {
            emit(ready('a', free('a')));
            emit(ready('a', free('a')));
          }),
          isEmpty,
        );
      },
    );

    test('a restore after a failed status check reloads when it finds a '
        'paid plan, though there was no earlier answer', () {
      expect(
        run((emit, _, _) {
          emit(busy('a', SubscriptionPhase.loading));
          emit(busy('a', SubscriptionPhase.unavailable));
          emit(busy('a', SubscriptionPhase.purchasing));
          emit(busy('a', SubscriptionPhase.verifying));
          emit(ready('a', paid('a')));
        }),
        ['a', 'a'],
      );
      expect(
        run((emit, _, _) {
          emit(busy('a', SubscriptionPhase.unavailable));
          emit(busy('a', SubscriptionPhase.purchasing));
          emit(ready('a', free('a')));
        }),
        isEmpty,
        reason: 'a restore that finds nothing changes nothing',
      );
      expect(
        run((emit, _, _) {
          emit(busy('a', SubscriptionPhase.unavailable));
          emit(busy('a', SubscriptionPhase.purchasing));
          emit(busy('a', SubscriptionPhase.unavailable));
          emit(busy('a', SubscriptionPhase.loading));
          emit(ready('a', paid('a')));
        }),
        isEmpty,
        reason: 'a restore that failed is over: a later first answer is only '
            'a starting point',
      );
    });

    test('an uncertain tier is not a change', () {
      expect(
        run((emit, _, _) {
          emit(ready('a', paid('a')));
          emit(ready('a', stale('a')));
          emit(ready('a', paid('a')));
        }),
        isEmpty,
      );
      expect(
        run((emit, _, _) {
          emit(ready('a', paid('a')));
          emit(ready('a', stale('a')));
          emit(ready('a', free('a')));
        }),
        ['a', 'a'],
      );
    });

    test("another account's answer is ignored", () {
      expect(
        run((emit, _, _) {
          emit(ready('a', free('a')));
          emit(ready('a', paid('b')));
        }),
        isEmpty,
      );
    });

    test('signing out cancels the second reload', () {
      expect(
        run((emit, async, _) {
          emit(ready('a', free('a')));
          emit(ready('a', paid('a')));
          async.elapse(const Duration(seconds: 10));
          emit(const SubscriptionState());
        }),
        ['a'],
      );
    });

    test('switching accounts cancels the second reload, and the new '
        "account's first answer is only a starting point", () {
      expect(
        run((emit, async, _) {
          emit(ready('a', free('a')));
          emit(ready('a', paid('a')));
          emit(busy('b', SubscriptionPhase.loading));
          emit(ready('b', free('b')));
        }),
        ['a'],
      );
    });

    test('dispose cancels the second reload', () {
      final refreshed = <String>[];
      fakeAsync((async) {
        final states = StreamController<SubscriptionState>.broadcast(
          sync: true,
        );
        final wiring = SubscriptionProfileRefresh(
          states: states.stream,
          refresh: refreshed.add,
          now: () => start,
        );
        states
          ..add(ready('a', free('a')))
          ..add(ready('a', paid('a')));
        unawaited(wiring.dispose());
        async.flushMicrotasks();
        async.elapse(kTickCacheSettle * 2);
        unawaited(states.close());
        async.flushMicrotasks();
      });
      expect(refreshed, ['a']);
    });
  });
}
