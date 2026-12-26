import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../domain/message_actions.dart';
import '../../domain/message_controls.dart';
import 'copy_message.dart';
import 'forward_messages.dart';
import 'message_menu.dart' show confirmDeleteForEveryone;
import 'page_keys.dart';

const kSelectMessagesCancelLabel = 'Cancel selection';

/// The most messages that can be selected at once.
const int kMaxSelectedMessages = 100;

/// The messages selected in an open thread, a one-to-one chat or a group.
/// While there is one, a tap on a message selects it or not.
class MessageSelection extends ChangeNotifier {
  final Set<String> _ids = {};

  bool get active => _ids.isNotEmpty;
  int get count => _ids.length;
  Iterable<String> get ids => _ids;
  bool contains(String id) => _ids.contains(id);

  void toggle(String id) {
    if (!_ids.remove(id)) {
      if (_ids.length >= kMaxSelectedMessages) return;
      _ids.add(id);
    }
    notifyListeners();
  }

  /// Messages that are gone are not selected any more.
  void keep(bool Function(String id) held) {
    final before = _ids.length;
    _ids.removeWhere((id) => !held(id));
    if (_ids.length != before) notifyListeners();
  }

  void clear() {
    if (_ids.isEmpty) return;
    _ids.clear();
    notifyListeners();
  }
}

/// One selected message, as its screen knows it.
class SelectedMessage {
  const SelectedMessage({
    required this.facts,
    required this.text,
    required this.author,
    required this.at,
    required this.deleteForEveryone,
    required this.deleteForMe,
    this.forward,
  });

  final MessageFacts facts;
  final String text;

  /// "You" for the person's own.
  final String author;
  final DateTime at;

  /// Each answers whether it was done; the screen says what went wrong.
  final Future<bool> Function() deleteForEveryone;
  final Future<bool> Function() deleteForMe;

  /// What is forwarded of it; null in a chat nothing is forwarded from.
  final ForwardedMessage? forward;

  bool can(MessageAction action) => messageActions(facts).contains(action);
}

/// [child], a message, which a tap selects while others are.
class SelectableMessage extends StatelessWidget {
  const SelectableMessage({
    super.key,
    required this.selection,
    required this.id,
    required this.selectable,
    required this.child,
  });

  final MessageSelection selection;
  final String id;

  /// False: it stays as it is, and a tap does nothing while others are
  /// selected.
  final bool selectable;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: selection,
    // The message itself is not built again for a selection.
    child: child,
    builder: (context, child) {
      // The same tree with and without a selection, so that nothing in the
      // message (a photo) starts again.
      final active = selection.active;
      final selected = selection.contains(id);
      return Semantics(
        checked: active && selectable ? selected : null,
        child: GestureDetector(
          behavior: active
              ? HitTestBehavior.opaque
              : HitTestBehavior.deferToChild,
          onTap: active && selectable ? () => selection.toggle(id) : null,
          child: ColoredBox(
            color: selected
                ? context.appColors.selectedRow
                : Colors.transparent,
            child: Row(
              children: [
                SizedBox(
                  width: active ? AppSpacing.minTapTarget : 0,
                  child: active && selectable
                      ? ExcludeSemantics(
                          child: DzIcon(
                            selected ? DzIcons.checkCircle : DzIcons.circle,
                            color: selected
                                ? context.appColors.accentText
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
                Expanded(
                  child: AbsorbPointer(absorbing: active, child: child),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// [header], or while messages are selected how many there are with Copy and
/// Delete. Escape and the system's back leave the selection first.
class MessageSelectionBar extends StatelessWidget {
  const MessageSelectionBar({
    super.key,
    required this.selection,
    required this.find,
    required this.header,
  });

  final MessageSelection selection;

  /// The message with that id, or null when it is gone.
  final SelectedMessage? Function(String id) find;
  final Widget header;

  static const closeKey = ValueKey('selection-close');
  static const copyKey = ValueKey('selection-copy');
  static const forwardKey = ValueKey('selection-forward');
  static const deleteKey = ValueKey('selection-delete');

  /// The selected ones, oldest first.
  List<SelectedMessage> _selected() =>
      [for (final id in selection.ids) ?find(id)]
        ..sort((a, b) => a.at.compareTo(b.at));

  Future<void> _copy(BuildContext context) async {
    final messages = _selected()
        .where((m) => m.can(MessageAction.copy))
        .toList();
    selection.clear();
    if (messages.isEmpty) return;
    await copyMessageText(
      context,
      messages.length == 1
          ? messages.single.text
          : [for (final m in messages) '${m.author}: ${m.text}'].join('\n'),
      private: messages.any((m) => m.facts.chat.isEncrypted),
    );
  }

  Future<void> _forward(BuildContext context) async {
    final messages = [
      for (final m in _selected())
        if (m.can(MessageAction.forward)) ?m.forward,
    ];
    selection.clear();
    await forwardMessages(context, messages);
  }

  Future<void> _delete(BuildContext context) async {
    final messages = _selected();
    final action = await showAppSheet<MessageAction>(
      context: context,
      semanticLabel: 'Delete messages',
      builder: (context) => DeleteMessagesSheet(
        count: messages.length,
        everyone: messages.every((m) => m.can(MessageAction.deleteForEveryone)),
        me: messages.every((m) => m.can(MessageAction.deleteForMe)),
      ),
    );
    if (action == null || !context.mounted) return;
    final everyone = action == MessageAction.deleteForEveryone;
    if (everyone && !await confirmDeleteForEveryone(context)) return;
    selection.clear();
    for (final m in messages) {
      // The first that fails says why; the rest would say the same.
      if (!await (everyone ? m.deleteForEveryone() : m.deleteForMe())) return;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: selection,
    builder: (context, _) {
      final active = selection.active;
      final messages = active ? _selected() : const <SelectedMessage>[];
      final canDelete =
          messages.isNotEmpty &&
          (messages.every((m) => m.can(MessageAction.deleteForMe)) ||
              messages.every((m) => m.can(MessageAction.deleteForEveryone)));
      final bar = active
          ? Semantics(
              liveRegion: true,
              label: '${selection.count} selected',
              explicitChildNodes: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppPostDetail.rule(context)),
                  ),
                ),
                child: ConstrainedBox(
                  // As the header it stands in for: the thread does not move.
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Row(
                    children: [
                      AppIconButton(
                        key: closeKey,
                        icon: DzIcons.close,
                        tooltip: kSelectMessagesCancelLabel,
                        onPressed: selection.clear,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: ExcludeSemantics(
                          child: Text(
                            '${selection.count}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      AppIconButton(
                        key: copyKey,
                        icon: DzIcons.copy,
                        tooltip: kMessageCopyLabel,
                        onPressed:
                            messages.any((m) => m.can(MessageAction.copy))
                            ? () => unawaited(_copy(context))
                            : null,
                      ),
                      if (messages.any((m) => m.can(MessageAction.forward)))
                        AppIconButton(
                          key: forwardKey,
                          icon: DzIcons.arrowRight,
                          tooltip: kForwardLabel,
                          onPressed: () => unawaited(_forward(context)),
                        ),
                      AppIconButton(
                        key: deleteKey,
                        icon: DzIcons.trash,
                        tooltip: 'Delete',
                        onPressed: canDelete
                            ? () => unawaited(_delete(context))
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : header;
      return PopScope(
        canPop: !active,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) selection.clear();
        },
        child: PageKeys(
          onKey: (event) {
            if (!selection.active ||
                event.logicalKey != LogicalKeyboardKey.escape) {
              return false;
            }
            if (event is KeyDownEvent) selection.clear();
            return true;
          },
          child: bar,
        ),
      );
    },
  );
}

/// How to delete [count] messages: what every one of them allows. Pops the
/// chosen action.
class DeleteMessagesSheet extends StatelessWidget {
  const DeleteMessagesSheet({
    super.key,
    required this.count,
    required this.everyone,
    required this.me,
  });

  final int count;
  final bool everyone;
  final bool me;

  @override
  Widget build(BuildContext context) {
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
              child: Text(
                count == 1 ? 'Delete this message?' : 'Delete $count messages?',
                style: theme.textTheme.titleMedium,
              ),
            ),
            for (final (offered, action, label, note) in [
              (
                me,
                MessageAction.deleteForMe,
                kMessageDeleteForMeLabel,
                'Others in the chat still see them.',
              ),
              (
                everyone,
                MessageAction.deleteForEveryone,
                kMessageDeleteForEveryoneLabel,
                'They may have seen them already.',
              ),
            ])
              if (offered)
                AppFocusRing(
                  onPicture: true,
                  radius: 0,
                  child: ListTile(
                    key: ValueKey('delete-messages-${action.name}'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    title: Text(
                      label,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    subtitle: Text(note),
                    onTap: () => Navigator.of(context).pop(action),
                  ),
                ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
