import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/messaging_repository.dart';
import '../../domain/chat_images.dart';
import '../../domain/chat_media_sends.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../groups/domain/group_chats.dart';
import '../../groups/domain/groups_feature_flag.dart';
import 'media_send_rows.dart' show maybeMediaSends;

/// The wire name of FEATURE_MESSAGE_FORWARD: forwarding messages between
/// encrypted chats. A received one says it was forwarded whatever it says.
const kFeatureMessageForward = 'message_forward';

/// How many chats a message is forwarded to at once.
const kMaxForwardChats = 5;

const kForwardLabel = 'Forward';

/// What is forwarded of one message: its words and what it carries. Who wrote
/// it and where is not part of it. Holds text: no `toString`.
class ForwardedMessage {
  const ForwardedMessage({
    required this.text,
    required this.attachment,
    required this.from,
    required this.messageId,
  });

  final String text;
  final pb.MessageAttachment? attachment;

  /// The chat its file is in, and the message it is kept for.
  final ChatScope from;
  final String messageId;
}

/// A chat a message can be forwarded to: an encrypted one the person can write
/// to.
class ForwardTarget {
  const ForwardTarget({
    required this.scope,
    required this.name,
    this.avatarUrl = '',
  });

  final ChatScope scope;
  final String name;
  final String avatarUrl;

  String get id => scope.conversationId ?? scope.groupId!;
}

/// The encrypted chats on this device, one-to-one and groups, the newest first
/// in each.
Future<List<ForwardTarget>> forwardTargets(BuildContext context) async {
  final repository = context.read<MessagingRepository?>();
  final groups = context.read<GroupChats?>();
  final groupsOn =
      context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
        kFeatureGroups,
      ) ??
      false;
  var chats = await repository?.cachedConversations(Folder.FOLDER_INBOX);
  if (chats != null && chats.conversations.isEmpty) {
    // The inbox was never read here (a link opened a chat in a new browser).
    try {
      chats = (await repository!.refreshConversations(Folder.FOLDER_INBOX))
          .snapshot;
    } on Object {
      // Offline: the groups are what there is.
    }
  }
  return [
    for (final c in chats?.conversations ?? const <pb.Conversation>[])
      if (c.encryption == ConversationEncryption.CONVERSATION_ENCRYPTION_MLS &&
          c.state == ConversationState.CONVERSATION_STATE_ACCEPTED &&
          c.canReply)
        ForwardTarget(
          scope: ChatScope.conversation(c.id),
          name: c.peer.displayName.isEmpty
              ? '@${c.peer.handle}'
              : c.peer.displayName,
          avatarUrl: c.peer.avatarUrl,
        ),
    if (groupsOn)
      for (final g in await groups?.storedGroups() ?? const <pb.Group>[])
        ForwardTarget(scope: ChatScope.group(g.id), name: g.name),
  ];
}

/// Asks where [messages] go and sends them there, oldest first. What they carry
/// is loaded, and encrypted again for each chat.
Future<void> forwardMessages(
  BuildContext context,
  List<ForwardedMessage> messages,
) async {
  if (messages.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final port = context.read<EncryptedMessaging?>();
  final groups = context.read<GroupChats?>();
  final sends = maybeMediaSends(context);
  final targets = await forwardTargets(context);
  if (!context.mounted) return;
  Widget picker(BuildContext context) => ForwardPicker(targets: targets);
  final chosen =
      await (MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile
          ? showAppMaterialDialog<List<ForwardTarget>>(
              context: context,
              builder: (context) => Dialog(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 420,
                    maxHeight: 560,
                  ),
                  child: picker(context),
                ),
              ),
            )
          : showAppSheet<List<ForwardTarget>>(
              context: context,
              semanticLabel: kForwardLabel,
              material: const MaterialSheetOptions(
                isScrollControlled: true,
                useSafeArea: true,
              ),
              builder: picker,
            ));
  if (chosen == null || chosen.isEmpty) return;
  var failed = 0;
  for (final target in chosen) {
    try {
      for (final m in messages) {
        await _forward(target.scope, m, port, groups, sends);
      }
    } on Object {
      failed++;
    }
  }
  messenger.showAppSnack(
    failed == 0
        ? 'Forwarded'
        : failed == chosen.length
        ? "Couldn't forward. Try again."
        : "Couldn't forward to $failed of ${chosen.length} chats.",
  );
}

Future<void> _forward(
  ChatScope to,
  ForwardedMessage m,
  EncryptedMessaging? port,
  GroupChats? groups,
  ChatMediaSends? sends,
) async {
  if (m.attachment case final attachment?) {
    if (sends == null) throw StateError('no files here');
    return sends.forward(
      to,
      attachment,
      from: m.from,
      messageId: m.messageId,
      caption: m.text,
    );
  }
  if (to.groupId case final groupId?) {
    if (groups == null) throw StateError('no groups here');
    return groups.forwardText(groupId, m.text);
  }
  final outcome = await port?.send(
    to: ThreadRef.conversation(to.conversationId!),
    localId: const Uuid().v4(),
    text: m.text,
    forwarded: true,
  );
  // Never in plaintext.
  if (outcome?.kind != SendOutcomeKind.queued) throw StateError('not sent');
}

/// Picks up to [kMaxForwardChats] of [targets]; closes with them.
class ForwardPicker extends StatefulWidget {
  const ForwardPicker({super.key, required this.targets});

  final List<ForwardTarget> targets;

  static const sendKey = ValueKey('forward-send');
  static const searchKey = ValueKey('forward-search');

  @override
  State<ForwardPicker> createState() => _ForwardPickerState();
}

class _ForwardPickerState extends State<ForwardPicker> {
  final _chosen = <String>{};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final needle = _query.trim().toLowerCase();
    final shown = [
      for (final t in widget.targets)
        if (needle.isEmpty || t.name.toLowerCase().contains(needle)) t,
    ];
    final full = _chosen.length >= kMaxForwardChats;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text('Forward to', style: theme.textTheme.titleMedium),
        ),
        if (widget.targets.length > 8)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: AppSearchBox(
              key: ForwardPicker.searchKey,
              hint: 'Search chats',
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
        Flexible(
          child: widget.targets.isEmpty
              ? const AppEmptyView(
                  icon: DzIcons.mail,
                  title: 'No chats to forward to',
                  subtitle: 'Messages can be forwarded to encrypted chats.',
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in shown)
                      AppFocusRing(
                        onPicture: true,
                        radius: 0,
                        child: CheckboxListTile(
                          key: ValueKey('forward-${t.id}'),
                          value: _chosen.contains(t.id),
                          onChanged: full && !_chosen.contains(t.id)
                              ? null
                              : (on) => setState(
                                  () => on!
                                      ? _chosen.add(t.id)
                                      : _chosen.remove(t.id),
                                ),
                          secondary: AppAvatar(url: t.avatarUrl, name: t.name),
                          title: Text(
                            t.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: t.scope.groupId == null
                              ? null
                              : const Text('Group'),
                        ),
                      ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  full ? 'Up to $kMaxForwardChats chats at once' : '',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              AppPillButton(
                key: ForwardPicker.sendKey,
                label: kForwardLabel,
                onPressed: _chosen.isEmpty
                    ? null
                    : () => Navigator.pop(context, [
                        for (final t in widget.targets)
                          if (_chosen.contains(t.id)) t,
                      ]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
