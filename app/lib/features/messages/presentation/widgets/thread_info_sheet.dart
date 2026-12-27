import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../domain/message_controls.dart' show kMessageTimerTitle;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_side_sheet.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../e2ee/encryption_copy.dart';
import 'chat_row_actions.dart' show ChatAction;

/// The name of the chat info sheet, and the tooltip of the button opening
/// it (the same as the phone and desktop menu's).
const kConversationInfoLabel = 'Conversation info';

/// What the chat info sheet asks the thread to do. The sheet pops it; the
/// thread runs the same flow as its menu (`Block`, `Report`, `Delete`) from
/// its own context once the sheet has closed.
enum ThreadInfoAction {
  viewProfile,
  encryption,
  timer,
  mute,
  block,
  report,
  delete,
}

/// The chat info side sheet of a conversation: it replaces the thread's info
/// menu at 600-1199dp on the tablet layout, and on a desktop split page too
/// narrow for the peer's side column (`threadInfoAsSheetAt`). Phones keep the
/// menu (ruling R-1).
///
/// - The peer's profile card: avatar, name, handle and View profile (when
///   the peer has a handle).
/// - The menu's actions, with the menu's rules: Block (graph on, a user id,
///   not already blocked), Report (`reports` on; disabled without a report
///   flow or a user id) and Delete conversation.
///
/// The shared plan (F4) and live location (its own future flag) have no client data yet; their slots collapse with no gap.
class ThreadInfoSheet extends StatelessWidget {
  const ThreadInfoSheet({
    super.key,
    required this.peer,
    required this.canBlock,
    required this.showReport,
    required this.canReport,
    this.showEncryption = false,
    this.showTimer = false,
    this.mute,
  });

  final common.AuthorSnapshot peer;
  final bool canBlock;
  final bool showReport;
  final bool canReport;

  /// The Encryption row (an encrypted thread that is not an incoming
  /// request); first in the list.
  final bool showEncryption;

  /// The Disappearing messages row (a chat the caller can write to).
  final bool showTimer;

  /// The Mute or Unmute row; null leaves it out.
  final ChatAction? mute;

  /// Opens the sheet from [context] and resolves to the chosen action, or
  /// null when it was closed.
  static Future<ThreadInfoAction?> show(
    BuildContext context, {
    required common.AuthorSnapshot peer,
    required bool canBlock,
    required bool showReport,
    required bool canReport,
    bool showEncryption = false,
    bool showTimer = false,
    ChatAction? mute,
  }) => showAppSideSheet<ThreadInfoAction>(
    context: context,
    semanticLabel: kConversationInfoLabel,
    builder: (_) => ThreadInfoSheet(
      peer: peer,
      canBlock: canBlock,
      showReport: showReport,
      canReport: canReport,
      showEncryption: showEncryption,
      showTimer: showTimer,
      mute: mute,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final handle = peer.handle.isEmpty ? '' : ' @${peer.handle}';
    void choose(ThreadInfoAction action) => Navigator.of(context).pop(action);
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      children: [
        const AppSideSheetHeader(title: kConversationInfoLabel),
        _ProfileCard(
          peer: peer,
          onViewProfile: peer.handle.isEmpty
              ? null
              : () => choose(ThreadInfoAction.viewProfile),
        ),
        const Divider(height: 1),
        const SizedBox(height: AppSpacing.xs),
        if (showEncryption)
          ThreadInfoActionRow(
            icon: DzIcons.lock,
            label: kEncryptionEntryLabel,
            onTap: () => choose(ThreadInfoAction.encryption),
          ),
        if (showTimer)
          ThreadInfoActionRow(
            icon: DzIcons.clock,
            label: kMessageTimerTitle,
            onTap: () => choose(ThreadInfoAction.timer),
          ),
        if (mute case final mute?)
          ThreadInfoActionRow(
            icon: mute.icon,
            label: mute.label,
            onTap: () => choose(ThreadInfoAction.mute),
          ),
        if (canBlock)
          ThreadInfoActionRow(
            icon: DzIcons.ban,
            label: 'Block$handle',
            onTap: () => choose(ThreadInfoAction.block),
          ),
        if (showReport)
          ThreadInfoActionRow(
            icon: DzIcons.flag,
            label: 'Report$handle',
            onTap: canReport ? () => choose(ThreadInfoAction.report) : null,
          ),
        ThreadInfoActionRow(
          icon: DzIcons.trash,
          label: 'Delete conversation',
          destructive: true,
          onTap: () => choose(ThreadInfoAction.delete),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.peer, required this.onViewProfile});

  final common.AuthorSnapshot peer;
  final VoidCallback? onViewProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasName = peer.displayName.isNotEmpty;
    final name = hasName ? peer.displayName : '@${peer.handle}';
    final verified = verifiedKindOf(
      brand: peer.verified,
      subscriber: peer.subscriptionVerified,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: AppAvatar(
              url: peer.avatarUrl,
              radius: AppSpacing.xl,
              name: hasName ? peer.displayName : peer.handle,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // The name wraps first; the tick after it stays.
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
              ),
              if (verified != null) ...[
                const SizedBox(width: AppSpacing.xs),
                VerifiedBadge(
                  kind: verified,
                  nameStyle: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
              ],
            ],
          ),
          if (hasName && peer.handle.isNotEmpty)
            Text(
              '@${peer.handle}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (onViewProfile != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppPillButton(
              label: 'View profile',
              variant: AppButtonVariant.outline,
              onPressed: onViewProfile,
            ),
          ],
        ],
      ),
    );
  }
}

/// One action of the sheet: the menu's row in a 48dp+ tap target.
class ThreadInfoActionRow extends StatelessWidget {
  const ThreadInfoActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final DzIconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: AppMenuItemRow(icon: icon, label: label, destructive: destructive),
    );
    return Semantics(
      container: true,
      // The ink well below says it while it can be pressed.
      button: onTap == null ? true : null,
      enabled: onTap != null,
      child: AppInkWell(
        onTap: onTap,
        child: onTap == null ? Opacity(opacity: 0.38, child: row) : row,
      ),
    );
  }
}
