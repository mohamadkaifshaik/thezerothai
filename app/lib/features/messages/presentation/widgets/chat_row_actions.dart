import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show HapticFeedback, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/browser_context_menu_guard.dart';
import '../../domain/chat_settings.dart';
import 'message_bubble.dart' show MessageMenuAnchor;

const kChatOptionsLabel = 'Chat options';
const kChatPinLabel = 'Pin';
const kChatUnpinLabel = 'Unpin';
const kChatMuteLabel = 'Mute';
const kChatUnmuteLabel = 'Unmute';
const kChatArchiveLabel = 'Archive';
const kChatUnarchiveLabel = 'Move to inbox';

const kMuteSheetNote =
    'New messages arrive without a notification. The unread count still shows.';

/// The mutes a person can choose, with their labels.
const kChatMuteChoices = <(ChatMute, String)>[
  (ChatMute.CHAT_MUTE_8_HOURS, 'For 8 hours'),
  (ChatMute.CHAT_MUTE_1_WEEK, 'For 1 week'),
  (ChatMute.CHAT_MUTE_ALWAYS, 'Until I turn it back on'),
];

/// What the menu of a chat's row offers.
enum ChatAction {
  pin(DzIcons.pin, kChatPinLabel),
  unpin(DzIcons.pin, kChatUnpinLabel),
  mute(DzIcons.bellOff, kChatMuteLabel),
  unmute(DzIcons.bell, kChatUnmuteLabel),
  archive(DzIcons.archive, kChatArchiveLabel),
  unarchive(DzIcons.archive, kChatUnarchiveLabel);

  const ChatAction(this.icon, this.label);

  final DzIconData icon;
  final String label;

  /// Its entry in the menu.
  ValueKey<String> get key => ValueKey('chat-action-$name');
}

/// The actions of a chat with [settings] at [now], in menu order.
List<ChatAction> chatActionsOf(pb.ChatSettings settings, DateTime now) => [
  if (!settings.archived) settings.pinned ? ChatAction.unpin : ChatAction.pin,
  chatMuted(settings, now) ? ChatAction.unmute : ChatAction.mute,
  settings.archived ? ChatAction.unarchive : ChatAction.archive,
];

/// Asks for how long to mute a chat; null when nothing was chosen.
Future<ChatMute?> showChatMuteSheet(BuildContext context) =>
    showAppSheet<ChatMute>(
      context: context,
      semanticLabel: kChatMuteLabel,
      tabletScrollable: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mute this chat',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        kMuteSheetNote,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final (choice, label) in kChatMuteChoices)
                  AppFocusRing(
                    onPicture: true,
                    radius: 0,
                    child: ListTile(
                      key: ValueKey('chat-mute-${choice.name}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      title: Text(label),
                      onTap: () => Navigator.of(context).pop(choice),
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
        );
      },
    );

/// "Until 23 Dec 2026, 18:00" for a chat muted for a while; null otherwise.
String? chatMutedUntilText(BuildContext context, pb.ChatSettings settings) {
  if (!settings.hasMutedUntil() || !chatMuted(settings, DateTime.now())) {
    return null;
  }
  final until = settings.mutedUntil.toDateTime().toLocal();
  final words = MaterialLocalizations.of(context);
  final time = words.formatTimeOfDay(
    TimeOfDay.fromDateTime(until),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return 'Until ${words.formatShortDate(until)}, $time';
}

/// The change [action] stands for; asks for how long first for a mute. Null
/// when the person changed their mind.
Future<ChatSettingsChange?> chatChangeOf(
  BuildContext context,
  ChatAction action,
) async => switch (action) {
  ChatAction.pin => const ChatSettingsChange(pinned: true),
  ChatAction.unpin => const ChatSettingsChange(pinned: false),
  ChatAction.archive => const ChatSettingsChange(archived: true),
  ChatAction.unarchive => const ChatSettingsChange(archived: false),
  ChatAction.unmute => const ChatSettingsChange(mute: ChatMute.CHAT_MUTE_OFF),
  ChatAction.mute => switch (await showChatMuteSheet(context)) {
    final ChatMute mute => ChatSettingsChange(mute: mute),
    null => null,
  },
};

/// What a chat's row shows of its menu: the settings it draws, the actions a
/// screen reader offers, and the button a mouse gets.
class ChatRowMenu {
  const ChatRowMenu({
    required this.settings,
    required this.now,
    required this.semantics,
    this.more,
  });

  final pb.ChatSettings settings;
  final DateTime now;
  final Map<String, VoidCallback> semantics;
  final Widget? more;

  bool get muted => chatMuted(settings, now);
}

class _MenuIntent extends Intent {
  const _MenuIntent();
}

/// A chat's row with its menu (pin, mute, archive): a long press, a right
/// click, the button a mouse brings up, the menu key and Shift+F10 open it,
/// and on a phone or tablet a swipe pins (toward the end side) or archives
/// (the other way). A screen reader has the actions on the row itself.
class OrganizedChatRow extends StatefulWidget {
  const OrganizedChatRow({
    super.key,
    required this.settings,
    required this.now,
    required this.onChange,
    required this.builder,
  });

  final pb.ChatSettings settings;
  final DateTime now;
  final void Function(ChatSettingsChange change) onChange;
  final Widget Function(BuildContext context, ChatRowMenu menu) builder;

  static const moreKey = ValueKey('chat-row-more');

  @override
  State<OrganizedChatRow> createState() => _OrganizedChatRowState();
}

class _OrganizedChatRowState extends State<OrganizedChatRow> {
  bool _over = false;

  List<ChatAction> get _actions => chatActionsOf(widget.settings, widget.now);

  Future<void> _run(ChatAction action) async {
    final change = await chatChangeOf(context, action);
    if (change != null && mounted) widget.onChange(change);
  }

  static Rect _rectOf(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _menu(MessageMenuAnchor anchor) async {
    final actions = _actions;
    final ChatAction? picked;
    if (anchor.touch &&
        MediaQuery.sizeOf(context).width < AppBreakpoints.expanded) {
      unawaited(HapticFeedback.selectionClick());
      picked = await showAppSheet<ChatAction>(
        context: context,
        semanticLabel: kChatOptionsLabel,
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final action in actions)
                MergeSemantics(
                  child: Semantics(
                    button: true,
                    child: AppInkWell(
                      key: action.key,
                      onTap: () => Navigator.pop(context, action),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.xs,
                        ),
                        child: AppMenuItemRow(
                          icon: action.icon,
                          label: action.label,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    } else {
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      picked = await showMenu<ChatAction>(
        context: context,
        position: RelativeRect.fromRect(
          anchor.rect,
          Offset.zero & overlay.size,
        ),
        items: [
          for (final action in actions)
            PopupMenuItem(
              key: action.key,
              value: action,
              child: AppMenuItemRow(icon: action.icon, label: action.label),
            ),
        ],
      );
    }
    if (picked != null && mounted) await _run(picked);
  }

  Widget _swipeBackground(ChatAction action, AlignmentGeometry side) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: ColoredBox(
        color: colors.primaryContainer,
        child: Align(
          alignment: side,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.sm,
              children: [
                DzIcon(action.icon, color: colors.onPrimaryContainer),
                Text(
                  action.label,
                  style: TextStyle(color: colors.onPrimaryContainer),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = _actions;
    final menu = ChatRowMenu(
      settings: widget.settings,
      now: widget.now,
      semantics: {
        for (final action in actions)
          action.label: () => unawaited(_run(action)),
      },
      more: !_over
          ? null
          : ExcludeFocus(
              child: Builder(
                builder: (context) => Tooltip(
                  message: kChatOptionsLabel,
                  child: AppInkResponse(
                    key: OrganizedChatRow.moreKey,
                    radius: AppIconSize.md,
                    onTap: () => unawaited(
                      _menu(MessageMenuAnchor(_rectOf(context), touch: false)),
                    ),
                    child: DzIcon(
                      DzIcons.more,
                      size: AppIconSize.md,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
    );
    Widget row = BrowserContextMenuGuard(
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.contextMenu): _MenuIntent(),
          SingleActivator(LogicalKeyboardKey.f10, shift: true): _MenuIntent(),
        },
        child: Actions(
          actions: {
            _MenuIntent: CallbackAction<_MenuIntent>(
              onInvoke: (_) => unawaited(
                _menu(MessageMenuAnchor(_rectOf(context), touch: false)),
              ),
            ),
          },
          child: MouseRegion(
            onEnter: (_) => setState(() => _over = true),
            onExit: (_) => setState(() => _over = false),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onLongPressStart: (d) => unawaited(
                _menu(MessageMenuAnchor(d.globalPosition & Size.zero)),
              ),
              onSecondaryTapUp: (d) => unawaited(
                _menu(
                  MessageMenuAnchor(d.globalPosition & Size.zero, touch: false),
                ),
              ),
              child: widget.builder(context, menu),
            ),
          ),
        ),
      ),
    );
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final archive = actions.last;
      final pin = actions.length > 2 ? actions.first : null;
      row = Dismissible(
        key: ValueKey(('chat-swipe', widget.key)),
        direction: pin == null
            ? DismissDirection.endToStart
            : DismissDirection.horizontal,
        background: _swipeBackground(
          pin ?? archive,
          AlignmentDirectional.centerStart,
        ),
        secondaryBackground: _swipeBackground(
          archive,
          AlignmentDirectional.centerEnd,
        ),
        dismissThresholds: const {
          DismissDirection.startToEnd: 0.25,
          DismissDirection.endToStart: 0.25,
        },
        // The row goes when the list says so; until then it springs back.
        confirmDismiss: (direction) async {
          unawaited(HapticFeedback.lightImpact());
          unawaited(
            _run(direction == DismissDirection.startToEnd ? pin! : archive),
          );
          return false;
        },
        child: row,
      );
    }
    return row;
  }
}
