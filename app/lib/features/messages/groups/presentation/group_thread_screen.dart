import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../presentation/messages_list_detail.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_side_column.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/post/link_preview/open_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../domain/message_controls.dart'
    show
        kEditingMessageTitle,
        kMessageEditTooLateText,
        kMessageEditWindow,
        kMessageNeedsUpdateText,
        kMessageUnsentOwnText,
        kMessageUnsentPeerText,
        kSaveEditLabel;
import '../../domain/message_actions.dart';
import '../../domain/message_replies.dart'
    show kReplyOriginal, kReplyOriginalGone;
import '../../domain/message_text_rules.dart';
import '../../presentation/thread_items.dart' show formatDaySeparator;
import '../../domain/chat_images.dart';
import '../../presentation/e2ee/widgets/unreadable_unsent_row.dart';
import '../../domain/e2ee/sender/message_attachment.dart' show attachmentLine;
import '../../presentation/thread/attach_menu.dart';
import '../../presentation/thread/attachment_view.dart';
import '../../presentation/thread/chat_photo_sender.dart';
import '../../domain/message_pins.dart' show kFeatureMessagePin;
import '../../presentation/thread/forward_messages.dart';
import '../../presentation/thread/media_send_rows.dart';
import '../../presentation/thread/pinned_bar.dart';
import '../../presentation/thread/voice_composer.dart';
import '../../presentation/thread/copy_message.dart';
import '../../presentation/thread/message_menu.dart';
import '../../presentation/thread/message_selection.dart';
import '../../presentation/thread/message_reveal.dart';
import '../../presentation/thread/newest_button.dart';
import '../../presentation/thread/thread_lines.dart';
import '../../presentation/thread/thread_list.dart';
import '../../presentation/thread/thread_skeleton.dart';
import '../../presentation/thread/thread_title.dart';
import '../../presentation/thread/thread_visibility.dart';
import '../../presentation/thread/unsent_actions.dart';
import '../../presentation/widgets/composer_banner.dart';
import '../../presentation/widgets/message_bubble.dart';
import '../../presentation/widgets/message_input_bar.dart';
import '../../presentation/widgets/message_reactions.dart';
import '../../presentation/widgets/swipe_to_reply.dart';
import '../../../moderation/data/moderation_repository.dart';
import '../../presentation/report_conversation.dart' show reportGroupMessage;
import '../domain/group_chats.dart';
import '../domain/group_crypto_ports.dart' show GroupRepair;
import '../domain/groups_feature_flag.dart' show kFeatureGroupsReset;
import 'group_copy.dart';
import 'group_cubits.dart';
import 'group_feed_items.dart';
import 'group_picture.dart';
import 'group_plan.dart';
import 'group_sender_colors.dart';
import 'group_side_boxes.dart';

/// The avatar beside the last bubble of an incoming run.
const double kGroupFeedAvatar = 28;

/// `/messages/groups/<id>`: one group's thread with the shared
/// [MessageInputBar] (the same field, keys and Enter rules as a one-to-one
/// chat; text read by [analyzeMessageDraft]: the server's grammar in a
/// plaintext group, up to 4,000 characters in an encrypted one).
///
/// The feed draws through [MessageBubble.group]: runs of one sender share
/// corners, the first bubble carries the sender's name in their colour
/// ([groupSenderColor]) and the last one their avatar, the time and the tail.
/// Day separators, an unread divider (placed once, when the group opens),
/// centred pills for system lines, the encryption note at the top of the
/// history, older pages on scroll, tappable reply quotes that scroll to the
/// original, and a jump-to-newest button with the count of messages that
/// arrived while scrolled up.
class GroupThreadScreen extends StatefulWidget {
  const GroupThreadScreen({
    super.key,
    required this.ownUserId,
    required this.onOpenInfo,
    required this.onBack,
    this.now = DateTime.now,
    this.goTo,
    this.onSearch,
  });

  final String ownUserId;
  final VoidCallback onOpenInfo;

  /// Searches this group's messages; null leaves the button out.
  final VoidCallback? onSearch;
  final VoidCallback onBack;
  final DateTime Function() now;

  /// A message to go to and tint: set when the thread opens at a search result,
  /// and again for one found in the group's info.
  final ValueNotifier<String?>? goTo;

  /// Key of the notice of a group stopped at an update it can't apply.
  static const repairKey = ValueKey('group-repair-notice');

  /// Key of the unread divider.
  static const unreadKey = ValueKey('group-unread-divider');

  @override
  State<GroupThreadScreen> createState() => _GroupThreadScreenState();
}

class _GroupThreadScreenState extends State<GroupThreadScreen>
    with WidgetsBindingObserver, ThreadVisibility {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _composerFocus = FocusNode(debugLabel: 'group composer');

  /// The group's boxes in the desktop shell's side column ([GroupSideBoxes]).
  final _sideColumn = ShellSideColumnLease();
  GroupThreadItem? _replyTo;
  GroupThreadItem? _editing;

  late final ChatPhotoSender _photo = ChatPhotoSender()
    ..addListener(() => setState(() {}));

  /// Where the unread divider goes, fixed when the thread first arrives so
  /// marking it read (and later refreshes) does not move or hide it.
  bool _anchorSet = false;
  String? _unreadFrom;
  int _unreadCount = 0;

  final NewestCount _newest = NewestCount();

  /// The jump to a quote's original.
  late final MessageReveal _jump = MessageReveal(
    scroll: _scroll,
    travel: const Duration(milliseconds: 200),
  )..addListener(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _cubit = context.read<GroupThreadCubit>();
    _showDraft();
    _controller.addListener(_saveDraft);
    _cubit.draftRestored?.addListener(_restoreDraft);
    widget.goTo?.addListener(_goTo);
    WidgetsBinding.instance.addPostFrameCallback((_) => _goTo());
  }

  /// Once the thread is there; the target is used up.
  void _goTo() {
    final id = widget.goTo?.value;
    if (!mounted || id == null || _cubit.state.thread == null) return;
    widget.goTo!.value = null;
    unawaited(_reveal(_cubit, id, notReached: kGroupFoundTooFarBack));
  }

  late final GroupThreadCubit _cubit;

  /// The field is kept as this group's draft, except while it holds an edit.
  void _saveDraft() {
    if (_editing == null) _cubit.saveDraft(_controller.text);
  }

  /// The vault opened after this screen did. What was typed since stays.
  void _restoreDraft() {
    if (_editing == null && _controller.text.isEmpty) _showDraft();
  }

  void _showDraft() {
    final text = _cubit.draft;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Ends an edit: the field gets back the draft it held before.
  void _endEdit() {
    _editing = null;
    _showDraft();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lendSideColumn(context.read<GroupThreadCubit>());
  }

  @override
  void onVisible(bool visible) => _cubit.setVisible(visible);

  @override
  void dispose() {
    _jump.dispose();
    _selection.dispose();
    _newest.dispose();
    _photo.dispose();
    _voice.dispose();
    _sideColumn.dispose();
    _scroll.dispose();
    _composerFocus.dispose();
    _cubit.draftRestored?.removeListener(_restoreDraft);
    widget.goTo?.removeListener(_goTo);
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    _newest.scrolled(position.pixels);
    // The list is reversed: its max extent is the oldest loaded message.
    if (position.pixels >= position.maxScrollExtent - 600) {
      unawaited(context.read<GroupThreadCubit>().loadOlder());
    }
  }

  /// Called with each new state: places the unread divider once and counts
  /// messages that arrive while scrolled up.
  void _onThread(GroupThread thread) {
    if (widget.goTo?.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goTo());
    }
    // How many are unread is the server's to say.
    if (!_anchorSet && !thread.stored) {
      _anchorSet = true;
      final unread = thread.group.unreadCount.toInt();
      _unreadFrom = groupUnreadAnchor(thread.items, unread);
      _unreadCount = _unreadFrom == null ? 0 : unread;
    }
    _newest.hold([
      for (final i in thread.items)
        if (!i.mine && i.kind != GroupItemKind.system)
          i.message.createdAt.toDateTime(),
    ]);
  }

  void _jumpToNewest() {
    scrollToNewest(context, _scroll);
  }

  /// Goes to [id] and tints it, or says [notReached].
  Future<void> _reveal(
    GroupThreadCubit cubit,
    String id, {
    String notReached = kGroupReplyOriginalGone,
  }) async {
    final result = await _jump.to(
      id,
      held: () => cubit.state.thread?.items.any((i) => i.id == id) ?? false,
      more: () => (cubit.state.thread?.nextPageToken ?? '').isNotEmpty,
      loadOlder: cubit.loadOlder,
      pages: 10,
    );
    if (result != RevealResult.notReached || !mounted) return;
    showAppSnack(context, notReached);
  }

  Future<void> _submit(GroupThreadCubit cubit) async {
    final draft = analyzeMessageDraft(
      _controller.text,
      encrypted: cubit.state.thread?.encrypted ?? false,
    );
    if (!draft.canPost) return;
    final text = draft.text;
    final editing = _editing;
    if (editing != null) {
      if (text != _unchanged(editing)) {
        if (_age(editing) >= kMessageEditWindow) {
          showAppSnack(context, kMessageEditTooLateText);
          return;
        }
        final ok = await cubit.edit(editing.id, text);
        if (ok && mounted && _editing == editing) setState(_endEdit);
      }
      return;
    }
    final typed = _controller.text;
    final replyTo = _replyTo;
    final ok = await cubit.send(text, replyTo: replyTo?.id ?? '');
    if (ok && mounted) {
      final now = _controller.text;
      setState(() {
        if (identical(_replyTo, replyTo)) _replyTo = null;
        // The words typed after these, while they were on their way, stay.
        if (now == typed) {
          _controller.clear();
        } else if (now.startsWith(typed)) {
          final rest = now.substring(typed.length).trimLeft();
          _controller.value = TextEditingValue(
            text: rest,
            selection: TextSelection.collapsed(offset: rest.length),
          );
        }
      });
      _jumpToNewest();
    }
  }

  Duration _age(GroupThreadItem item) =>
      widget.now().difference(item.message.createdAt.toDateTime());

  /// The text of [item] as it would be sent.
  String _unchanged(GroupThreadItem item) => analyzeMessageDraft(
    item.text,
    encrypted: _cubit.state.thread?.encrypted ?? false,
  ).text;

  /// Picks, encrypts and uploads a photo, then sends it with the field's
  /// text as its caption (encrypted groups only).
  Future<void> _attach(
    GroupThreadCubit cubit,
    List<ChatAttachChoice> choices,
  ) async {
    final thread = cubit.state.thread;
    if (thread == null || !thread.encrypted) return;
    await _photo.attach(
      context,
      ChatScope.group(thread.group.id),
      choices,
      words: () {
        final draft = analyzeMessageDraft(_controller.text, encrypted: true);
        return (
          caption: draft.canPost ? photoCaptionOf(draft.text) : '',
          replyTo: _replyTo?.id ?? '',
        );
      },
      taken: (words) {
        setState(() {
          if (words.caption.isNotEmpty) _controller.clear();
          _replyTo = null;
        });
        cubit.noteInput();
        _jumpToNewest();
      },
    );
  }

  late final VoiceComposer _voice = VoiceComposer();

  void _sendVoice(GroupThreadCubit cubit) {
    final group = cubit.state.thread?.group;
    if (group == null) return;
    unawaited(
      sendVoice(
        context,
        _voice,
        ChatScope.group(group.id),
        replyTo: _replyTo?.id ?? '',
        sent: () {
          if (!mounted) return;
          setState(() => _replyTo = null);
          cubit.noteInput();
          _jumpToNewest();
        },
      ),
    );
  }

  /// What decides the menu of [item].
  MessageFacts _facts(GroupThread? thread, GroupThreadItem item) {
    final shown = item.kind == GroupItemKind.text;
    final writable = thread != null && _canSend(thread);
    return MessageFacts(
      chat: thread?.encrypted ?? false
          ? MessageChat.encryptedGroup
          : MessageChat.plainGroup,
      mine: item.mine,
      shown: shown,
      hasText: item.text.trim().isNotEmpty,
      age: _age(item),
      writable: writable,
      canEdit: writable,
      canReply: shown && writable,
      // Another member's message while reports are on (the server checks the
      // rest: membership, joined before it was sent, not unsent).
      canReport:
          shown &&
          !item.mine &&
          (context.read<ModerationRepository?>()?.enabled ?? false),
      canForward: _forwardEnabled,
      canPin: _pinEnabled && thread != null && GroupChats.mayPin(thread.group),
      pinned: _cubit.state.pinned.any((p) => p.messageId == item.id),
    );
  }

  Future<void> _actions(
    BuildContext context,
    MessageMenuAnchor anchor,
    GroupThreadCubit cubit,
    GroupThreadItem item,
  ) async {
    final thread = cubit.state.thread;
    final facts = _facts(thread, item);
    final choice = await showMessageMenu(
      context,
      anchor: anchor,
      actions: messageActions(facts),
      react: canReactTo(facts),
      reacted: ownReaction(item.reactions),
    );
    if (!mounted) return;
    if (choice is String) {
      await _toggleReaction(cubit, item, choice);
      return;
    }
    if (choice is! MessageAction) return;
    switch (choice) {
      case MessageAction.report:
        final group = thread?.group;
        if (group == null) return;
        final encrypted = thread!.encrypted;
        final disclosure = encrypted
            ? await cubit.reportPayload(item.id)
            : null;
        if (!mounted) return;
        await reportGroupMessage(
          this.context,
          groupId: group.id,
          messageId: item.id,
          senderName: groupNameOf(
            group,
            item.message.senderId,
            ownUserId: widget.ownUserId,
          ),
          encrypted: encrypted,
          disclosure: disclosure,
        );
      case MessageAction.reply:
        _startReply(item);
      case MessageAction.copy:
        await copyMessageText(
          this.context,
          item.text,
          private: thread?.encrypted ?? false,
        );
      case MessageAction.forward:
        final group = thread?.group;
        if (group == null) return;
        await forwardMessages(this.context, [_forwarded(group.id, item)]);
      case MessageAction.pin || MessageAction.unpin:
        await cubit.pin(item.id, pinned: choice == MessageAction.pin);
      case MessageAction.edit:
        _startEdit(item);
      case MessageAction.select:
        _selection.toggle(item.id);
      case MessageAction.deleteForMe:
        if (!await confirmDeleteForMe(this.context) || !mounted) return;
        await cubit.deleteForMe(item.id);
      case MessageAction.deleteForEveryone:
        final confirmed = await confirmDeleteForEveryone(this.context);
        if (confirmed && mounted) await cubit.unsend(item.id);
    }
  }

  void _startEdit(GroupThreadItem item) {
    setState(() {
      _editing = item;
      _replyTo = null;
      _controller.value = TextEditingValue(
        text: item.text,
        selection: TextSelection.collapsed(offset: item.text.length),
      );
    });
    _composerFocus.requestFocus();
  }

  /// The messages selected to copy or delete.
  final MessageSelection _selection = MessageSelection();

  /// What the screen shows: without the ones deleted for this person.
  static List<GroupThreadItem> _shown(GroupThreadState state) {
    final items = state.thread?.shown ?? const [];
    return state.hidden.isEmpty
        ? items
        : [
            for (final i in items)
              if (!state.hidden.contains(i.id)) i,
          ];
  }

  /// The up arrow in the empty composer: edits the person's newest message
  /// while it can still be edited.
  bool _editLast() {
    if (_editing != null || _selection.active) return false;
    final last = _shown(_cubit.state).where((i) => i.mine).lastOrNull;
    if (last == null ||
        !messageActions(_facts(_cubit.state.thread, last))
            .contains(MessageAction.edit)) {
      return false;
    }
    _startEdit(last);
    return true;
  }

  SelectedMessage? _selected(String id) {
    final thread = _cubit.state.thread;
    final item = _shown(_cubit.state).where((i) => i.id == id).firstOrNull;
    if (thread == null || item == null) return null;
    return SelectedMessage(
      facts: _facts(thread, item),
      text: item.text,
      author: item.mine
          ? 'You'
          : groupNameOf(
              thread.group,
              item.message.senderId,
              ownUserId: widget.ownUserId,
            ),
      at: item.message.createdAt.toDateTime(),
      deleteForEveryone: () => _cubit.unsend(id),
      deleteForMe: () => _cubit.deleteForMe(id),
      forward: _forwarded(thread.group.id, item),
    );
  }

  ForwardedMessage _forwarded(String groupId, GroupThreadItem item) =>
      ForwardedMessage(
        text: item.text,
        attachment: item.attachment,
        from: ChatScope.group(groupId),
        messageId: item.id,
      );

  /// The `message_forward` and `message_pin` flags, read in [build].
  bool _forwardEnabled = false;
  bool _pinEnabled = false;

  bool _flag(String feature) {
    try {
      return isFeatureEnabled(context, feature);
    } on ProviderNotFoundException {
      return false;
    }
  }

  /// Sets the caller's reaction on [item] to [emoji], or takes it back when
  /// it already is [emoji].
  Future<void> _toggleReaction(
    GroupThreadCubit cubit,
    GroupThreadItem item,
    String emoji,
  ) async {
    unawaited(HapticFeedback.selectionClick());
    await cubit.react(
      item.id,
      emoji,
      remove: ownReaction(item.reactions) == emoji,
    );
  }

  void _startReply(GroupThreadItem item) {
    if (item.kind != GroupItemKind.text) return;
    setState(() {
      _replyTo = item;
      if (_editing != null) _endEdit();
    });
    _composerFocus.requestFocus();
  }

  void _lendSideColumn(GroupThreadCubit cubit) {
    _sideColumn.set(
      context,
      active: true,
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

  Future<void> _openLink(Uri uri) => openExternalLink(context, uri);

  @override
  Widget build(BuildContext context) {
    _forwardEnabled = _flag(kFeatureMessageForward);
    _pinEnabled = _flag(kFeatureMessagePin);
    return BlocConsumer<GroupThreadCubit, GroupThreadState>(
      listenWhen: (a, b) =>
          (b.notice != null && a.notice != b.notice) || a.thread != b.thread,
      buildWhen: (a, b) =>
          a.thread != b.thread ||
          a.loading != b.loading ||
          a.error != b.error ||
          a.loadingOlder != b.loadingOlder ||
          a.hidden != b.hidden ||
          !identical(a.pinned, b.pinned) ||
          a.sending != b.sending,
      listener: (context, state) {
        final thread = state.thread;
        if (thread != null) {
          _onThread(thread);
          _selection.keep((id) => _selected(id) != null);
        }
        if (state.notice == null) return;
        showAppSnack(context, state.notice!);
        context.read<GroupThreadCubit>().clearNotice();
      },
      builder: (context, state) {
        final cubit = context.read<GroupThreadCubit>();
        final thread = state.thread;
        if (thread != null && !_anchorSet) _onThread(thread);
        return Scaffold(
          body: SafeArea(
            child: AppMainColumn(
              child: Column(
                children: [
                  MessageSelectionBar(
                    selection: _selection,
                    find: _selected,
                    header: _GroupHeader(
                      thread: thread,
                      ownUserId: widget.ownUserId,
                      onBack: widget.onBack,
                      onOpenInfo: widget.onOpenInfo,
                      onSearch: widget.onSearch,
                    ),
                  ),
                  if (thread != null)
                    GroupPlanStrip(beaconId: thread.group.beaconId),
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        if (state.loading && thread == null) {
                          return const ThreadSkeleton();
                        }
                        if (thread == null) {
                          return Center(
                            child: AppEmptyView(
                              icon: DzIcons.warning,
                              title:
                                  state.error ?? 'This group isn\'t available.',
                              action: AppPillButton(
                                label: 'Retry',
                                variant: AppButtonVariant.text,
                                onPressed: cubit.load,
                              ),
                            ),
                          );
                        }
                        final blocked =
                            thread.encrypted &&
                            (!thread.joined ||
                                !(thread.trust?.trusted ?? true));
                        final shown = _shown(state);
                        final rows = buildGroupFeed(
                          shown,
                          queue: thread.queue,
                          unreadFromId: _unreadFrom,
                          unreadCount: _unreadCount,
                          plainNote:
                              !thread.encrypted && thread.nextPageToken.isEmpty,
                        );
                        final byId = {for (final i in shown) i.id: i};
                        return Column(
                          children: [
                            if (thread.encrypted && !thread.joined)
                              if (thread.repair case final repair?)
                                _RepairNotice(
                                  thread: thread,
                                  repair: repair,
                                  ownUserId: widget.ownUserId,
                                  busy: state.sending,
                                  onReset: () => unawaited(
                                    _resetEncryption(cubit, repair),
                                  ),
                                )
                              else
                                _Notice(text: groupNotJoinedText(thread.group)),
                            if (thread.encrypted &&
                                thread.joined &&
                                !(thread.trust?.trusted ?? true))
                              const _Notice(text: kGroupUntrusted),
                            PinnedBar(
                              pinned: state.pinned,
                              onOpen: (id) => unawaited(
                                _reveal(
                                  cubit,
                                  id,
                                  notReached: kGroupFoundTooFarBack,
                                ),
                              ),
                            ),
                            Expanded(
                              child: MediaSendsBuilder(
                                scope: thread.encrypted
                                    ? ChatScope.group(thread.group.id)
                                    : null,
                                builder: (context, photos) => ThreadList(
                                  controller: _scroll,
                                  keys: [
                                    for (final p in photos)
                                      'photo-${p.localId}',
                                    for (final r in rows) r.key,
                                  ],
                                  topWhenShort: true,
                                  onTouched: cubit.noteInput,
                                  newest: _newest,
                                  onNewest: _jumpToNewest,
                                  footer: state.loadingOlder
                                      ? const Padding(
                                          padding: EdgeInsets.all(
                                            AppSpacing.md,
                                          ),
                                          child: Center(
                                            child: AppSpinner(
                                              size: AppIconSize.xl,
                                            ),
                                          ),
                                        )
                                      : const SizedBox(height: AppSpacing.sm),
                                  rowBuilder: (context, i) => i < photos.length
                                      ? MediaSendBubble(
                                          send: photos[i],
                                          now: widget.now(),
                                          onOpenLink: (uri) =>
                                              unawaited(_openLink(uri)),
                                          quote: _quote(
                                            context,
                                            thread,
                                            photos[i].content.replyToMessageId,
                                            byId,
                                          ),
                                        )
                                      : _row(
                                          context,
                                          cubit,
                                          thread,
                                          rows[i - photos.length],
                                          byId,
                                        ),
                                ),
                              ),
                            ),
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _controller,
                              builder: (context, value, _) {
                                final draft = analyzeMessageDraft(
                                  value.text,
                                  encrypted: thread.encrypted,
                                );
                                final choices = thread.encrypted
                                    ? watchAttachChoices(context)
                                    : const <ChatAttachChoice>[];
                                return EditLastScope(
                                  editLast: _editLast,
                                  child: MessageInputBar(
                                    controller: _controller,
                                    editing: _editing?.id,
                                    focusNode: _composerFocus,
                                    draft: draft,
                                    enabled: !blocked,
                                    busy: state.sending,
                                    onChanged: (_) => cubit.noteInput(),
                                    onSubmit:
                                        blocked ||
                                            state.sending ||
                                            !draft.canPost ||
                                            (_editing != null &&
                                                draft.text ==
                                                    _unchanged(_editing!))
                                        ? null
                                        : () => _submit(cubit),
                                    onEscape: _editing != null
                                        ? () => setState(_endEdit)
                                        : _replyTo != null
                                        ? () => setState(() => _replyTo = null)
                                        : null,
                                    hintText: thread.repair != null
                                        ? kGroupRepairHint
                                        : thread.encrypted
                                        ? 'Encrypted message'
                                        : 'Message',
                                    sendTooltip: _editing != null
                                        ? kSaveEditLabel
                                        : null,
                                    sendIcon: _editing != null
                                        ? DzIcons.check
                                        : null,
                                    onAttach:
                                        thread.encrypted &&
                                            !blocked &&
                                            !state.sending &&
                                            _editing == null &&
                                            choices.isNotEmpty
                                        ? () =>
                                              unawaited(_attach(cubit, choices))
                                        : null,
                                    attachBusy: _photo.busy,
                                    attachPhotosOnly: choices.length < 2,
                                    voice:
                                        _voice.stage != VoiceStage.idle ||
                                            (thread.encrypted &&
                                                !blocked &&
                                                _editing == null &&
                                                watchVoiceRecording(context))
                                        ? _voice
                                        : null,
                                    voiceChat: ChatScope.group(thread.group.id),
                                    onSendVoice: () => _sendVoice(cubit),
                                    header: [
                                      if (_photo.preparing)
                                        PreparingVideoLine(
                                          onCancel: _photo.cancel,
                                        ),
                                      if (_photo.error case final photoError?)
                                        MessageInputErrorLine(text: photoError),
                                      if (_editing != null)
                                        ComposerBanner(
                                          title: kEditingMessageTitle,
                                          text: _editing!.text,
                                          color: context.appColors.accentText,
                                          onClose: () => setState(_endEdit),
                                        )
                                      else if (_replyTo != null)
                                        ComposerBanner(
                                          title: _replyTo!.mine
                                              ? 'Replying to yourself'
                                              : 'Replying to ${groupNameOf(thread.group, _replyTo!.message.senderId, ownUserId: widget.ownUserId)}',
                                          text: groupItemSnippet(_replyTo!),
                                          color: _replyTo!.mine
                                              ? context.appColors.accentText
                                              : groupSenderColor(
                                                  context,
                                                  _replyTo!.message.senderId,
                                                ),
                                          onClose: () =>
                                              setState(() => _replyTo = null),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _row(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThread thread,
    GroupFeedRow row,
    Map<String, GroupThreadItem> byId,
  ) {
    switch (row) {
      case GroupFeedDay():
        return ThreadPill(text: formatDaySeparator(row.day, widget.now()));
      case GroupFeedUnread():
        return _UnreadDivider(count: row.count);
      case GroupFeedPlainNote():
        return const ThreadPlainNote(text: kGroupPlainNote);
      case GroupFeedSystem():
        return ThreadPill(
          text: groupItemLine(
            thread.group,
            row.item,
            ownUserId: widget.ownUserId,
          ),
        );
      case GroupFeedUnreadable():
        return UnreadableUnsentRow(
          setAside: row.aside,
          onDelete: () => unawaited(cubit.deleteUnreadable(row.handle)),
        );
      case GroupFeedOutgoing():
        return _outgoing(context, cubit, thread, row, byId);
      case GroupFeedMessage():
        final canReply =
            row.item.kind == GroupItemKind.text && _canSend(thread);
        final bubble = SwipeToReply(
          onReply: canReply ? () => _startReply(row.item) : null,
          child: _bubble(context, cubit, thread, row, byId),
        );
        return RevealedMessage(
          jump: _jump,
          id: row.item.id,
          child: SelectableMessage(
            selection: _selection,
            id: row.item.id,
            selectable: messageActions(_facts(thread, row.item))
                .contains(MessageAction.select),
            child: bubble,
          ),
        );
    }
  }

  /// Asks first: the reset is for everyone in the group.
  Future<void> _resetEncryption(
    GroupThreadCubit cubit,
    GroupRepair repair,
  ) async {
    final confirmed = await showAppAlertConfirm(
      context,
      title: kGroupResetTitle,
      message: [kGroupResetBody, ?groupRepairCode(repair)].join('\n\n'),
      confirmLabel: kGroupRepairReset,
    );
    if (confirmed && mounted) await cubit.resetEncryption();
  }

  /// Whether this device can write to [thread] now.
  static bool _canSend(GroupThread thread) =>
      !thread.encrypted || (thread.joined && (thread.trust?.trusted ?? true));

  /// A message that waits in the outbox: the same bubble, dimmed, with its
  /// state and what can be done about it.
  Widget _outgoing(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThread thread,
    GroupFeedOutgoing row,
    Map<String, GroupThreadItem> byId,
  ) {
    final message = row.message;
    return MessageBubble.group(
      id: message.localId,
      own: true,
      text: message.text,
      at: message.at,
      peerName: 'You',
      now: widget.now(),
      firstOfGroup: row.firstOfRun,
      lastOfGroup: row.lastOfRun,
      onOpenLink: (uri) => unawaited(_openLink(uri)),
      quote: _quote(context, thread, message.replyToMessageId, byId),
      attachment: bubbleAttachment(
        context,
        scope: ChatScope.group(thread.group.id),
        attachment: message.attachment,
        own: true,
      ),
      forwarded: message.forwarded,
      progress: message.progress,
      problem: message.problem,
      sendError: message.error,
      onRetry: (id) =>
          unawaited(_unsent.retry(id, () => cubit.retryQueued(id))),
      onDiscard: (id) => unawaited(
        _unsent.discard(context, id, () => cubit.discardQueued(id)),
      ),
    );
  }

  final UnsentActions _unsent = UnsentActions();

  /// What a reply to [replyId] shows of it: from the feed, else from this
  /// device's own storage. Without either it may be in an older page.
  BubbleQuote? _quote(
    BuildContext context,
    GroupThread thread,
    String replyId,
    Map<String, GroupThreadItem> byId,
  ) {
    if (replyId.isEmpty) return null;
    final hidden = _cubit.state.hidden.contains(replyId);
    final original = hidden ? null : byId[replyId] ?? thread.originals[replyId];
    if (original == null && !hidden && !thread.originals.containsKey(replyId)) {
      return const BubbleQuote(
        author: kGroupReplyEarlier,
        text: kGroupReplyNotLoaded,
      );
    }
    final text = switch (original?.kind) {
      GroupItemKind.text => groupItemSnippet(original!),
      GroupItemKind.needsUpdate => kMessageNeedsUpdateText,
      GroupItemKind.waiting => kGroupMessageWaiting,
      _ => null,
    };
    if (original == null || text == null) {
      return const BubbleQuote(
        author: kReplyOriginal,
        text: kReplyOriginalGone,
        gone: true,
      );
    }
    final senderId = original.message.senderId;
    return BubbleQuote(
      author: original.mine
          ? 'You'
          : groupNameOf(thread.group, senderId, ownUserId: widget.ownUserId),
      text: text,
      color: original.mine ? null : groupSenderColor(context, senderId),
    );
  }

  Widget _bubble(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThread thread,
    GroupFeedMessage row,
    Map<String, GroupThreadItem> byId,
  ) {
    final item = row.item;
    final group = thread.group;
    final senderId = item.message.senderId;
    final name = groupNameOf(group, senderId, ownUserId: widget.ownUserId);
    final placeholder = item.kind != GroupItemKind.text;
    final text = switch (item.kind) {
      GroupItemKind.text => item.text,
      GroupItemKind.unsent =>
        item.message.removed
            ? kGroupMessageRemoved
            : item.mine
            ? kMessageUnsentOwnText
            : kMessageUnsentPeerText,
      GroupItemKind.unreadable => kGroupMessageUnreadable,
      GroupItemKind.needsUpdate => kMessageNeedsUpdateText,
      GroupItemKind.waiting => kGroupMessageWaiting,
      GroupItemKind.system => '',
    };
    final replyId = item.replyToMessageId;
    final quote = placeholder ? null : _quote(context, thread, replyId, byId);
    final member = _member(group, senderId);
    return MessageBubble.group(
      id: item.id,
      own: item.mine,
      text: text,
      at: item.message.hasCreatedAt()
          ? item.message.createdAt.toDateTime()
          : null,
      peerName: name,
      now: widget.now(),
      firstOfGroup: row.firstOfRun,
      lastOfGroup: row.lastOfRun,
      onOpenLink: (uri) => unawaited(_openLink(uri)),
      placeholder: placeholder,
      edited: item.edited,
      senderLabel: !item.mine && row.firstOfRun ? name : null,
      senderColor: item.mine ? null : groupSenderColor(context, senderId),
      quote: quote,
      onOpenQuote: quote == null || quote.gone
          ? null
          : () => unawaited(_reveal(cubit, replyId)),
      onReply: !placeholder && _canSend(thread)
          ? () => _startReply(item)
          : null,
      warning: item.unverified ? kGroupMessageUnverified : null,
      reactions: item.reactions,
      forwarded: item.forwarded,
      attachment: placeholder
          ? null
          : bubbleAttachment(
              context,
              scope: ChatScope.group(group.id),
              attachment: item.attachment,
              own: item.mine,
              messageId: item.id,
            ),
      onToggleReaction: thread.encrypted && !placeholder && _canSend(thread)
          ? (emoji) => unawaited(_toggleReaction(cubit, item, emoji))
          : null,
      onActions: messageActions(_facts(thread, item)).isEmpty
          ? null
          : (anchor) => unawaited(_actions(context, anchor, cubit, item)),
      leading: item.mine
          ? null
          : row.lastOfRun
          ? ExcludeSemantics(
              child: AppAvatar(
                url: member?.user.avatarUrl ?? '',
                radius: kGroupFeedAvatar / 2,
                maxDecodePx: 96,
                name: name,
                // The sender's hue (the darker set: white initials stay
                // legible in both themes).
                fallbackTint:
                    kGroupSenderColorsLight[groupSenderColorIndex(senderId)],
                fallbackFontSize: 12,
              ),
            )
          : const SizedBox(width: kGroupFeedAvatar),
    );
  }

  static pb.GroupMember? _member(pb.Group group, String userId) {
    if (userId.isEmpty) return null;
    for (final m in group.members) {
      if (m.user.userId == userId) return m;
    }
    return null;
  }
}

/// The header of a one-to-one chat with the group's name, the avatar its inbox
/// row has, and "N members · encrypted"; it opens the group info.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.thread,
    required this.ownUserId,
    required this.onBack,
    required this.onOpenInfo,
    required this.onSearch,
  });

  final GroupThread? thread;
  final String ownUserId;
  final VoidCallback onBack;
  final VoidCallback onOpenInfo;

  /// Null: its messages cannot be searched.
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final thread = this.thread;
    final showBack = !ConversationsMasterScope.shownOf(context);
    if (thread == null) {
      return AppBackHeader(title: 'Group', onBack: onBack, showBack: showBack);
    }
    final group = thread.group;
    final people = groupPeople(group.memberCount);
    return AppBackHeader(
      title: group.name,
      onBack: onBack,
      showBack: showBack,
      titleContent: ThreadTitle(
        name: group.name,
        picture: GroupPicture(
          group: group,
          ownUserId: ownUserId,
          size: AppMessagesLayout.headerAvatar(context),
        ),
        line: thread.encrypted ? '$people, encrypted' : people,
        encrypted: thread.encrypted,
        semanticLabel: [
          group.name,
          people,
          if (thread.encrypted) 'End-to-end encrypted',
          kGroupInfoTitle,
        ].join(', '),
        onTap: onOpenInfo,
      ),
      actions: [
        if (onSearch != null && thread.encrypted && thread.joined)
          AppIconButton(
            icon: DzIcons.search,
            tooltip: kGroupSearchTooltip,
            onPressed: onSearch,
          ),
        AppIconButton(
          icon: DzIcons.info,
          tooltip: kGroupInfoTitle,
          onPressed: onOpenInfo,
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(AppSpacing.smd),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

/// Above the feed while this device is stopped at an update it can't apply:
/// whose device sent it and, for an admin, the reset that gets everyone going
/// again.
class _RepairNotice extends StatelessWidget {
  const _RepairNotice({
    required this.thread,
    required this.repair,
    required this.ownUserId,
    required this.busy,
    required this.onReset,
  });

  final GroupThread thread;
  final GroupRepair repair;
  final String ownUserId;
  final bool busy;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cause = groupRepairCause(thread.group, repair, ownUserId: ownUserId);
    final canReset =
        isFeatureEnabled(context, kFeatureGroupsReset) &&
        thread.group.callerIsAdmin;
    return Container(
      key: GroupThreadScreen.repairKey,
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.smd,
        AppSpacing.smd,
        AppSpacing.smd,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DzIcon(
                DzIcons.key,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    '$cause ${canReset ? kGroupRepairAdmin : kGroupRepairWaiting}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            ],
          ),
          if (canReset)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AppPillButton(
                label: kGroupRepairReset,
                busy: busy,
                variant: AppButtonVariant.text,
                onPressed: busy ? null : onReset,
              ),
            )
          else
            const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}

/// "N unread messages", full width, in the accent.
class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = context.appColors.accentText;
    return Padding(
      key: GroupThreadScreen.unreadKey,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Container(
        width: double.infinity,
        color: accent.withValues(alpha: 0.10),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          count == 1 ? '1 unread message' : '$count unread messages',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(
            color: accent,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      ),
    );
  }
}

/// What a quote or the reply banner shows of [item].
String groupItemSnippet(GroupThreadItem item) =>
    attachmentLine(item.attachment, item.text);
