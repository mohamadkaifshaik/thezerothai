import 'package:flutter/foundation.dart';

import '../domain/subscription_models.dart';
import 'bloc/subscription_cubit.dart';

/// What the Premium page derives from a [SubscriptionState]: shared by the
/// wide dialog and the phone page so both show the same status and offer the
/// same actions.
class SubscriptionView {
  const SubscriptionView({
    required this.busy,
    required this.tier,
    required this.hasStoreUi,
    required this.canBuy,
    required this.message,
    this.lastCheck,
  });

  factory SubscriptionView.of(
    SubscriptionCubit cubit,
    SubscriptionState state,
  ) {
    final busy =
        state.phase == SubscriptionPhase.purchasing ||
        state.phase == SubscriptionPhase.loading ||
        cubit.isLoadingOfferings;
    final tier = state.access?.effectiveTier(DateTime.now());
    final native =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final hasStoreUi = native && cubit.hasStoreUi;
    final canBuy =
        hasStoreUi &&
        state.phase == SubscriptionPhase.ready &&
        state.offerings.length == 1 &&
        state.access?.purchasesAvailable == true &&
        tier == SubscriptionTier.free;
    final status = switch (state.phase) {
      SubscriptionPhase.signedOut => 'Sign in to view your subscription.',
      SubscriptionPhase.loading => 'Loading subscription…',
      SubscriptionPhase.purchasing =>
        'Complete the subscription action in the store.',
      SubscriptionPhase.verifying =>
        'Your purchase is still being verified. Please do not buy again.',
      SubscriptionPhase.pending => 'Payment is pending approval.',
      SubscriptionPhase.unavailable =>
        'Subscription status is unavailable. Please try again.',
      SubscriptionPhase.ready => switch (tier) {
        SubscriptionTier.premium ||
        SubscriptionTier.plus => 'Your Plus subscription is active.',
        _ =>
          state.access?.purchasesAvailable == true
              ? (hasStoreUi && state.offerings.length != 1
                    ? 'You are on Free. A monthly Plus offer is currently unavailable.'
                    : 'You are on the Free plan.')
              : 'New subscriptions are currently unavailable.',
      },
    };
    final checked = state.lastChecked?.toLocal();
    final waiting =
        state.phase == SubscriptionPhase.verifying ||
        state.phase == SubscriptionPhase.pending;
    final lastCheck = waiting && checked != null
        ? 'Last checked ${checked.toString().substring(0, 16)}'
        : null;
    return SubscriptionView(
      busy: busy,
      tier: tier,
      hasStoreUi: hasStoreUi,
      canBuy: canBuy,
      message: status,
      lastCheck: lastCheck,
    );
  }

  final bool busy;
  final SubscriptionTier? tier;
  final bool hasStoreUi;
  final bool canBuy;
  final String message;
  final String? lastCheck;
}
