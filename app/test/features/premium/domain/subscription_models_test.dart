import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.now().toUtc();

  test('paid access expires at the earlier access/freshness boundary', () {
    SubscriptionAccess access(DateTime checked, DateTime until) =>
        SubscriptionAccess(
          uid: 'a',
          tier: SubscriptionTier.premium,
          verification: SubscriptionVerification.verified,
          verifiedAt: checked,
          validUntil: until,
        );
    expect(
      access(now, now.add(const Duration(minutes: 1))).effectiveTier(now),
      SubscriptionTier.premium,
    );
    expect(access(now, now).effectiveTier(now), isNull);
    expect(
      access(
        now.subtract(const Duration(minutes: 15)),
        now.add(const Duration(hours: 1)),
      ).effectiveTier(now),
      isNull,
    );
    expect(
      access(
        now.add(const Duration(seconds: 1)),
        now.add(const Duration(hours: 1)),
      ).effectiveTier(now),
      isNull,
    );
  });

  group('capabilitiesAt', () {
    const list = SubscriptionCapabilities(
      maxPostRunes: 9000,
      publishArticles: false,
      schedulePosts: true,
    );
    SubscriptionAccess access(
      SubscriptionTier tier, {
      SubscriptionCapabilities? capabilities,
      DateTime? until,
    }) => SubscriptionAccess(
      uid: 'a',
      tier: tier,
      verification: SubscriptionVerification.verified,
      verifiedAt: now,
      validUntil: until ?? now.add(const Duration(minutes: 15)),
      capabilities: capabilities,
    );

    test("follows the server's list", () {
      final got = access(
        SubscriptionTier.plus,
        capabilities: list,
      ).capabilitiesAt(now);
      expect(got.maxPostRunes, 9000);
      expect(got.publishArticles, isFalse);
      expect(got.schedulePosts, isTrue);
    });

    test('an older server sends none: the shipped limits of the tier', () {
      final plus = access(SubscriptionTier.plus).capabilitiesAt(now);
      expect(plus.maxPostRunes, 15000);
      expect(plus.publishArticles, isTrue);
      expect(plus.schedulePosts, isTrue);
      final free = access(SubscriptionTier.free).capabilitiesAt(now);
      expect(free.maxPostRunes, 280);
      expect(free.publishArticles, isFalse);
      expect(free.schedulePosts, isFalse);
    });

    test('an answer past its life counts as Free, whatever it listed', () {
      final late = access(
        SubscriptionTier.plus,
        capabilities: list,
        until: now.add(const Duration(minutes: 5)),
      ).capabilitiesAt(now.add(const Duration(minutes: 5)));
      expect(late.maxPostRunes, 280);
      expect(late.publishArticles, isFalse);
      expect(late.schedulePosts, isFalse);
    });

    test('an uncertain tier counts as Free', () {
      expect(
        access(
          SubscriptionTier.unknown,
          capabilities: list,
        ).capabilitiesAt(now).maxPostRunes,
        280,
      );
    });
  });

  test('no-subscription response cannot assert a paid or unknown tier', () {
    for (final tier in SubscriptionTier.values) {
      final access = SubscriptionAccess(
        uid: 'a',
        tier: tier,
        verification: SubscriptionVerification.noSubscription,
      );
      expect(
        access.effectiveTier(now),
        tier == SubscriptionTier.free ? SubscriptionTier.free : null,
      );
    }
  });
}
