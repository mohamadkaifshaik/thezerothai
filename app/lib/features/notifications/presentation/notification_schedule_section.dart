import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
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
/// Each is one row with what is set now.
/// - Pause: a sheet of lengths (and Resume while paused).
/// - Quiet hours: a sheet with a switch (on starts at 22:00 to 07:00) and,
///   while on, a start and an end row that open the time picker. The window is saved in
///   the device's current UTC offset ([fixedOffsetZone]).
class NotificationScheduleSection extends StatelessWidget {
  const NotificationScheduleSection({super.key, required this.state, this.now});

  final NotificationPrefsState state;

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
    return SettingsGroup(
      title: kScheduleHeader,
      rows: [
        SettingsRow(
          icon: DzIcons.bellOff,
          title: kPauseNotificationsTitle,
          value: Text(
            paused
                ? pausedUntilLabel(context, prefs.pausedUntil!, at)
                : kNotificationsOff,
          ),
          onTap: enabled
              ? () => unawaited(_choosePause(context, cubit, paused: paused))
              : null,
        ),
        SettingsRow(
          icon: DzIcons.clock,
          title: kQuietHoursTitle,
          subtitle: kQuietHoursSubtitle,
          value: Text(
            quiet == null
                ? kNotificationsOff
                : '${_time(context, quiet.startMinute)} to '
                      '${_time(context, quiet.endMinute)}',
          ),
          onTap: enabled
              ? () => unawaited(_openQuietHours(context, cubit))
              : null,
        ),
      ],
    );
  }

  /// "10 PM" on the hour, else "10:30 PM"; "22:00" on a 24-hour device.
  static String _time(BuildContext context, int minute) =>
      MaterialLocalizations.of(context)
          .formatTimeOfDay(
            TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          )
          .replaceFirst(RegExp(r':00(?=\s?[AP]M$)'), '');

  Future<void> _openQuietHours(
    BuildContext context,
    NotificationPrefsCubit cubit,
  ) => showAppSheet<void>(
    context: context,
    semanticLabel: kQuietHoursTitle,
    material: const MaterialSheetOptions(
      useRootNavigator: true,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
    ),
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _QuietHoursSheet(clock: now ?? DateTime.now),
    ),
  );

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

/// The quiet hours: on or off, and while on when they start and end.
class _QuietHoursSheet extends StatelessWidget {
  const _QuietHoursSheet({required this.clock});

  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NotificationPrefsCubit>();
    final state = context.watch<NotificationPrefsCubit>().state;
    final quiet = state.prefs?.quietHours;
    final enabled = !state.busy;
    final zone = fixedOffsetZone(clock().timeZoneOffset);

    Future<void> pickTime(QuietHours current, {required bool start}) async {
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
          timeZone: zone,
        ),
      );
    }

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: SettingsGroup(
          rows: [
            SettingsRow(
              icon: DzIcons.clock,
              title: kQuietHoursTitle,
              subtitle: kQuietHoursSubtitle,
              toggled: quiet != null,
              onTap: enabled
                  ? () => unawaited(
                      cubit.setQuietHours(
                        quiet == null ? QuietHours.night(zone) : null,
                      ),
                    )
                  : null,
            ),
            if (quiet != null)
              for (final start in const [true, false])
                SettingsRow(
                  icon: DzIcons.clock,
                  title: start ? kQuietHoursStarts : kQuietHoursEnds,
                  value: Text(
                    NotificationScheduleSection._time(
                      context,
                      start ? quiet.startMinute : quiet.endMinute,
                    ),
                  ),
                  onTap: enabled
                      ? () => unawaited(pickTime(quiet, start: start))
                      : null,
                ),
          ],
        ),
      ),
    );
  }
}

/// "Until 14:30", "Until tomorrow, 14:30" or "Until 24 Dec, 14:30", in the
/// device's local time.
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
  return 'Until $when';
}
