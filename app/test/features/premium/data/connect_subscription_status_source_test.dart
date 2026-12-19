import 'package:dzeroth/features/premium/data/connect_subscription_status_source.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
