import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';

/// A Free account that can buy Plus here: `subscriptionCanUpsell` is true
/// once a `SubscriptionCubit` over this holds the signed-in account.
class FreeUpsellRepository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  @override
  bool get hasStoreUi => true;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.free,
    verification: SubscriptionVerification.noSubscription,
    purchasesAvailable: true,
  );

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async => [
    const SubscriptionOffering(
      packageIdentifier: 'plus-monthly',
      productIdentifier: 'test-plus',
      tier: SubscriptionTier.plus,
      localizedPrice: 'localized-store-price',
      billingPeriod: 'monthly',
    ),
  ];

  @override
  void clearSession() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
