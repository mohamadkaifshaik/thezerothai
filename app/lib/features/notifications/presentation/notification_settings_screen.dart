import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../../messages/domain/messaging_feature_gate.dart';
import '../../messages/presentation/widgets/messaging_access_builder.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../settings/presentation/settings_up.dart';
import '../data/notifications_repository.dart';
import '../data/push_messaging.dart';
import '../domain/notification_prefs.dart';
import '../domain/notifications_feature_flag.dart';
import 'bloc/notification_prefs_cubit.dart';
import 'bloc/push_cubit.dart';
import 'bloc/push_opt_in_cubit.dart';
import 'bloc/social_previews_cubit.dart';
import 'notification_schedule_section.dart';
import 'notification_settings_messages.dart';

/// Whether the push preferences can be used: `notifications` and
/// `notification_prefs` both on for the caller (the RPCs need both).
bool notificationPrefsEnabled(BuildContext context) =>
    isFeatureEnabled(context, kFeatureNotifications) &&
    isFeatureEnabled(context, kFeatureNotificationPrefs);

/// Settings > Notification settings (`/settings/notifications`, also the
/// Notifications gear). The router sends it to Settings unless
/// [notificationPrefsEnabled].
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final body = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: ShellGeometry.readableMaxWidth(context),
        ),
        child: NotificationSettingsBody(),
      ),
    );
    return Scaffold(
      appBar: AppPageBar(
        title: kNotificationSettingsTitle,
        onBack: () => context.canPop()
            ? context.pop()
            : context.go(
                phone
                    ? AppRouter.notificationsPath
                    : settingsUpLocation(AppRouter.notificationSettingsPath),
              ),
      ),
      body: SafeArea(
        // The floating bar overlays the page: the content scrolls behind it and
        // ends with the bar's inset.
        bottom: false,
        child: body,
      ),
    );
  }
}

/// The push switches (F6), one per group, as a scrolling list: the leaf page
/// and the tablet Notifications category both show it.
///
/// One `GetNotificationPrefs` when it opens (none while the flags are off).
/// Plans shows with `beacons` on, Communities with `communities` on,
/// Messages while Messages is fully usable;
/// a hidden group keeps its stored value (every save sends all of them).
class NotificationSettingsBody extends StatelessWidget {
  const NotificationSettingsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = context.read<NotificationsRepository?>();
    final uid = context.select((AuthBloc bloc) => bloc.state.user?.uid);
    if (repository == null ||
        uid == null ||
        uid.isEmpty ||
        !notificationPrefsEnabled(context)) {
      return const _Unavailable();
    }
    return BlocProvider<NotificationPrefsCubit>(
      // One cubit per account (security review M1): a switch of account
      // with the page open builds a fresh one that loads the new account's
      // values; the old one's answers and saves are dropped.
      key: ValueKey(uid),
      create: (context) {
        final onboarding = context.read<OnboardingBloc>();
        final auth = context.read<AuthBloc>();
        final cubit = NotificationPrefsCubit(
          repository: repository,
          uid: uid,
          currentUid: () => auth.state.user?.uid,
          onFeatureDisabled: () =>
              onboarding.add(const OnboardingRefreshRequested()),
        );
        unawaited(cubit.load());
        return cubit;
      },
      child: BlocConsumer<NotificationPrefsCubit, NotificationPrefsState>(
        listenWhen: (before, after) =>
            after.error != null && before.serial != after.serial,
        listener: (context, state) {
          showAppSnack(context, notificationPrefsErrorMessage(state.error!));
        },
        builder: (context, state) => MessagingAccessBuilder(
          builder: (context, access) => _content(context, state, access),
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    NotificationPrefsState state,
    MessagingAccess access,
  ) {
    final groups = [
      for (final group in NotificationPrefsGroup.values)
        if (switch (group) {
          NotificationPrefsGroup.plans => isFeatureEnabled(
            context,
            kFeatureBeacons,
          ),
          NotificationPrefsGroup.communities => isFeatureEnabled(
            context,
            kFeatureCommunities,
          ),
          NotificationPrefsGroup.messages => access == MessagingAccess.full,
          _ => true,
        })
          group,
    ];
    final padding = EdgeInsets.fromLTRB(
      0,
      AppSpacing.md,
      0,
      MediaQuery.paddingOf(context).bottom,
    );
    final prefs = state.prefs;
    switch (state.status) {
      case NotificationPrefsStatus.unavailable:
        return const _Unavailable();
      case NotificationPrefsStatus.failed:
        return ListView(
          padding: padding,
          children: [
            AppErrorView(
              error: state.loadError!,
              onRetry: context.read<NotificationPrefsCubit>().load,
            ),
          ],
        );
      case NotificationPrefsStatus.loading:
      case NotificationPrefsStatus.ready:
        if (prefs == null) {
          return ListView(
            padding: padding,
            children: [
              SettingsGroupPlaceholder(
                title: kPushNotificationsHeader,
                rows: groups.length,
                semanticsLabel: 'Loading notification settings',
              ),
            ],
          );
        }
        final cubit = context.read<NotificationPrefsCubit>();
        Widget row(NotificationPrefsGroup group) => SettingsRow(
          icon: _icon(group),
          title: group.label,
          subtitle: group.description,
          toggled: prefs.isOn(group),
          busy: state.saving == group,
          onTap: state.busy
              ? null
              : () => cubit.setGroup(group, on: !prefs.isOn(group)),
        );
        return ListView(
          padding: padding,
          children: [
            // On every layout: a tablet or desktop with push blocked by the
            // OS needs the hint as much as a phone.
            const _DevicePermissionBanner(),
            NotificationScheduleSection(state: state),
            SettingsGroup(
              title: kPushNotificationsHeader,
              rows: groups.map(row).toList(),
            ),
            const _SocialPreviewsSection(),
          ],
        );
    }
  }

  static IconData _icon(NotificationPrefsGroup group) => switch (group) {
    NotificationPrefsGroup.plans => Icons.event_outlined,
    NotificationPrefsGroup.mentionsReplies => Icons.alternate_email,
    NotificationPrefsGroup.likesReposts => Icons.favorite_border,
    NotificationPrefsGroup.followers => Icons.person_add_alt,
    NotificationPrefsGroup.communities => Icons.groups_outlined,
    NotificationPrefsGroup.messages => Icons.mail_outline,
  };
}

class _SocialPreviewsSection extends StatelessWidget {
  const _SocialPreviewsSection();

  @override
  Widget build(BuildContext context) {
    final cubit = maybeReadSocialPreviewsCubit(context);
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<SocialPreviewsCubit, bool>(
      builder: (context, enabled) {
        return SettingsGroup(
          title: kLockScreenHeader,
          rows: [
            SettingsRow(
              icon: Icons.visibility_outlined,
              title: kActivityPreviewsTitle,
              subtitle: kActivityPreviewsSubtitle,
              toggled: enabled,
              onTap: () => unawaited(cubit.setEnabled(!enabled)),
            ),
          ],
        );
      },
    );
  }
}

class _DevicePermissionBanner extends StatelessWidget {
  const _DevicePermissionBanner();

  @override
  Widget build(BuildContext context) {
    final push = context.select<PushCubit?, PushState?>(
      (cubit) => cubit?.state,
    );
    if (push == null ||
        !push.supported ||
        !push.permissionKnown ||
        push.permission == PushPermission.granted) {
      return const SizedBox.shrink();
    }
    final cubit = context.read<PushCubit>();
    final optIn = context.read<PushOptInCubit?>();
    final turnOn = switch (push.permission) {
      PushPermission.notDetermined =>
        push.canPrompt ? (optIn?.turnOn ?? cubit.enable) : null,
      _ => cubit.canOpenSettings ? cubit.openSettings : null,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, 18),
      child: AppNote(
        kPushBlocked,
        tone: AppNoteTone.warning,
        action: turnOn == null
            ? null
            : AppPillButton(
                label: kPushBlockedAction,
                variant: AppButtonVariant.navy,
                compact: true,
                onPressed: turnOn,
              ),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.md),
    children: const [
      HeadlineMessage(
        title: kNotificationSettingsUnavailableTitle,
        body: kNotificationSettingsUnavailableBody,
      ),
    ],
  );
}
