import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/api_client.dart';
import '../../../../gen/dzeroth/billing/v1/billing.pb.dart' as wire;
import '../domain/subscription_models.dart';
import 'subscription_sources.dart';

/// Uses the shared authenticated transport; owner identity is never sent in RPCs.
class ConnectSubscriptionStatusSource implements SubscriptionStatusSource {
  ConnectSubscriptionStatusSource({
    required ApiClient api,
    required String? Function() currentUid,
    DateTime Function()? now,
  }) : _api = api,
       _currentUid = currentUid,
       _now = now ?? DateTime.now;

  final ApiClient _api;
  final String? Function() _currentUid;
  final DateTime Function() _now;

  String _owner() {
    final uid = _currentUid();
    if (uid == null || uid.isEmpty) throw StateError('Sign in required');
    return uid;
  }

  void _checkOwner(String uid) {
    if (_currentUid() != uid) throw StateError('Subscription session changed');
  }

  @override
  Future<SubscriptionAccess> getAccess({bool recheck = false}) async {
    final uid = _owner();
    final response = await guardApiCall(
      () => _api.billing.getMySubscription(
        wire.GetMySubscriptionRequest(recheck: recheck),
      ),
    );
    _checkOwner(uid);
    final window = deviceAnchoredWindow(
      verifiedAt: response.hasVerifiedAt()
          ? response.verifiedAt.toDateTime()
          : null,
      accessUntil: response.hasAccessUntil()
          ? response.accessUntil.toDateTime()
          : null,
      received: _now().toUtc(),
    );
    return SubscriptionAccess(
      uid: uid,
      tier: switch (response.tier) {
        wire.SubscriptionTier.SUBSCRIPTION_TIER_FREE => SubscriptionTier.free,
        wire.SubscriptionTier.SUBSCRIPTION_TIER_PLUS => SubscriptionTier.plus,
        wire.SubscriptionTier.SUBSCRIPTION_TIER_PREMIUM =>
          SubscriptionTier.plus,
        _ => SubscriptionTier.unknown,
      },
      verification: switch (response.verificationState) {
        wire.VerificationState.VERIFICATION_STATE_NO_SUBSCRIPTION =>
          SubscriptionVerification.noSubscription,
        wire.VerificationState.VERIFICATION_STATE_VERIFIED =>
          SubscriptionVerification.verified,
        _ => SubscriptionVerification.unavailable,
      },
      verifiedAt: window.verifiedAt,
      validUntil: window.validUntil,
      purchasesAvailable: response.purchasesAvailable,
      capabilities: response.hasCapabilities()
          ? capabilitiesFromWire(response.capabilities)
          : null,
    );
  }

  @override
  Future<String> ensureBillingIdentity() async {
    final uid = _owner();
    final request = wire.EnsureBillingIdentityRequest(
      idempotencyKey: const Uuid().v4(),
    );
    final response = await guardApiCall(
      () => _api.billing.ensureBillingIdentity(request),
    );
    _checkOwner(uid);
    return response.appUserId;
  }
}

/// Null for a list without a usable post limit, so a damaged answer falls back
/// to the tier's shipped limits instead of blocking every post.
@visibleForTesting
SubscriptionCapabilities? capabilitiesFromWire(wire.PlanCapabilities list) =>
    list.maxPostRunes <= 0
    ? null
    : SubscriptionCapabilities(
        maxPostRunes: list.maxPostRunes,
        publishArticles: list.publishArticles,
        schedulePosts: list.schedulePosts,
      );

/// Re-anchors the server's verification window to the device clock (Premium
/// audit P2-5). [SubscriptionAccess.effectiveTier] compares these times with
/// the device clock, so a phone set more than 15 minutes off used to read a
/// verified Plus as unknown and fall back to Free limits. The window keeps the
/// server's length (its access end minus its verification time) but starts
/// when the answer arrived. The server may reuse a verification up to five
/// minutes old, so this can run that much long; it only shapes the UI, and the
/// API authorizes every paid action itself.
@visibleForTesting
({DateTime? verifiedAt, DateTime? validUntil}) deviceAnchoredWindow({
  required DateTime? verifiedAt,
  required DateTime? accessUntil,
  required DateTime received,
}) {
  if (verifiedAt == null || accessUntil == null) {
    return (verifiedAt: verifiedAt, validUntil: accessUntil);
  }
  final length = accessUntil.difference(verifiedAt);
  if (length.isNegative) {
    return (verifiedAt: received, validUntil: received);
  }
  return (verifiedAt: received, validUntil: received.add(length));
}
