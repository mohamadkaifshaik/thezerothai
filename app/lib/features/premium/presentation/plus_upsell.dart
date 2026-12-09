import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/shell_entries.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// The Plus upsell, shown where a Free user hits a Plus limit and Plus can be
/// bought (`subscriptionCanUpsell`).
const kPlusUpsellText = 'Upgrade to Plus to write longer posts and articles.';

/// Shown when publishing an article is refused for Plus and Plus cannot be
/// bought here.
const kPlusUnavailableArticleMessage =
    "Publishing articles needs Plus, which isn't available yet.";

/// Opens the Subscriptions dialog from an in-app "Upgrade" tap.
void openPlusUpsell(BuildContext context) {
  context.push(AppRouter.premiumPath, extra: kUpsellPushExtra);
}

/// The upsell as a dialog: [kPlusUpsellText] with "Not now" and "Upgrade"
/// (which opens the Subscriptions dialog).
Future<void> showPlusUpsellDialog(BuildContext context) async {
  final upgrade = await showAppMaterialDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Get Plus'),
      content: const Text(kPlusUpsellText),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Upgrade'),
        ),
      ],
    ),
  );
  if (upgrade == true && context.mounted) openPlusUpsell(context);
}
