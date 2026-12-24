import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../messages/groups/groups_feature_flag.dart';
import '../../messages/presentation/widgets/messaging_access_builder.dart';
import '../../messages/domain/messaging_feature_flag.dart'
    show kFeatureAndroidPushPreview;
import '../../messages/domain/messaging_feature_gate.dart';
import '../../notifications/data/message_preview_setting.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../onboarding/presentation/bloc/onboarding_state.dart';
import '../domain/message_privacy.dart';
import 'bloc/message_privacy_cubit.dart';
import 'message_settings_messages.dart';
import 'settings_up.dart';
import 'widgets/message_privacy_rows.dart';

/// Settings > Message settings (`/settings/messages`, also the Messages
/// gear): "Who can message you" (F9), read receipts (F3) and being added to
/// groups, and what a notification shows, each by its own rule (flag, or the
/// undo rule while it is set). With none, a "not available" line. 0 RPCs to
/// open: the values are the server's answer already in
/// [MessagePrivacyScope]'s store.
class MessageSettingsScreen extends StatelessWidget {
  const MessageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppPageBar(
        title: kMessageSettingsTitle,
        onBack: () => leaveSettingsLeaf(context, AppRouter.messageSettingsPath),
      ),
      body: SafeArea(
        // The floating bar overlays the page: the content scrolls behind it and
        // ends with the bar's inset.
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            // 680 on the tablet layout (the readable column), else 600.
            constraints: BoxConstraints(
              maxWidth: ShellGeometry.readableMaxWidth(context),
            ),
            child: MessagePrivacyScope(
              child: MessagingAccessBuilder(
                builder: (context, access) => _body(context, access),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, MessagingAccess access) {
    final messagingOn = access == MessagingAccess.full;
    final visible = MessagePrivacyVisibility.of(
      context,
      messagingOn: messagingOn,
    );
    final canPreview =
        messagingOn &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        context.read<MessagePreviewSetting?>() != null &&
        isFeatureEnabled(context, kFeatureAndroidPushPreview);
    if (!visible.any) {
      // A flag is on but this session has no server answer yet (a refresh
      // running, or failed): a placeholder or the error, never "not
      // available" (R4 review UX 2).
      final flagOn =
          isFeatureEnabled(context, kFeatureReadReceipts) ||
          isFeatureEnabled(context, kFeatureDmPolicy) ||
          isFeatureEnabled(context, kFeatureGroups);
      final waiting =
          context.select<MessagePrivacyCubit?, bool>(
            (cubit) => cubit != null && cubit.state.confirmed == null,
          ) &&
          flagOn;
      if (waiting) {
        final onboarding = context.watch<OnboardingBloc>().state;
        final failed =
            onboarding.refreshFailed ||
            onboarding.status == OnboardingStatus.error;
        return ListView(
          padding: EdgeInsets.only(
            top: AppSpacing.md,
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (failed)
              AppErrorView(
                error:
                    onboarding.error ??
                    const NetworkException("Couldn't load your settings."),
                onRetry: () => context.read<OnboardingBloc>().add(
                  const OnboardingRefreshRequested(),
                ),
              )
            else
              const SettingsGroupPlaceholder(
                rows: 2,
                semanticsLabel: kMessageSettingsLoading,
              ),
          ],
        );
      }
      if (!canPreview) {
        return ListView(
          padding:
              const EdgeInsets.all(AppSpacing.md) + shellBottomInsets(context),
          children: const [
            HeadlineMessage(
              title: kMessageSettingsUnavailableTitle,
              body: kMessageSettingsUnavailableBody,
            ),
          ],
        );
      }
    }
    return ListView(
      padding: EdgeInsets.only(
        top: AppSpacing.md,
        bottom: MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (visible.whoCanMessage)
          WhoCanMessageGroup(
            followingAllowed:
                messagingOn && isFeatureEnabled(context, kFeatureDmPolicy),
          ),
        if (visible.readReceipts || visible.groupAdds)
          SettingsGroup(
            title: kInYourChatsTitle,
            rows: [
              if (visible.readReceipts) const ReadReceiptsRow(),
              if (visible.groupAdds) const GroupAddsRow(),
            ],
          ),
        if (canPreview)
          SettingsGroup(
            title: kLockScreenTitle,
            rows: const [_MessagePreviewsRow()],
          ),
      ],
    );
  }
}

/// "Show message preview": this phone's own choice.
class _MessagePreviewsRow extends StatelessWidget {
  const _MessagePreviewsRow();

  @override
  Widget build(BuildContext context) {
    final setting = context.read<MessagePreviewSetting>();
    return ValueListenableBuilder<bool>(
      valueListenable: setting.on,
      builder: (context, on, _) => SettingsRow(
        key: const ValueKey('message-settings-previews'),
        icon: Icons.notifications_outlined,
        title: kMessagePreviewsTitle,
        subtitle: messagePreviewsSubtitle(on: on),
        toggled: on,
        onTap: () async {
          final messenger = ScaffoldMessenger.of(context);
          try {
            await setting.choose(on: !on);
          } on Object catch (_) {
            messenger.showAppSnack(kMessagePreviewsFailed);
          }
        },
      ),
    );
  }
}
