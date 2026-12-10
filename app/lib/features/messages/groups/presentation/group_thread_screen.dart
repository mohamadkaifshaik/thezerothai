import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/shell/shell_side_column.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../posts/domain/post_text_rules.dart';
import '../../presentation/widgets/message_bubble.dart'
    show kBubbleMaxWidthFraction;
import '../../presentation/widgets/message_input_bar.dart';
import '../domain/group_chats.dart';
import 'group_copy.dart';
import 'group_cubits.dart';
import 'group_side_boxes.dart';

/// The edit window of a group message (the server's, for plaintext groups;
/// kept for encrypted ones too so both behave alike).
const Duration kGroupEditWindow = Duration(minutes: 15);

/// `/messages/groups/<id>`: one group's thread with the shared
/// [MessageInputBar] (the same field, keys and Enter rules as a one-to-one
/// chat; text read by [analyzePostDraft], as the server does).
class GroupThreadScreen extends StatefulWidget {
  const GroupThreadScreen({
    super.key,
    required this.ownUserId,
    required this.onOpenInfo,
    required this.onBack,
    this.now = DateTime.now,
  });

  final String ownUserId;
  final VoidCallback onOpenInfo;
  final VoidCallback onBack;
  final DateTime Function() now;

  @override
  State<GroupThreadScreen> createState() => _GroupThreadScreenState();
}

class _GroupThreadScreenState extends State<GroupThreadScreen> {
  final _controller = TextEditingController();

  /// The group's boxes in the desktop shell's side column ([GroupSideBoxes]).
  final _sideColumn = ShellSideColumnLease();
  GroupThreadItem? _replyTo;
  GroupThreadItem? _editing;

  @override
  void dispose() {
    _sideColumn.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit(GroupThreadCubit cubit) async {
    final draft = analyzePostDraft(_controller.text);
    if (!draft.canPost) return;
    final text = draft.text;
    final editing = _editing;
    final ok = editing != null
        ? await cubit.edit(editing.id, text)
        : await cubit.send(text, replyTo: _replyTo?.id ?? '');
    if (ok && mounted) {
      setState(() {
        _controller.clear();
        _replyTo = null;
        _editing = null;
      });
    }
  }

  Future<void> _actions(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThreadItem item,
  ) async {
    final canChange = item.mine && item.kind == GroupItemKind.text;
    final inWindow =
        widget.now().difference(item.message.createdAt.toDateTime()) <
        kGroupEditWindow;
    final choice = await showAppSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.kind == GroupItemKind.text)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Reply'),
                onTap: () => Navigator.pop(context, 'reply'),
              ),
            if (canChange && inWindow)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit'),
                onTap: () => Navigator.pop(context, 'edit'),
              ),
            if (canChange)
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('Unsend'),
                subtitle: const Text('Removes it for everyone'),
                onTap: () => Navigator.pop(context, 'unsend'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'reply':
        setState(() {
          _replyTo = item;
          _editing = null;
        });
      case 'edit':
        setState(() {
          _editing = item;
          _replyTo = null;
          _controller.value = TextEditingValue(
            text: item.text,
            selection: TextSelection.collapsed(offset: item.text.length),
          );
        });
      case 'unsend':
        await cubit.unsend(item.id);
    }
  }

  void _lendSideColumn(GroupThreadCubit cubit) {
    _sideColumn.set(
      context,
      active: shellSideColumnBeside(context),
      builder: (_) => BlocBuilder<GroupThreadCubit, GroupThreadState>(
        bloc: cubit,
        builder: (context, state) {
          final thread = state.thread;
          if (thread == null) return const SizedBox.shrink();
          return GroupSideBoxes(
            group: thread.group,
            encrypted: thread.encrypted,
            ownUserId: widget.ownUserId,
            onOpenInfo: widget.onOpenInfo,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _lendSideColumn(context.read<GroupThreadCubit>());
    return BlocConsumer<GroupThreadCubit, GroupThreadState>(
      listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
      listener: (context, state) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.notice!)));
        context.read<GroupThreadCubit>().clearNotice();
      },
      builder: (context, state) {
        final cubit = context.read<GroupThreadCubit>();
        final thread = state.thread;
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: widget.onBack),
            title: InkWell(
              onTap: thread == null ? null : widget.onOpenInfo,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    thread?.group.name ?? kGroupsTitle,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (thread != null)
                    Text(
                      '${thread.group.memberCount} members${thread.encrypted ? ' · encrypted' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.info_outline),
                tooltip: kGroupInfoTitle,
                onPressed: thread == null ? null : widget.onOpenInfo,
              ),
            ],
          ),
          body: Builder(
            builder: (context) {
              if (state.loading && thread == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (thread == null) {
                return Center(
                  child: AppEmptyView(
                    icon: Icons.error_outline,
                    title: state.error ?? 'This group isn\'t available.',
                    action: TextButton(
                      onPressed: cubit.load,
                      child: const Text('Try again'),
                    ),
                  ),
                );
              }
              final blocked =
                  thread.encrypted &&
                  (!thread.joined || !(thread.trust?.trusted ?? true));
              final draft = analyzePostDraft(_controller.text);
              return Column(
                children: [
                  if (thread.encrypted && !thread.joined)
                    const _Notice(text: kGroupWaitingForWelcome),
                  if (thread.encrypted &&
                      thread.joined &&
                      !(thread.trust?.trusted ?? true))
                    const _Notice(text: kGroupUntrusted),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: cubit.load,
                      child: LayoutBuilder(
                        builder: (context, constraints) => ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          itemCount: thread.items.length,
                          itemBuilder: (context, i) {
                            final item =
                                thread.items[thread.items.length - 1 - i];
                            return _GroupItemView(
                              item: item,
                              group: thread.group,
                              items: thread.items,
                              ownUserId: widget.ownUserId,
                              maxBubbleWidth:
                                  constraints.maxWidth *
                                  kBubbleMaxWidthFraction,
                              onLongPress: () => _actions(context, cubit, item),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: MessageInputBar(
                      controller: _controller,
                      draft: draft,
                      enabled: !blocked,
                      busy: state.sending,
                      onChanged: (_) => setState(() {}),
                      onSubmit: blocked || state.sending || !draft.canPost
                          ? null
                          : () => _submit(cubit),
                      hintText: thread.encrypted
                          ? 'Encrypted message'
                          : 'Message',
                      sendTooltip: _editing != null ? 'Save edit' : null,
                      sendIcon: _editing != null ? Icons.check : null,
                      header: [
                        if (_replyTo != null || _editing != null)
                          _ComposerBanner(
                            text: _editing != null
                                ? 'Editing message'
                                : 'Replying to ${groupNameOf(thread.group, _replyTo!.message.senderId, ownUserId: widget.ownUserId)}',
                            onClose: () => setState(() {
                              _replyTo = null;
                              if (_editing != null) _controller.clear();
                              _editing = null;
                            }),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    padding: const EdgeInsets.all(12),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

class _ComposerBanner extends StatelessWidget {
  const _ComposerBanner({required this.text, required this.onClose});

  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 16, right: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.labelMedium),
        ),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Cancel',
          onPressed: onClose,
        ),
      ],
    ),
  );
}

class _GroupItemView extends StatelessWidget {
  const _GroupItemView({
    required this.item,
    required this.group,
    required this.items,
    required this.ownUserId,
    required this.maxBubbleWidth,
    required this.onLongPress,
  });

  final GroupThreadItem item;
  final pb.Group group;
  final List<GroupThreadItem> items;
  final String ownUserId;

  /// The row's share for a bubble ([kBubbleMaxWidthFraction] of the list).
  final double maxBubbleWidth;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (item.kind == GroupItemKind.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Text(
            groupSystemLine(group, item.message, ownUserId: ownUserId),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final mine = item.mine;
    final muted = item.kind != GroupItemKind.text;
    final body = switch (item.kind) {
      GroupItemKind.text => item.text,
      GroupItemKind.unsent => kGroupMessageUnsent,
      GroupItemKind.unreadable => kGroupMessageUnreadable,
      GroupItemKind.waiting => kGroupMessageWaiting,
      GroupItemKind.system => '',
    };
    GroupThreadItem? reply;
    if (item.replyToMessageId.isNotEmpty) {
      for (final i in items) {
        if (i.id == item.replyToMessageId) reply = i;
      }
    }
    final bubbleColor = mine
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.surfaceContainerHigh;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Semantics(
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Message actions'):
                  onLongPress,
            },
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!mine)
                    Text(
                      groupNameOf(
                        group,
                        item.message.senderId,
                        ownUserId: ownUserId,
                      ),
                      style: theme.textTheme.labelMedium,
                    ),
                  if (reply != null)
                    Container(
                      margin: const EdgeInsets.only(top: 4, bottom: 4),
                      padding: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: theme.colorScheme.primary,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        reply.kind == GroupItemKind.text
                            ? reply.text
                            : kGroupMessageUnreadable,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  Text(
                    body,
                    style: muted
                        ? theme.textTheme.bodyMedium?.copyWith(
                            fontStyle: FontStyle.italic,
                          )
                        : theme.textTheme.bodyMedium,
                  ),
                  if (item.edited || item.unverified)
                    Text(
                      [
                        if (item.edited) 'Edited',
                        if (item.unverified) kGroupMessageUnverified,
                      ].join(' · '),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: item.unverified
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
