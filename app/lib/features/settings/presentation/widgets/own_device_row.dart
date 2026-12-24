import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../../messages/presentation/e2ee/encryption_copy.dart';

/// One of the user's own devices (R4, K5, R17). Shows dates and differences only: never an id or a key. The one
/// exception is a held device's verification code (Keys audit K-5), shown while it is held, on the held device and on
/// the device that approves it, so the user can check they match.
///
/// - This device: "This phone" with the pill [kDeviceThisTitle], and "Added {date}" (or [kDeviceNotSetUp] when it is neither in the directory
///   nor in a conversation); no Remove (signing out removes it).
/// - Another device: "Device added {date}" and "Last active {relative}", or [kDeviceInactive] (not used, never
///   "removed", still removable).
/// - In conversations but not in the directory: a danger pill and a note; no Remove (the pipeline removes it).
/// - In the directory but in no conversation: a neutral pill.
/// With [directoryKnown] false the server list could not be read, so "not in your device list" and "not set up" are
/// unknowable: no pill, no note and no [kDeviceNotSetUp] then.
/// Remove is a text button of its own, 48 dp, shown when [onRemove] is set; [removing] swaps it for a progress indicator
/// (a disabled, non-announcing node under the same label).
class OwnDeviceRow extends StatelessWidget {
  const OwnDeviceRow({
    super.key,
    required this.device,
    required this.now,
    this.directoryKnown = true,
    this.onRemove,
    this.removing = false,
    this.onApprove,
    this.approving = false,
  });

  final OwnDevice device;
  final DateTime now;
  final bool directoryKnown;
  final VoidCallback? onRemove;
  final bool removing;

  /// The new-device hold (audit P1-14): Approve, shown for another device
  /// still held when set; [approving] shows it busy.
  final VoidCallback? onApprove;
  final bool approving;

  /// The local date and time the hold ends, e.g. "on Dec 14 at 9:30 AM".
  static String _when(DateTime at) {
    final local = at.toLocal();
    return 'on ${formatDay(local)} at '
        '${DateFormat.jm().format(local)}';
  }

  @override
  Widget build(BuildContext context) {
    final addedAt = device.addedAt;
    final date = addedAt == null ? '' : formatDayNear(addedAt, now);
    final unlisted =
        directoryKnown && !device.inDirectory && device.inConversations;
    final notJoined =
        directoryKnown && device.inDirectory && !device.inConversations;
    final String title;
    final String? subtitle;
    final heldUntil = device.heldUntil;
    final held = heldUntil != null && heldUntil.isAfter(now);
    if (device.thisDevice) {
      title = 'This ${deviceNoun(context)}';
      subtitle = held
          ? deviceThisHeldSubtitle(_when(heldUntil))
          : directoryKnown && !device.inDirectory && !device.inConversations
          ? kDeviceNotSetUp
          : (addedAt == null ? null : deviceAddedSubtitle(date));
    } else {
      title = ownDeviceTitle(device, now);
      final lastSeen = device.lastSeenAt;
      subtitle = held
          ? deviceHeldSubtitle(_when(heldUntil))
          : device.inactive
          ? kDeviceInactive
          : (lastSeen == null
                ? null
                : deviceLastActive(formatRelativeTimeSpoken(lastSeen, now)));
    }
    final showApprove =
        held && !device.thisDevice && (onApprove != null || approving);
    final pill = unlisted
        ? const AppStatusPill(
            label: kDeviceUnlistedPill,
            tone: AppStatusTone.danger,
          )
        : device.thisDevice
        ? const AppStatusPill(label: kDeviceThisTitle, tone: AppStatusTone.info)
        : notJoined && !held
        ? const AppStatusPill(label: kDeviceNotJoinedPill)
        : null;
    final remove = removing
        ? Semantics(
            container: true,
            button: true,
            enabled: false,
            label: deviceRemoveLabel(date),
            excludeSemantics: true,
            child: const SizedBox.square(
              dimension: AppSpacing.minTapTarget,
              child: Center(child: AppSpinner()),
            ),
          )
        : onRemove == null
        ? null
        : Semantics(
            container: true,
            button: true,
            label: deviceRemoveLabel(date),
            excludeSemantics: true,
            onTap: onRemove,
            child: AppPillButton(
              label: kDeviceRemoveAction,
              variant: AppButtonVariant.text,
              onPressed: onRemove,
            ),
          );
    final approve = showApprove
        ? Semantics(
            container: true,
            button: true,
            enabled: onApprove != null && !approving,
            label: deviceApproveLabel(date),
            excludeSemantics: true,
            onTap: approving ? null : onApprove,
            child: AppPillButton(
              label: kDeviceApproveAction,
              compact: true,
              busy: approving,
              onPressed: approving ? null : onApprove,
            ),
          )
        : null;
    final row = SettingsRow(
      icon: device.thisDevice
          ? Icons.smartphone_outlined
          : Icons.devices_other_outlined,
      title: title,
      subtitle: subtitle,
      // A pill with something to press beside it stands under the words.
      value: remove == null ? pill : null,
    );
    final code = held ? device.code : null;
    final notes = [
      if (remove != null && pill != null) pill,
      if (code != null)
        _Note(
          device.thisDevice ? deviceThisCodeLine(code) : deviceCodeLine(code),
        ),
      if (unlisted) const _Note(kDeviceUnlistedNote),
      // Two actions do not fit beside the words.
      if (approve != null) Wrap(children: [approve, ?remove]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (remove == null || approve != null)
          row
        else
          Row(
            children: [
              Expanded(child: row),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: remove,
              ),
            ],
          ),
        if (notes.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: SettingsRow.inset + SettingsRow.tile + SettingsRow.gap,
              end: SettingsRow.inset,
              bottom: 10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: notes,
            ),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// What this device is, in a sentence: "phone", "tablet", "browser".
String deviceNoun(BuildContext context) => kIsWeb
    ? 'browser'
    : switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS =>
          MediaQuery.sizeOf(context).shortestSide < AppBreakpoints.mobile
              ? 'phone'
              : 'tablet',
        _ => 'device',
      };

/// How another device of the person is named: they have no names, only dates.
String ownDeviceTitle(OwnDevice device, DateTime now) =>
    switch (device.addedAt) {
      final at? => deviceAddedTitle(formatDayNear(at, now)),
      null => kDeviceUnknownDate,
    };
