import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/features/premium/data/connect_subscription_status_source.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/gen/dzeroth/billing/v1/billing.pb.dart' as wire;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_transport.dart';

void main() {
  group('capabilities', () {
    Future<SubscriptionAccess> read(wire.GetMySubscriptionResponse answer) =>
        ConnectSubscriptionStatusSource(
          api: ApiClient.withTransport(FakeTransport((_, _) async => answer)),
          currentUid: () => 'a',
        ).getAccess();

    test("are the server's, whatever the app shipped with", () async {
      final access = await read(
        wire.GetMySubscriptionResponse(
          capabilities: wire.PlanCapabilities(
            maxPostRunes: 9000,
            publishArticles: true,
          ),
        ),
      );
      expect(access.capabilities?.maxPostRunes, 9000);
      expect(access.capabilities?.publishArticles, isTrue);
      expect(access.capabilities?.schedulePosts, isFalse);
    });

    test('are absent from an older server', () async {
      final access = await read(wire.GetMySubscriptionResponse());
      expect(access.capabilities, isNull);
    });

    test('without a post limit are ignored, not a limit of zero', () async {
      final access = await read(
        wire.GetMySubscriptionResponse(capabilities: wire.PlanCapabilities()),
      );
      expect(access.capabilities, isNull);
    });
  });

  group('deviceAnchoredWindow (Premium audit P2-5)', () {
    // Every time below is relative to this one, so it can be the real clock.
    final server = DateTime.now().toUtc();

    SubscriptionAccess plusAt(DateTime received) {
      final window = deviceAnchoredWindow(
        verifiedAt: server,
        accessUntil: server.add(const Duration(minutes: 15)),
        received: received,
      );
      return SubscriptionAccess(
        uid: 'a',
        tier: SubscriptionTier.plus,
        verification: SubscriptionVerification.verified,
        verifiedAt: window.verifiedAt,
        validUntil: window.validUntil,
      );
    }

    test('a phone an hour slow still reads a verified Plus', () {
      final phone = server.subtract(const Duration(hours: 1));
      expect(plusAt(phone).effectiveTier(phone), SubscriptionTier.plus);
    });

    test('a phone an hour fast still reads a verified Plus', () {
      final phone = server.add(const Duration(hours: 1));
      expect(plusAt(phone).effectiveTier(phone), SubscriptionTier.plus);
    });

    test('the window keeps the server length on the device clock', () {
      final phone = server.add(const Duration(hours: 1));
      final access = plusAt(phone);
      expect(
        access.effectiveTier(phone.add(const Duration(minutes: 14))),
        SubscriptionTier.plus,
      );
      expect(access.effectiveTier(phone.add(const Duration(minutes: 15))), isNull);
    });

    test('a shorter access end stays shorter', () {
      final phone = server.subtract(const Duration(minutes: 30));
      final window = deviceAnchoredWindow(
        verifiedAt: server,
        accessUntil: server.add(const Duration(minutes: 3)),
        received: phone,
      );
      expect(window.verifiedAt, phone);
      expect(window.validUntil, phone.add(const Duration(minutes: 3)));
    });

    test('missing times pass through as missing', () {
      final window = deviceAnchoredWindow(
        verifiedAt: null,
        accessUntil: null,
        received: server,
      );
      expect(window.verifiedAt, isNull);
      expect(window.validUntil, isNull);
    });

    test('an access end before verification gives an empty window', () {
      final window = deviceAnchoredWindow(
        verifiedAt: server,
        accessUntil: server.subtract(const Duration(minutes: 1)),
        received: server,
      );
      expect(window.validUntil, window.verifiedAt);
    });
  });
}
