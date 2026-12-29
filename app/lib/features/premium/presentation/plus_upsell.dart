import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/shell_entries.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';

/// The Plus upsell, shown where a Free user hits a Plus limit and Plus can be
/// bought (`subscriptionCanUpsell`).
const kPlusUpsellText =
    'Get Plus to write longer posts, publish articles and schedule posts.';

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

/// The upsell as a dialog: [kPlusUpsellText] with "Not now" and "Upgrade"
/// (which opens the Subscriptions dialog).
Future<void> showPlusUpsellDialog(BuildContext context) async {
  final upgrade = await showAppAlertConfirm(
    context,
    title: 'Get Plus',
    message: kPlusUpsellText,
    confirmLabel: 'Upgrade',
    cancelLabel: 'Not now',
  );
  if (upgrade && context.mounted) openPlusUpsell(context);
}
