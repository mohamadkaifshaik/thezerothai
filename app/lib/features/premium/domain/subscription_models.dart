/// Logical account tiers. Unknown wire values must map to [unknown], which
/// never grants paid UI capabilities. The Go API authorizes every mutation.
enum SubscriptionTier { unknown, free, plus, premium }

enum SubscriptionVerification { noSubscription, verified, unavailable }

/// What the account may do now, for the UI only: every action is authorized
/// again by the API. The server sends it (`PlanCapabilities`); [free] and
/// [plus] stand in for a server that does not yet, and are the only place the
/// app keeps these numbers.
class SubscriptionCapabilities {
  const SubscriptionCapabilities({
    required this.maxPostRunes,
    required this.publishArticles,
    required this.schedulePosts,
  });

  static const free = SubscriptionCapabilities(
    maxPostRunes: 280,
    publishArticles: false,
    schedulePosts: false,
  );
  static const plus = SubscriptionCapabilities(
    maxPostRunes: 15000,
    publishArticles: true,
    schedulePosts: true,
  );

  /// Longest post, in characters (code points).
  final int maxPostRunes;
  final bool publishArticles;
  final bool schedulePosts;
}

/// A server response scoped to one signed-in account. SDK CustomerInfo and
/// checkout redirects must never be converted directly into this model.
class SubscriptionAccess {
  const SubscriptionAccess({
    required this.uid,
    required this.tier,
    required this.verification,
    this.verifiedAt,
    this.validUntil,
    this.purchasesAvailable = false,
    this.capabilities,
  });

  final String uid;
  final SubscriptionTier tier;
  final SubscriptionVerification verification;
  final DateTime? verifiedAt;

  /// Server-calculated minimum of access expiry/grace and freshness deadline.
  final DateTime? validUntil;
  final bool purchasesAvailable;

  /// As the server sent them; null from an older server or when it could not
  /// check. Read [capabilitiesAt] instead, which knows when they lapse.
  final SubscriptionCapabilities? capabilities;

  /// What the UI may offer at [now]: the server's list while its answer holds,
  /// the shipped limits of the tier when it sent none, and Free's once the
  /// answer is too old or uncertain ([effectiveTier] is null).
  SubscriptionCapabilities capabilitiesAt(DateTime now) =>
      switch (effectiveTier(now)) {
        SubscriptionTier.plus || SubscriptionTier.premium =>
          capabilities ?? SubscriptionCapabilities.plus,
        SubscriptionTier.free => capabilities ?? SubscriptionCapabilities.free,
        SubscriptionTier.unknown || null => SubscriptionCapabilities.free,
      };

  /// Null means uncertain, not confirmed Free. Keep billing support available
  /// and show a retry state instead of offering a duplicate subscription.
  SubscriptionTier? effectiveTier(DateTime now) {
    if (verification == SubscriptionVerification.noSubscription) {
      return tier == SubscriptionTier.free ? SubscriptionTier.free : null;
    }
    final checked = verifiedAt;
    final until = validUntil;
    if (verification != SubscriptionVerification.verified ||
        checked == null ||
        until == null ||
        checked.isAfter(now) ||
        !now.isBefore(until) ||
        !now.isBefore(checked.add(const Duration(minutes: 15))) ||
        tier == SubscriptionTier.unknown) {
      return null;
    }
    return tier;
  }
}

/// An offering loaded from the active storefront/checkout provider. The
/// existing PremiumPlan rupee values remain informational coming-soon copy.
class SubscriptionOffering {
  const SubscriptionOffering({
    required this.packageIdentifier,
    required this.productIdentifier,
    required this.tier,
    required this.localizedPrice,
    required this.billingPeriod,
  });

  final String packageIdentifier;
  final String productIdentifier;
  final SubscriptionTier tier;
  final String localizedPrice;
  final String billingPeriod;
}

enum PurchaseDisposition { verifying, canceled, pending, refreshed }

/// Even a successful store transaction only starts server verification.
class SubscriptionPurchaseResult {
  const SubscriptionPurchaseResult(this.disposition);

  final PurchaseDisposition disposition;
}

/// The SDK can cancel its own active checkout. A restore, a timeout or a
/// Free account snapshot cannot settle a different, earlier checkout.
enum UnresolvedPurchase { verifying, pending }

abstract interface class PurchaseAttemptOwner {
  UnresolvedPurchase? get unresolvedPurchase;
}
