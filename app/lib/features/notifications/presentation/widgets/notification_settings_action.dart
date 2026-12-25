import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../notification_settings_messages.dart';
import '../notification_settings_screen.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';

/// The gear in the Notifications header: opens Notification settings (F6).
/// Draws nothing unless `notifications` and `notification_prefs` are on.
class NotificationSettingsAction extends StatelessWidget {
  const NotificationSettingsAction({super.key});

  @override
  Widget build(BuildContext context) {
    if (!notificationPrefsEnabled(context)) return const SizedBox.shrink();
    // The shared header action, at every width.
    return AppIconButton.dz(
      icon: DzIcons.gear,
      tooltip: kNotificationSettingsTitle,
      onPressed: () => context.push(AppRouter.notificationSettingsPath),
    );
  }
}
