import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/primitives/overlays/sheet_option_row.dart';
import '../domain/notification_prefs.dart';
import 'bloc/notification_prefs_cubit.dart';
import 'notification_settings_messages.dart';

/// The pause lengths offered, in the order shown.
const kNotificationPauseChoices = <(String, Duration)>[
  ('For 1 hour', Duration(hours: 1)),
  ('For 8 hours', Duration(hours: 8)),
  ('For 1 day', Duration(days: 1)),
  ('For 1 week', Duration(days: 7)),
];

/// Pause and quiet hours (P1-9): when push stays silent. Rows still arrive
/// in the Notifications list either way, so nothing is lost.
///
/// - Pause: a sheet of lengths (and Resume while paused).
/// - Quiet hours: a switch (on starts at 22:00 to 07:00) and, while on, a
///   start and an end row that open the time picker. The window is saved in
///   the device's current UTC offset ([fixedOffsetZone]).
class NotificationScheduleSection extends StatelessWidget {
  const NotificationScheduleSection({
    super.key,
    required this.state,
    required this.phoneArtboard,
    this.now,
  });

  final NotificationPrefsState state;
  final bool phoneArtboard;

  /// The clock, for tests.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final prefs = state.prefs;
    if (prefs == null) return const SizedBox.shrink();
    final cubit = context.read<NotificationPrefsCubit>();
    final clock = now ?? DateTime.now;
    final at = clock();
    final paused = prefs.pausedAt(at);
    final quiet = prefs.quietHours;
    final enabled = !state.busy;
    final localizations = MaterialLocalizations.of(context);
    String time(int minute) => localizations.formatTimeOfDay(
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    Future<void> pickTime({required bool start}) async {
      final current = quiet!;
      final minute = start ? current.startMinute : current.endMinute;
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
        helpText: start ? kQuietHoursStartsPicker : kQuietHoursEndsPicker,
      );
      if (picked == null) return;
      final value = picked.hour * 60 + picked.minute;
      await cubit.setQuietHours(
        QuietHours(
          startMinute: start ? value : current.startMinute,
          endMinute: start ? current.endMinute : value,
          timeZone: fixedOffsetZone(clock().timeZoneOffset),
        ),
      );
    }

    final rows = <Widget>[
      SettingsRow(
        icon: phoneArtboard ? null : Icons.notifications_paused_outlined,
        title: kPauseNotificationsTitle,
        subtitle: paused
            ? pausedUntilLabel(context, prefs.pausedUntil!, at)
            : kPauseNotificationsOff,
        subtitleMaxLines: null,
        onTap: enabled
            ? () => unawaited(_choosePause(context, cubit, paused: paused))
            : null,
      ),
      SettingsRow(
        icon: phoneArtboard ? null : Icons.bedtime_outlined,
        title: kQuietHoursTitle,
        subtitle: kQuietHoursSubtitle,
        subtitleMaxLines: null,
        toggled: quiet != null,
        onTap: enabled
            ? () => unawaited(
                cubit.setQuietHours(
                  quiet != null
                      ? null
                      : QuietHours.night(fixedOffsetZone(at.timeZoneOffset)),
                ),
              )
            : null,
      ),
      if (quiet != null) ...[
        SettingsRow(
          icon: phoneArtboard ? null : Icons.schedule,
          title: kQuietHoursStarts,
          subtitle: time(quiet.startMinute),
          onTap: enabled ? () => unawaited(pickTime(start: true)) : null,
        ),
        SettingsRow(
          icon: phoneArtboard ? null : Icons.schedule,
          title: kQuietHoursEnds,
          subtitle: time(quiet.endMinute),
          onTap: enabled ? () => unawaited(pickTime(start: false)) : null,
        ),
      ],
    ];
    return SettingsGroup(
      title: kScheduleHeader,
      style: phoneArtboard
          ? SettingsGroupStyle.phone
          : SettingsGroupStyle.plain,
      rows: rows,
    );
  }

  Future<void> _choosePause(
    BuildContext context,
    NotificationPrefsCubit cubit, {
    required bool paused,
  }) async {
    final choice = await showAppSheet<Duration?>(
      context: context,
      semanticLabel: kPauseNotificationsTitle,
      material: const MaterialSheetOptions(
        useRootNavigator: true,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
      ),
      builder: (sheet) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  kPauseNotificationsTitle,
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
              ),
            ),
            for (final (label, duration) in kNotificationPauseChoices)
              SheetOptionRow(
                icon: Icons.notifications_paused_outlined,
                label: label,
                onTap: () => Navigator.of(sheet).pop(duration),
              ),
            if (paused)
              SheetOptionRow(
                icon: Icons.notifications_active_outlined,
                label: kResumeNotifications,
                onTap: () => Navigator.of(sheet).pop(Duration.zero),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (choice == null) return;
    await cubit.setPause(
      choice == Duration.zero ? null : choice,
      now: (now ?? DateTime.now)(),
    );
  }
}

/// "Paused until 14:30", "Paused until tomorrow, 14:30" or "Paused until
/// 24 Dec, 14:30", in the device's local time.
String pausedUntilLabel(BuildContext context, DateTime until, DateTime now) {
  final localizations = MaterialLocalizations.of(context);
  final local = until.toLocal();
  final today = DateUtils.dateOnly(now.toLocal());
  final day = DateUtils.dateOnly(local);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final days = day.difference(today).inDays;
  final when = switch (days) {
    0 => time,
    1 => 'tomorrow, $time',
    _ => '${localizations.formatShortMonthDay(local)}, $time',
  };
  return 'Paused until $when';
}
