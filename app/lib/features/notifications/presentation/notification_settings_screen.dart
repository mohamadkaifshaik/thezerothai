import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/layout/settings_phone_style.dart';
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
        child: NotificationSettingsBody(phoneArtboard: phone),
      ),
    );
    final ink = SettingsPhoneStyle.ink(context);
    final background = SettingsPhoneStyle.background(context);
    return Scaffold(
      backgroundColor: phone ? background : null,
      appBar: phone
          ? AppBar(
              toolbarHeight:
                  77 +
                  (MediaQuery.textScalerOf(context).scale(22) - 22).clamp(
                    0.0,
                    double.infinity,
                  ),
              automaticallyImplyLeading: false,
              backgroundColor: background,
              foregroundColor: ink,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              centerTitle: false,
              leadingWidth: 52,
              titleSpacing: 6,
              shape: Border(
                bottom: BorderSide(
                  color: SettingsPhoneStyle.isDark(context)
                      ? Theme.of(context).colorScheme.outlineVariant
                      : AppPalette.lightContainerHighest,
                ),
              ),
              leading: Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Center(
                  child: IconButton(
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    icon: DzIcon(
                      Directionality.of(context) == TextDirection.rtl
                          ? DzIcons.chevronRight
                          : DzIcons.back,
                      size: 22,
                      strokeWidth: 2,
                      color: ink,
                    ),
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go(AppRouter.notificationsPath),
                  ),
                ),
              ),
              title: const Text(
                'Notifications',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: AppFontSize.pageTitle,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            )
          : AppBar(
              // The tablet layout with nothing to pop: up to Notifications.
              leading: settingsUpButton(
                context,
                settingsUpLocation(AppRouter.notificationSettingsPath),
              ),
              title: const Text(kNotificationSettingsTitle),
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
  const NotificationSettingsBody({super.key, this.phoneArtboard = false});

  final bool phoneArtboard;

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
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(notificationPrefsErrorMessage(state.error!)),
              ),
            );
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
      phoneArtboard ? AppSpacing.md : 0,
      phoneArtboard ? 0 : AppSpacing.md,
      phoneArtboard ? AppSpacing.md : 0,
      AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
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
          icon: phoneArtboard ? null : _icon(group),
          title: group.label,
          subtitle: group.description,
          subtitleMaxLines: null,
          toggled: prefs.isOn(group),
          busy: state.saving == group,
          onTap: state.busy
              ? null
              : () => cubit.setGroup(group, on: !prefs.isOn(group)),
        );
        final sections = <(String, List<NotificationPrefsGroup>)>[
          (
            'Plans',
            groups.where((g) => g == NotificationPrefsGroup.plans).toList(),
          ),
          (
            'Posts & People',
            groups
                .where(
                  (g) =>
                      g != NotificationPrefsGroup.plans &&
                      g != NotificationPrefsGroup.messages,
                )
                .toList(),
          ),
          (
            'Messages',
            groups.where((g) => g == NotificationPrefsGroup.messages).toList(),
          ),
        ];
        return ListView(
          padding: padding,
          children: [
            // On every layout: a tablet or desktop with push blocked by the
            // OS needs the hint as much as a phone.
            Padding(
              // The list has no side padding off phones: the groups inset
              // themselves.
              padding: phoneArtboard
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: const _DevicePermissionBanner(),
            ),
            if (phoneArtboard)
              for (final (title, section) in sections)
                if (section.isNotEmpty)
                  SettingsGroup(
                    title: title,
                    style: SettingsGroupStyle.phone,
                    rows: section.map(row).toList(),
                  ),
            if (!phoneArtboard)
              SettingsGroup(
                title: kPushNotificationsHeader,
                rows: groups.map(row).toList(),
              ),
            NotificationScheduleSection(
              state: state,
              phoneArtboard: phoneArtboard,
            ),
            _SocialPreviewsSection(phoneArtboard: phoneArtboard),
            if (!phoneArtboard) const _Note(),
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
  const _SocialPreviewsSection({required this.phoneArtboard});

  final bool phoneArtboard;

  @override
  Widget build(BuildContext context) {
    final cubit = maybeReadSocialPreviewsCubit(context);
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<SocialPreviewsCubit, bool>(
      builder: (context, enabled) {
        final rows = [
          SettingsRow(
            icon: phoneArtboard ? null : Icons.visibility_outlined,
            title: 'Show activity previews',
            subtitle: 'Show names and actions on social banners. Encrypted direct messages always stay private.',
            subtitleMaxLines: null,
            toggled: enabled,
            onTap: () => unawaited(cubit.setEnabled(!enabled)),
          ),
        ];
        return phoneArtboard
            ? SettingsGroup(
                title: 'Privacy',
                style: SettingsGroupStyle.phone,
                rows: rows,
              )
            : SettingsGroup(title: 'Privacy', rows: rows);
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
    final theme = Theme.of(context);
    final dark = SettingsPhoneStyle.isDark(context);
    final ink = SettingsPhoneStyle.ink(context);
    final canRequest = push.permission == PushPermission.notDetermined;
    final optIn = context.read<PushOptInCubit?>();
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dark
            ? theme.colorScheme.surfaceContainerHigh
            : AppPalette.warningSurfaceLight,
        borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DzIcon(
            DzIcons.bellOff,
            size: 22,
            strokeWidth: 2,
            color: dark ? AppPalette.amberOnDark : AppPalette.amberOnLight,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifications are off in your device settings',
                  style: SettingsPhoneStyle.title(context)
                      .copyWith(fontSize: AppFontSize.body),
                ),
                const SizedBox(height: 2),
                Text(
                  'Turn them on to hear about plan requests and replies.',
                  style: SettingsPhoneStyle.subtitle(context).copyWith(
                    fontSize: AppFontSize.small,
                    color: dark
                        ? theme.colorScheme.onSurfaceVariant
                        : AppPalette.settingsSectionInk,
                  ),
                ),
                if (canRequest) ...[
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      backgroundColor: ink,
                      foregroundColor: SettingsPhoneStyle.background(context),
                      textStyle: const TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: AppFontSize.label,
                        fontWeight: FontWeight.w700,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: push.canPrompt
                        ? (optIn?.turnOn ?? context.read<PushCubit>().enable)
                        : null,
                    child: const Text('Turn on'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Text(
        kPushNotificationsNote,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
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
