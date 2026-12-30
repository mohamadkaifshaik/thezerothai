import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/shell_entries.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/domain/posts_feature_flag.dart';

/// The Plus upsell, shown where a Free user hits a Plus limit and Plus can be
/// bought (`subscriptionCanUpsell`).
const kPlusUpsellText = 'Get Plus to write longer posts and publish articles.';

/// [kPlusUpsellText] for someone who has scheduling: a line about Plus stands
/// only while the ability is on for the reader, as on the Plus card
/// (`plusCardLines`).
const kPlusUpsellWithSchedulingText =
    'Get Plus to write longer posts, publish articles and schedule posts.';

/// The upsell for the person whose session [bloc] holds (null in a preview).
/// Pass it to `select` in a build, so the line follows the flags.
String plusUpsellText(OnboardingBloc? bloc) {
  final on = bloc?.state.enabledFeatures ?? const <String>{};
  return on.contains(kFeaturePosts) && on.contains(kFeatureScheduledPosts)
      ? kPlusUpsellWithSchedulingText
      : kPlusUpsellText;
}

/// Shown when publishing an article is refused for Plus and Plus cannot be
/// bought here.
const kPlusUnavailableArticleMessage =
    "Publishing articles needs Plus, and Plus can't be bought here.";

/// Shown when scheduling a post is refused for Plus and Plus cannot be bought
/// here.
const kPlusUnavailableScheduleMessage =
    "Scheduling posts needs Plus, and Plus can't be bought here.";

/// Opens the Subscriptions dialog from an in-app "Upgrade" tap.
void openPlusUpsell(BuildContext context) {
  context.push(AppRouter.premiumPath, extra: kUpsellPushExtra);
}

/// The upsell as a dialog: [plusUpsellText] with "Not now" and "Upgrade"
/// (which opens the Subscriptions dialog).
Future<void> showPlusUpsellDialog(BuildContext context) async {
  final upgrade = await showAppAlertConfirm(
    context,
    title: 'Get Plus',
    message: plusUpsellText(context.read<OnboardingBloc?>()),
    confirmLabel: 'Upgrade',
    cancelLabel: 'Not now',
  );
  if (upgrade && context.mounted) openPlusUpsell(context);
}
