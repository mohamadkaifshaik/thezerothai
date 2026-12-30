import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/post_text_rules.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../premium/domain/subscription_models.dart';
import '../../premium/presentation/bloc/subscription_cubit.dart';

// UI hints only. Each mutation is independently authorized by the Go API.
/// Called by the composers on open and every 30 s, so it also keeps the
/// subscription status from going stale while one is open.
int subscriptionPostLimit(BuildContext context) {
  refreshSubscriptionIfStale(context);
  // This app counts up to [kMaxPaidPostCodePoints]. A server that allows more
  // one day must not send it back to Free's limit ([analyzePostDraft]).
  return math.min(_capabilities(context).maxPostRunes, kMaxPaidPostCodePoints);
}

/// Whether the signed-in account's status, as last loaded, lets it schedule a
/// post. False also when the status is unknown.
bool subscriptionCanSchedule(BuildContext context) =>
    _capabilities(context).schedulePosts;

/// What the composer's Schedule button does for the signed-in account.
enum ScheduleOffer {
  /// Opens the Schedule dialog.
  open,

  /// Opens the Plus upsell.
  upsell,

  /// There is no button: Free, and Plus can't be bought here.
  hidden,
}

/// [ScheduleOffer] for the account's status as last loaded. An unknown status
/// (still loading, too old, or the check failed) is [ScheduleOffer.open]: the
/// server decides, and a subscriber never loses the button to an outage.
ScheduleOffer subscriptionScheduleOffer(BuildContext context) {
  final access = _access(context);
  if (access?.effectiveTier(DateTime.now()) == null ||
      subscriptionCanSchedule(context)) {
    return ScheduleOffer.open;
  }
  return subscriptionCanUpsell(context)
      ? ScheduleOffer.upsell
      : ScheduleOffer.hidden;
}

/// What the signed-in account's own loaded status allows now; Free's limits
/// for another account's status or none.
SubscriptionCapabilities _capabilities(BuildContext context) =>
    _access(context)?.capabilitiesAt(DateTime.now()) ??
    SubscriptionCapabilities.free;

/// The signed-in account's own loaded status; null for another account's or
/// none.
SubscriptionAccess? _access(BuildContext context) {
  final state = context.read<SubscriptionCubit?>()?.state;
  // The subscription session is bound to the signed-in Firebase account
  // (authentication identity), not to the API user id, which is a
  // server-issued opaque string that can change kind with `public_ids`.
  final uid = context.read<AuthBloc?>()?.state.user?.uid;
  if (uid == null ||
      uid.isEmpty ||
      state?.uid != uid ||
      state?.access?.uid != uid) {
    return null;
  }
  return state!.access;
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
/// than 10 minutes, or when the last check failed 10 seconds ago or more. An
/// open composer reads its limit on every status change, so a failure must not
/// ask again at once. A no-op without a subscription cubit.
void refreshSubscriptionIfStale(BuildContext context) {
  unawaited(
    context.read<SubscriptionCubit?>()?.refreshIfStale(
      retryAfter: const Duration(seconds: 10),
    ),
  );
}

/// Re-fetches the subscription status now (joining a fetch already running),
/// for a decision that must not rest on a cached Free status. A no-op without
/// a subscription cubit.
Future<void> refreshSubscriptionNow(BuildContext context) async {
  await context.read<SubscriptionCubit?>()?.refreshIfStale(
    maxAge: Duration.zero,
  );
}
