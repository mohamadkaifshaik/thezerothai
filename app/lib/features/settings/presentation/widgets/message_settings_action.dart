import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../../core/router/app_router.dart';
import '../../../messages/domain/messaging_feature_flag.dart'
    show kFeatureAndroidPushPreview;
import '../../../messages/groups/groups_feature_flag.dart';
import '../../domain/message_privacy.dart';
import '../message_settings_messages.dart';

/// The gear in the Messages header: opens Message settings (F3, F9). Draws
/// nothing unless `read_receipts`, `dm_policy`, `groups` or
/// `android_push_preview` is on for the
/// caller (the page itself also offers the undo of a setting whose flag went
/// off, from Settings > Privacy and safety). With `groups`, the page is also
/// where New group lives.
class MessageSettingsAction extends StatelessWidget {
  const MessageSettingsAction({super.key});

  @override
  Widget build(BuildContext context) {
    final on =
        isFeatureEnabled(context, kFeatureReadReceipts) ||
        isFeatureEnabled(context, kFeatureDmPolicy) ||
        isFeatureEnabled(context, kFeatureGroups) ||
        isFeatureEnabled(context, kFeatureAndroidPushPreview);
    if (!on) return const SizedBox.shrink();
    void open() => context.push(AppRouter.messageSettingsPath);
    // The shared header action, at every width.
    return AppRoundAction(
      icon: DzIcons.gear,
      tooltip: kMessageSettingsTitle,
      onPressed: open,
    );
  }
}
