import 'package:flutter/foundation.dart';

import 'revenuecat_purchase_gateway.dart';
import 'subscription_sources.dart';

/// Native mobile factory for the RevenueCat purchase gateway.
SubscriptionPurchaseGateway? createPlatformPurchaseGateway() {
  if ((defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      const String.fromEnvironment('REVENUECAT_PUBLIC_API_KEY').isNotEmpty) {
    return RevenueCatPurchaseGateway.fromEnvironment();
  }
  return null;
}
