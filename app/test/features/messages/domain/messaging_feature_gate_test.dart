import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_gate.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/messaging_fixtures.dart';

void main() {
  late MessagingFeatureGate gate;
  var flagOn = true;
  var asked = 0;
  var calls = 0;
  final reported = <Object>[];

  Future<int> ok() async => ++calls;
  Future<int> disabled() async {
    calls++;
    throw withDetail(
      connect.Code.failedPrecondition,
      common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
      metadata: {'feature': 'messaging'},
    );
  }

  setUp(() {
    flagOn = true;
    asked = 0;
    calls = 0;
    reported.clear();
    gate = MessagingFeatureGate(
      isMessagingEnabled: () => flagOn,
      onDisabledByServer: () => asked++,
      onUnexpectedError: (e, _) => reported.add(e),
    );
  });

  for (final feature in ['dm_post_share', 'dm_share_check', 'e2ee_dm']) {
    test('a FEATURE_DISABLED answer for the sub-feature $feature turns '
        'nothing off', () async {
      await expectLater(
        gate.run(
          () async => throw withDetail(
            connect.Code.failedPrecondition,
            common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
            metadata: {'feature': feature},
          ),
        ),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(gate.canSend, isTrue);
      expect(gate.canRead, isTrue);
      expect(asked, 0);
    });
  }

  test('ENCRYPTION_REQUIRED (Plan 6 Task 1.B, security H1) asks for a GetMe '
      'refresh, at most once per interval, and turns nothing off', () async {
    var now = DateTime.now();
    var refreshes = 0;
    final g = MessagingFeatureGate(
      isMessagingEnabled: () => true,
      onDisabledByServer: () => refreshes++,
      now: () => now,
    );
    Future<int> required() async => throw withDetail(
      connect.Code.failedPrecondition,
      common.ErrorReason.ERROR_REASON_ENCRYPTION_REQUIRED,
    );
    await expectLater(
      g.run(required),
      throwsA(isA<EncryptionRequiredException>()),
    );
    expect(refreshes, 1);
    await expectLater(
      g.run(required),
      throwsA(isA<EncryptionRequiredException>()),
    );
    expect(refreshes, 1, reason: 'throttled like FEATURE_DISABLED');
    now = now.add(const Duration(seconds: 61));
    await expectLater(
      g.run(required),
      throwsA(isA<EncryptionRequiredException>()),
    );
    expect(refreshes, 2);
    expect(g.canSend, isTrue, reason: 'a refusal, not a disable');
    expect(g.canRead, isTrue);
  });

  test('a FEATURE_DISABLED within 60 s of an ENCRYPTION_REQUIRED refresh '
      'still asks for its own refresh (code review Minor 2: the two never '
      'share a throttle)', () async {
    var now = DateTime.now();
    var refreshes = 0;
    final g = MessagingFeatureGate(
      isMessagingEnabled: () => true,
      onDisabledByServer: () => refreshes++,
      now: () => now,
    );
    await expectLater(
      g.run<int>(
        () async => throw withDetail(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_ENCRYPTION_REQUIRED,
        ),
      ),
      throwsA(isA<EncryptionRequiredException>()),
    );
    expect(refreshes, 1);
    now = now.add(const Duration(seconds: 10));
    await expectLater(
      g.run(disabled),
      throwsA(isA<FeatureDisabledException>()),
    );
    expect(refreshes, 2);
    expect(g.canSend, isFalse, reason: 'the disable is remembered');

    // And the other way round: a FEATURE_DISABLED refresh does not hold
    // back an ENCRYPTION_REQUIRED one.
    var refreshes2 = 0;
    final g2 = MessagingFeatureGate(
      isMessagingEnabled: () => true,
      onDisabledByServer: () => refreshes2++,
      now: () => now,
    );
    await expectLater(
      g2.runRead(disabled),
      throwsA(isA<FeatureDisabledException>()),
    );
    expect(refreshes2, 1);
    g2.reset();
    await expectLater(
      g2.run<int>(
        () async => throw withDetail(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_ENCRYPTION_REQUIRED,
        ),
      ),
      throwsA(isA<EncryptionRequiredException>()),
    );
    expect(refreshes2, 2);
  });

  test('update_required: the local refusals of run and runRead keep the flag '
      'until reset (Plan 6 PR 6-4)', () async {
    Future<int> updateRequired() async => throw withDetail(
      connect.Code.failedPrecondition,
      common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
      metadata: {'feature': 'messaging', 'update_required': 'true'},
    );
    Matcher refused(bool flag) => throwsA(
      isA<FeatureDisabledException>().having(
        (e) => e.updateRequired,
        'updateRequired',
        flag,
      ),
    );

    await expectLater(gate.runRead(updateRequired), refused(true));
    flagOn = false;
    await expectLater(gate.run(ok), refused(true));
    await expectLater(gate.runRead(ok), refused(true));
    expect(calls, 0, reason: 'both refused locally');

    gate.reset();
    flagOn = true;
    await gate.runRead(ok);
    await expectLater(gate.runRead(disabled), refused(false));
    await expectLater(gate.runRead(ok), refused(false));
  });

  test('flag on for the caller: sends and reads both run', () async {
    expect(gate.canSend, isTrue);
    expect(gate.canRead, isTrue);
    await gate.run(ok);
    await gate.runRead(ok);
    expect(calls, 2);
  });

  test(
    'flag off for the caller: sends do not call the API, reads still do',
    () async {
      flagOn = false;
      expect(gate.canSend, isFalse);
      expect(gate.canRead, isTrue);
      await expectLater(gate.run(ok), throwsA(isA<FeatureDisabledException>()));
      expect(calls, 0);
      await gate.runRead(ok);
      expect(calls, 1);
    },
  );

  test(
    'a FEATURE_DISABLED answer to a send is per caller: reads keep working',
    () async {
      await expectLater(
        gate.run(disabled),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(gate.canSend, isFalse);
      expect(gate.canRead, isTrue);
      expect(asked, 1);
      await gate.runRead(ok);
      expect(calls, 2);
    },
  );

  test(
    'a FEATURE_DISABLED answer to a read is global: reads and sends stop',
    () async {
      await expectLater(
        gate.runRead(disabled),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(gate.canRead, isFalse);
      expect(gate.canSend, isFalse);
      expect(asked, 1);
      await expectLater(
        gate.runRead(ok),
        throwsA(isA<FeatureDisabledException>()),
      );
      await expectLater(gate.run(ok), throwsA(isA<FeatureDisabledException>()));
      expect(calls, 1);
    },
  );

  test('reset after a fresh GetMe forgets both answers', () async {
    await expectLater(
      gate.runRead(disabled),
      throwsA(isA<FeatureDisabledException>()),
    );
    gate.reset();
    expect(gate.canRead, isTrue);
    expect(gate.canSend, isTrue);
    await gate.runRead(ok);
    await gate.run(ok);
    expect(calls, 3);
  });

  test('listeners hear the global switch-off and its reset', () async {
    var notified = 0;
    gate.addListener(() => notified++);
    await expectLater(
      gate.runRead(disabled),
      throwsA(isA<FeatureDisabledException>()),
    );
    expect(notified, greaterThan(0));
    final before = notified;
    gate.reset();
    expect(notified, greaterThan(before));
  });

  test('typed errors pass through; an unknown one is reported once', () async {
    await expectLater(
      gate.runRead(
        () async => throw withDetail(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_CANNOT_MESSAGE,
        ),
      ),
      throwsA(isA<CannotMessageException>()),
    );
    expect(reported, isEmpty);
    await expectLater(
      gate.runRead(
        () async =>
            throw connect.ConnectException(connect.Code.internal, 'boom'),
      ),
      throwsA(isA<UnknownApiException>()),
    );
    expect(reported, hasLength(1));
  });

  // ---: access mode and the probe -------------------------------------
  group("access and probe", () {
    var cached = true;
    var refreshes = 0;
    Future<bool> hasCached() async => cached;
    Future<void> refresh() => gate.runRead(() async => refreshes++);
    Future<void> refreshDisabled() => gate.runRead(disabled);

    setUp(() {
      cached = true;
      refreshes = 0;
      flagOn = false;
    });

    test("the flag on is full, whatever the probe says", () async {
      flagOn = true;
      expect(gate.access, MessagingAccess.full);
      await gate.probe(hasCached: hasCached, refresh: refresh);
      expect(refreshes, 0, reason: "enabled: no probe request");
      expect(gate.access, MessagingAccess.full);
    });

    test(
      "a per-caller FEATURE_DISABLED to a send keeps full (flag decides)",
      () async {
        flagOn = true;
        await expectLater(
          gate.run(disabled),
          throwsA(isA<FeatureDisabledException>()),
        );
        expect(gate.access, MessagingAccess.full);
      },
    );

    test(
      "not enabled: hidden until the probe succeeds, then readOnly",
      () async {
        expect(gate.access, MessagingAccess.hidden);
        var notified = 0;
        gate.addListener(() => notified++);
        await gate.probe(hasCached: hasCached, refresh: refresh);
        expect(refreshes, 1);
        expect(gate.access, MessagingAccess.readOnly);
        expect(notified, 1);
      },
    );

    test("no cached conversation: no request, hidden", () async {
      cached = false;
      await gate.probe(hasCached: hasCached, refresh: refresh);
      expect(refreshes, 0);
      expect(gate.access, MessagingAccess.hidden);
    });

    test("FEATURE_DISABLED (globally off): hidden, and a fresh GetMe does not "
        "bring readOnly back", () async {
      await gate.probe(hasCached: hasCached, refresh: refreshDisabled);
      expect(gate.access, MessagingAccess.hidden);
      gate.reset();
      expect(gate.access, MessagingAccess.hidden);
      expect(gate.canRead, isTrue);
    });

    test("another failure at session start leaves hidden", () async {
      await gate.probe(
        hasCached: hasCached,
        refresh: () => gate.runRead(
          () async =>
              throw connect.ConnectException(connect.Code.unavailable, "x"),
        ),
      );
      expect(gate.access, MessagingAccess.hidden);
    });

    test("readOnly turns hidden at once on a FEATURE_DISABLED read", () async {
      await gate.probe(hasCached: hasCached, refresh: refresh);
      expect(gate.access, MessagingAccess.readOnly);
      await expectLater(
        gate.runRead(disabled),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(gate.access, MessagingAccess.hidden);
    });

    test("a re-probe that fails keeps the earlier readOnly", () async {
      await gate.probe(hasCached: hasCached, refresh: refresh);
      await gate.probe(
        hasCached: hasCached,
        refresh: () => gate.runRead(
          () async =>
              throw connect.ConnectException(connect.Code.unavailable, "x"),
        ),
      );
      expect(gate.access, MessagingAccess.readOnly);
    });

    test("a probe that returns after sign-out or after the flag turned on is "
        "dropped", () async {
      final late = Completer<void>();
      final first = gate.probe(
        hasCached: hasCached,
        refresh: () => late.future,
      );
      await Future<void>.delayed(Duration.zero);
      gate.endSession();
      late.complete();
      await first;
      expect(gate.access, MessagingAccess.hidden, reason: "signed out");

      final late2 = Completer<void>();
      final second = gate.probe(
        hasCached: hasCached,
        refresh: () => late2.future,
      );
      await Future<void>.delayed(Duration.zero);
      flagOn = true;
      late2.complete();
      await second;
      flagOn = false;
      expect(gate.access, MessagingAccess.hidden, reason: "flag turned on");
    });

    test("endSession forgets readOnly", () async {
      await gate.probe(hasCached: hasCached, refresh: refresh);
      gate.endSession();
      expect(gate.access, MessagingAccess.hidden);
    });
  });
}
