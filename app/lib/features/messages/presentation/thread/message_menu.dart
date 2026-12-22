import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../domain/message_actions.dart';
import '../../domain/message_controls.dart';
import '../../domain/message_replies.dart' show kReplyLabel;
import '../widgets/message_bubble.dart'
    show MessageMenuAnchor, kReportMessageLabel;
import '../widgets/message_reactions.dart';
import 'forward_messages.dart' show kForwardLabel;
import 'pinned_bar.dart' show kPinLabel, kUnpinLabel;

/// What the menu of one message offers, for a one-to-one chat and a group: a
/// sheet for a finger, a menu at the pointer for a mouse, the keyboard and
/// from [AppBreakpoints.expanded] up. Answers the chosen [MessageAction], the
/// picked emoji (a `String`), or null.
///
/// [react] puts the quick reactions first; [reacted] is the person's own.
/// With nothing to offer nothing opens.
Future<Object?> showMessageMenu(
  BuildContext context, {
  required MessageMenuAnchor anchor,
  required List<MessageAction> actions,
  bool react = false,
  String? reacted,
}) {
  if (actions.isEmpty && !react) return Future.value();
  if (anchor.touch) unawaited(HapticFeedback.selectionClick());
  final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
  if (anchor.touch && !wide) {
    return showAppSheet<Object>(
      context: context,
      semanticLabel: kMessageOptionsLabel,
      builder: (context) =>
          _MessageSheet(actions: actions, react: react, reacted: reacted),
    );
  }
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return showMenu<Object>(
    context: context,
    position: RelativeRect.fromRect(anchor.rect, Offset.zero & overlay.size),
    constraints: kReactionMenuConstraints,
    items: [
      if (react) ReactionMenuEntry(selected: reacted),
      for (final action in actions)
        PopupMenuItem(
          key: messageActionKey(action),
          value: action,
          child: _ActionRow(action),
        ),
    ],
  );
}

/// The key of [action] in the menu.
ValueKey<String> messageActionKey(MessageAction action) =>
    ValueKey('message-action-${action.name}');

class _MessageSheet extends StatelessWidget {
  const _MessageSheet({
    required this.actions,
    required this.react,
    required this.reacted,
  });

  final List<MessageAction> actions;
  final bool react;
  final String? reacted;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (react)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ReactionQuickBar(
              selected: reacted,
              onPick: (emoji) => Navigator.pop<Object>(context, emoji),
            ),
          ),
        for (final action in actions)
          MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                key: messageActionKey(action),
                onTap: () => Navigator.pop<Object>(context, action),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xs,
                  ),
                  child: _ActionRow(action),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(this.action);

  final MessageAction action;

  @override
  Widget build(BuildContext context) => switch (action) {
    MessageAction.reply => const AppMenuItemRow(
      icon: Icons.reply,
      label: kReplyLabel,
    ),
    MessageAction.copy => const AppMenuItemRow(
      icon: Icons.copy_outlined,
      label: kMessageCopyLabel,
    ),
    MessageAction.forward => const AppMenuItemRow(
      icon: Icons.shortcut,
      label: kForwardLabel,
    ),
    MessageAction.pin => const AppMenuItemRow(
      icon: Icons.push_pin_outlined,
      label: kPinLabel,
    ),
    MessageAction.unpin => const AppMenuItemRow(
      icon: Icons.push_pin,
      label: kUnpinLabel,
    ),
    MessageAction.edit => const AppMenuItemRow(
      icon: Icons.edit_outlined,
      label: kMessageEditLabel,
    ),
    MessageAction.select => const AppMenuItemRow(
      icon: Icons.check_circle_outline,
      label: 'Select',
    ),
    MessageAction.deleteForEveryone => const AppMenuItemRow(
      icon: Icons.delete_sweep_outlined,
      label: kMessageDeleteForEveryoneLabel,
      destructive: true,
    ),
    MessageAction.deleteForMe => const AppMenuItemRow(
      icon: Icons.delete_outline,
      label: kMessageDeleteForMeLabel,
    ),
    MessageAction.report => const AppMenuItemRow(
      icon: Icons.flag_outlined,
      label: kReportMessageLabel,
    ),
  };
}

/// Asks before a message is deleted on this device only.
Future<bool> confirmDeleteForMe(BuildContext context) => showAppAlertConfirm(
  context,
  title: 'Delete for you?',
  message:
      'This message will be removed from this device. Others in the chat '
      'still see it.',
  confirmLabel: 'Delete',
  destructive: true,
);

/// Asks before a message is deleted for everyone in the chat.
Future<bool> confirmDeleteForEveryone(BuildContext context) =>
    showAppAlertConfirm(
      context,
      title: 'Delete for everyone?',
      message:
          'This message will be deleted for everyone in this chat. They may '
          'have seen it already.',
      confirmLabel: 'Delete',
      destructive: true,
    );
