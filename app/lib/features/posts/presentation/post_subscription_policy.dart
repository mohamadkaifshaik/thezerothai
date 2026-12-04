import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../premium/domain/subscription_models.dart';
import '../../premium/presentation/bloc/subscription_cubit.dart';

// UI hints only. Each mutation is independently authorized by the Go API.
/// Called by the composers on open and every 30 s, so it also keeps the
/// subscription status from going stale while one is open.
int subscriptionPostLimit(BuildContext context) {
  refreshSubscriptionIfStale(context);
  final state = context.read<SubscriptionCubit?>()?.state;
  // The subscription session is bound to the signed-in Firebase account
  // (authentication identity), not to the API user id, which is a
  // server-issued opaque string that can change kind with `public_ids`.
  final uid = context.read<AuthBloc?>()?.state.user?.uid;
  if (uid == null ||
      uid.isEmpty ||
      state?.uid != uid ||
      state?.access?.uid != uid) {
    return 280;
  }
  return switch (state?.access?.effectiveTier(DateTime.now())) {
    SubscriptionTier.premium => 15000,
    SubscriptionTier.plus => 15000,
    _ => 280,
  };
}

Stream<Object?>? subscriptionPostChanges(BuildContext context) =>
    context.read<SubscriptionCubit?>()?.stream;

/// Whether to offer the Plus upsell to the signed-in account: its own
/// loaded status is Free and Plus can be bought in this build. False without a
/// subscription cubit, for another account's status, or when unknown.
bool subscriptionCanUpsell(BuildContext context) {
  final cubit = context.read<SubscriptionCubit?>();
  final uid = context.read<AuthBloc?>()?.state.user?.uid;
  return cubit != null &&
      uid != null &&
      uid.isNotEmpty &&
      cubit.state.uid == uid &&
      cubit.canUpsell();
}

/// Re-fetches the subscription status in the background when it is older
/// than 10 minutes. A no-op without a subscription cubit.
void refreshSubscriptionIfStale(BuildContext context) {
  unawaited(context.read<SubscriptionCubit?>()?.refreshIfStale());
}

/// Re-fetches the subscription status now (joining a fetch already running),
/// for a decision that must not rest on a cached Free status. A no-op without
/// a subscription cubit.
Future<void> refreshSubscriptionNow(BuildContext context) async {
  await context.read<SubscriptionCubit?>()?.refreshIfStale(
    maxAge: Duration.zero,
  );
}
