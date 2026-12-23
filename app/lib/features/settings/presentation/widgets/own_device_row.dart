import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../../messages/presentation/e2ee/encryption_copy.dart';
import '../../../messages/presentation/history/message_history_sheet.dart'
    show kHistoryTitle;

/// One of the user's own devices (R4, K5, R17). Shows dates and differences only: never an id or a key. The one
/// exception is a held device's verification code (Keys audit K-5), shown while it is held, on the held device and on
/// the device that approves it, so the user can check they match.
///
/// - This device: [kDeviceThisTitle] and "Added {date}" (or [kDeviceNotSetUp] when it is neither in the directory
///   nor in a conversation); no Remove (signing out removes it).
/// - Another device: "Device added {date}" and "Last active {relative}", or [kDeviceInactive] (not used, never
///   "removed", still removable).
/// - In conversations but not in the directory: a danger pill and a note; no Remove (the pipeline removes it).
/// - In the directory but in no conversation: a neutral pill.
/// With [directoryKnown] false the server list could not be read, so "not in your device list" and "not set up" are
/// unknowable: no pill, no note and no [kDeviceNotSetUp] then.
/// Remove is a separate 48 dp button, shown when [onRemove] is set; [removing] swaps it for a progress indicator
/// (a disabled, non-announcing node under the same label).
class OwnDeviceRow extends StatelessWidget {
  static const _phoneIcon = DzIconData([DzPathShape('M7 2h10v20H7zM11 18h2')]);
  static const _computerIcon = DzIconData([
    DzPathShape('M4 5h16v10H4zM2 19h20'),
  ]);
  const OwnDeviceRow({
    super.key,
    required this.device,
    required this.now,
    this.directoryKnown = true,
    this.onRemove,
    this.removing = false,
    this.phone = false,
    this.onApprove,
    this.approving = false,
    this.onHistory,
  });

  final OwnDevice device;
  final DateTime now;
  final bool directoryKnown;
  final VoidCallback? onRemove;
  final bool removing;
  final bool phone;

  /// The new-device hold (audit P1-14): Approve, shown for another device
  /// still held when set; [approving] shows it busy.
  final VoidCallback? onApprove;
  final bool approving;

  /// Opens the message history between this device and [device] (messages plan
  /// P3.1); null where that is not possible.
  final VoidCallback? onHistory;

  /// The local date and time the hold ends, e.g. "on Dec 14 at 9:30 AM".
  static String _when(DateTime at) {
    final local = at.toLocal();
    return 'on ${formatDay(local)} at '
        '${DateFormat.jm().format(local)}';
  }

  static String _date(DateTime at) => formatFullDay(at);

  @override
  Widget build(BuildContext context) {
    final addedAt = device.addedAt;
    final date = addedAt == null ? '' : _date(addedAt);
    final unlisted =
        directoryKnown && !device.inDirectory && device.inConversations;
    final notJoined =
        directoryKnown && device.inDirectory && !device.inConversations;
    final String title;
    final String? subtitle;
    final heldUntil = device.heldUntil;
    final held = heldUntil != null && heldUntil.isAfter(now);
    if (device.thisDevice) {
      title = kDeviceThisTitle;
      subtitle = held
          ? deviceThisHeldSubtitle(_when(heldUntil))
          : directoryKnown && !device.inDirectory && !device.inConversations
          ? kDeviceNotSetUp
          : (addedAt == null ? null : deviceAddedSubtitle(date));
    } else {
      title = addedAt == null ? kDeviceUnknownDate : deviceAddedTitle(date);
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
        : notJoined && !held
        ? const AppStatusPill(label: kDeviceNotJoinedPill)
        : null;
    final canRemove = onRemove != null || removing;
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final icon = device.thisDevice
        ? Icons.smartphone_outlined
        : Icons.devices_other_outlined;
    return Padding(
      padding: phone
          ? const EdgeInsets.fromLTRB(14, 8, 14, 8)
          : EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: phone ? 48 : 0),
            child: Row(
              children: [
                Expanded(
                  child: phone
                      ? Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppPalette.drawerTileTeal,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: DzIcon(
                                device.thisDevice ? _phoneIcon : _computerIcon,
                                size: 20,
                                color: AppPalette.tealText,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontSize: AppFontSize.body,
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  if (subtitle != null)
                                    Text(
                                      subtitle,
                                      style: TextStyle(
                                        fontSize: AppFontSize.small,
                                        color: light
                                            ? AppPalette.mutedOnLight
                                            : theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                      ),
                                    ),
                                  ?pill,
                                ],
                              ),
                            ),
                          ],
                        )
                      : SettingsRow(
                          icon: icon,
                          title: title,
                          subtitle: subtitle,
                          subtitleMaxLines: null,
                          value: pill,
                        ),
                ),
                if (showApprove)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Semantics(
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
                    ),
                  ),
                if (canRemove)
                  Padding(
                    padding: phone
                        ? const EdgeInsetsDirectional.only(start: 14)
                        : const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                    child: removing
                        ? Semantics(
                            container: true,
                            button: true,
                            enabled: false,
                            label: deviceRemoveLabel(date),
                            excludeSemantics: true,
                            child: const SizedBox(
                              width: AppSpacing.minTapTarget,
                              height: AppSpacing.minTapTarget,
                              child: Center(
                                child: SizedBox(
                                  width: SettingsRow.busySize,
                                  height: SettingsRow.busySize,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : Semantics(
                            container: true,
                            button: true,
                            label: deviceRemoveLabel(date),
                            excludeSemantics: true,
                            onTap: onRemove,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth: AppSpacing.minTapTarget,
                                minHeight: phone ? 0 : AppSpacing.minTapTarget,
                              ),
                              child: TextButton(
                                onPressed: onRemove,
                                style: phone
                                    ? TextButton.styleFrom(
                                        foregroundColor:
                                            theme.colorScheme.onSurface,
                                        minimumSize: const Size(0, 36),
                                        tapTargetSize:
                                            MaterialTapTargetSize.padded,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        side: const BorderSide(
                                          color: AppPalette.uiBorderOnLight,
                                          width: 1.5,
                                        ),
                                        textStyle: const TextStyle(
                                          fontFamily: AppFonts.body,
                                          fontSize: AppFontSize.small,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      )
                                    : null,
                                child: const Text(kDeviceRemoveAction),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          ),
          if (held && device.code != null)
            Padding(
              padding: phone
                  ? const EdgeInsetsDirectional.only(start: 54, top: 4)
                  : const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
              child: Text(
                device.thisDevice
                    ? deviceThisCodeLine(device.code!)
                    : deviceCodeLine(device.code!),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          if (onHistory != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: phone ? 42 : AppSpacing.xs,
                ),
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.minTapTarget),
                  ),
                  onPressed: onHistory,
                  child: const Text(kHistoryTitle),
                ),
              ),
            ),
          if (unlisted)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(
                kDeviceUnlistedNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
