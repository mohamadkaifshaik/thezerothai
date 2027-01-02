import '../domain/subscription_models.dart';

/// Protected owner RPCs. Implementations use the current authenticated caller;
/// there is deliberately no UID or provider-ID parameter on these methods.
abstract interface class SubscriptionStatusSource {
  /// [recheck] asks the provider again even when the server's last check is
  /// recent: that one may be from just before a purchase.
  Future<SubscriptionAccess> getAccess({bool recheck = false});
  Future<String> ensureBillingIdentity();
}

/// The SDK adapter owns platform configuration and package handles. It must not
/// create anonymous customers or turn SDK entitlements into server access.
/// One instance must be shared with one repository for the application lifetime.
abstract interface class SubscriptionPurchaseGateway {
  Future<void> identify(String privateCustomerId);
  Future<List<SubscriptionOffering>> getOfferings();
  Future<SubscriptionPurchaseResult> purchase(SubscriptionOffering offering);

  /// Native store restore on mobile; customer refresh on web, where native
  /// restorePurchases is unsupported. Either result still needs server readback.
  Future<SubscriptionPurchaseResult> restore();
}

/// Thrown by a gateway when the store refused a purchase before any charge
/// could start (the product is not for sale, purchases are not allowed on this
/// account or device, the billing setup is wrong). Unlike other errors, which
/// may follow a real charge, it lets the user try again in the same session
/// (Premium audit P2-6).
class PurchaseNotStartedException implements Exception {
  const PurchaseNotStartedException(this.reason);

  final String reason;

  @override
  String toString() => 'PurchaseNotStartedException: $reason';
}

abstract interface class SubscriptionHostedUiGateway {
  /// The store's own subscriptions page. It asks nothing of the provider, so
  /// people can cancel while RevenueCat or our server is unreachable.
  Future<void> openStoreSubscriptions();
}

/// A gateway whose store SDK keeps watching transactions once it is
/// identified. Identifying it at sign-in, not only when the Plus page opens,
/// lets the SDK finish a purchase that completed while the app was closed or
/// whose payment was pending, before the store refunds it unconfirmed.
abstract interface class SubscriptionStoreObserver {
  /// Fires when the SDK reports a customer change, such as a pending payment
  /// that completed or a renewal. A hint to re-read server status, never an
  /// access grant.
  Stream<void> get customerChanges;
}
