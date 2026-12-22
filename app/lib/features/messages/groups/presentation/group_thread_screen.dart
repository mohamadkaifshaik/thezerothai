import 'dart:async';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, HapticFeedback;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_side_column.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/post/card/post_card_link_preview.dart'
    show launchPostLink;
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../domain/message_controls.dart'
    show kMessageNeedsUpdateText, kMessageTimerCopied;
import '../../domain/message_text_rules.dart';
import '../../presentation/thread_items.dart' show formatDaySeparator;
import '../../domain/chat_images.dart';
import '../../presentation/e2ee/encryption_copy.dart' show unsentDiscardText;
import '../../presentation/e2ee/widgets/unreadable_unsent_row.dart';
import '../../presentation/widgets/chat_image.dart';
import '../../presentation/widgets/message_bubble.dart';
import '../../presentation/widgets/message_input_bar.dart';
import '../../presentation/widgets/message_reactions.dart';
import '../../presentation/widgets/swipe_to_reply.dart';
import '../../../moderation/data/moderation_repository.dart';
import '../../presentation/report_conversation.dart' show reportGroupMessage;
import '../domain/group_chats.dart';
import '../domain/group_crypto_ports.dart' show GroupRepair;
import '../groups_feature_flag.dart' show kFeatureGroupsReset;
import 'group_copy.dart';
import 'group_cubits.dart';
import 'group_feed_items.dart';
import 'group_sender_colors.dart';
import 'group_side_boxes.dart';

/// The edit window of a group message (the server's, for plaintext groups;
/// kept for encrypted ones too so both behave alike).
const Duration kGroupEditWindow = Duration(minutes: 15);

/// The avatar beside the last bubble of an incoming run.
const double kGroupFeedAvatar = 28;

/// Scrolled further than this from the newest message, the feed shows the
/// jump-to-newest button.
const double kGroupFeedJumpThreshold = 320;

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
  });

  final String ownUserId;
  final VoidCallback onOpenInfo;
  final VoidCallback onBack;
  final DateTime Function() now;

  /// Key of the jump-to-newest button.
  static const jumpKey = ValueKey('group-jump-newest');

  /// Key of the notice of a group stopped at an update it can't apply.
  static const repairKey = ValueKey('group-repair-notice');

  /// Key of the unread divider.
  static const unreadKey = ValueKey('group-unread-divider');

  @override
  State<GroupThreadScreen> createState() => _GroupThreadScreenState();
}

class _GroupThreadScreenState extends State<GroupThreadScreen>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _composerFocus = FocusNode(debugLabel: 'group composer');

  /// The group's boxes in the desktop shell's side column ([GroupSideBoxes]).
  final _sideColumn = ShellSideColumnLease();
  GroupThreadItem? _replyTo;
  GroupThreadItem? _editing;

  /// A photo is being prepared and uploaded.
  bool _photoBusy = false;

  /// Why the last photo did not go (above the field until the next try).
  String? _photoError;

  /// Where the unread divider goes, fixed when the thread first arrives so
  /// marking it read (and later refreshes) does not move or hide it.
  bool _anchorSet = false;
  String? _unreadFrom;
  int _unreadCount = 0;

  /// Newest message id seen while at the bottom, and how many arrived since
  /// the person scrolled away from it.
  String? _newestSeen;
  int _newWhileAway = 0;
  bool _away = false;

  /// The message a reply quote pointed at, tinted briefly.
  String? _highlightId;
  final GlobalKey _highlightKey = GlobalKey(debugLabel: 'group-highlight');
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _cubit = context.read<GroupThreadCubit>();
    _showDraft();
    _controller.addListener(_saveDraft);
    _cubit.draftRestored?.addListener(_restoreDraft);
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
    // Covered by another page (the group's info): not on screen.
    _routeVisible = TickerMode.valuesOf(context).enabled;
    _syncVisible();
    _lendSideColumn(context.read<GroupThreadCubit>());
  }

  bool _appVisible = true;
  bool _routeVisible = true;

  void _syncVisible() => _cubit.setVisible(_appVisible && _routeVisible);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is a system sheet or an unfocused desktop window: still on
    // screen.
    if (state == AppLifecycleState.inactive) return;
    _appVisible = state == AppLifecycleState.resumed;
    _syncVisible();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _highlightTimer?.cancel();
    _sideColumn.dispose();
    _scroll.dispose();
    _composerFocus.dispose();
    _cubit.draftRestored?.removeListener(_restoreDraft);
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final away = position.pixels > kGroupFeedJumpThreshold;
    if (away != _away) {
      setState(() {
        _away = away;
        if (!away) _newWhileAway = 0;
      });
    }
    // The list is reversed: its max extent is the oldest loaded message.
    if (position.pixels >= position.maxScrollExtent - 600) {
      unawaited(context.read<GroupThreadCubit>().loadOlder());
    }
  }

  /// Called with each new state: places the unread divider once and counts
  /// messages that arrive while scrolled up.
  void _onThread(GroupThread thread) {
    // How many are unread is the server's to say.
    if (!_anchorSet && !thread.stored) {
      _anchorSet = true;
      final unread = thread.group.unreadCount.toInt();
      _unreadFrom = groupUnreadAnchor(thread.items, unread);
      _unreadCount = _unreadFrom == null ? 0 : unread;
    }
    final items = thread.items;
    if (items.isEmpty) return;
    final newest = items.last.id;
    final before = _newestSeen;
    _newestSeen = newest;
    if (before == null || before == newest || !_away) return;
    var added = 0;
    for (var i = items.length - 1; i >= 0 && items[i].id != before; i--) {
      if (!items[i].mine && items[i].kind != GroupItemKind.system) added++;
    }
    if (added > 0) setState(() => _newWhileAway += added);
  }

  void _jumpToNewest() {
    setState(() => _newWhileAway = 0);
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// Scrolls to [id] (a reply's original) and tints it: loads older pages
  /// until it is held, then steps the lazy, reversed list toward the older
  /// end until the row is built.
  Future<void> _reveal(GroupThreadCubit cubit, String id) async {
    bool held() => cubit.state.thread?.items.any((i) => i.id == id) ?? false;
    for (var i = 0; i < 10 && !held(); i++) {
      final token = cubit.state.thread?.nextPageToken ?? '';
      if (token.isEmpty) break;
      await cubit.loadOlder();
      if (!mounted) return;
    }
    if (!held()) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(kGroupReplyOriginalGone)));
      return;
    }
    setState(() => _highlightId = id);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _highlightId = null);
    });
    for (var step = 0; step < 60; step++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return;
      final target = _highlightKey.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(
          target,
          alignment: 0.5,
          duration: const Duration(milliseconds: 200),
        );
        return;
      }
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) return;
      _scroll.jumpTo(
        (position.pixels + position.viewportDimension * 0.8).clamp(
          0.0,
          position.maxScrollExtent,
        ),
      );
    }
  }

  Future<void> _submit(GroupThreadCubit cubit) async {
    final draft = analyzeMessageDraft(
      _controller.text,
      encrypted: cubit.state.thread?.encrypted ?? false,
    );
    if (!draft.canPost) return;
    final text = draft.text;
    final editing = _editing;
    final ok = editing != null
        ? await cubit.edit(editing.id, text)
        : await cubit.send(text, replyTo: _replyTo?.id ?? '');
    if (ok && mounted) {
      setState(() {
        _replyTo = null;
        if (editing != null) {
          _endEdit();
        } else {
          _controller.clear();
        }
      });
      _jumpToNewest();
    }
  }

  /// Picks, encrypts and uploads a photo, then sends it with the field's
  /// text as its caption (encrypted groups only).
  Future<void> _sendPhoto(GroupThreadCubit cubit) async {
    final thread = cubit.state.thread;
    if (thread == null || !thread.encrypted || _photoBusy) return;
    setState(() {
      _photoBusy = true;
      _photoError = null;
    });
    try {
      final media = await pickAndUploadChatImage(
        context,
        ChatScope.group(thread.group.id),
      );
      if (media == null || !mounted) return;
      final draft = analyzeMessageDraft(_controller.text, encrypted: true);
      final caption = draft.canPost ? photoCaptionOf(draft.text) : '';
      final ok = await cubit.sendPhoto(
        media,
        caption: caption,
        replyTo: _replyTo?.id ?? '',
      );
      if (ok && mounted) {
        setState(() {
          if (caption.isNotEmpty) _controller.clear();
          _replyTo = null;
        });
        _jumpToNewest();
      }
    } on ChatImageException catch (e) {
      if (mounted) setState(() => _photoError = e.message);
    } on Object {
      if (mounted) setState(() => _photoError = ChatImageCopy.failed);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _actions(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThreadItem item,
  ) async {
    unawaited(HapticFeedback.selectionClick());
    final isText = item.kind == GroupItemKind.text;
    final thread = cubit.state.thread;
    final canReply = thread != null && _canSend(thread);
    final canChange = item.mine && isText;
    final inWindow =
        widget.now().difference(item.message.createdAt.toDateTime()) <
        kGroupEditWindow;
    // Another member's message while reports are on (the server checks the
    // rest: membership, joined before it was sent, not unsent).
    final canReport =
        isText &&
        !item.mine &&
        (context.read<ModerationRepository?>()?.enabled ?? false);
    final choice = await showAppSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isText && canReply && thread.encrypted)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: ReactionQuickBar(
                  selected: ownReaction(item.reactions),
                  onPick: (emoji) => Navigator.pop(context, 'react:$emoji'),
                ),
              ),
            if (isText && canReply)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Reply'),
                onTap: () => Navigator.pop(context, 'reply'),
              ),
            if (isText)
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: const Text('Copy'),
                onTap: () => Navigator.pop(context, 'copy'),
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
            if (canReport)
              ListTile(
                key: const ValueKey('group-message-report'),
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Report message'),
                onTap: () => Navigator.pop(context, 'report'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice != null && choice.startsWith('react:')) {
      await _toggleReaction(cubit, item, choice.substring(6));
      return;
    }
    switch (choice) {
      case 'report':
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
      case 'reply':
        _startReply(item);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.text));
        if (!mounted) return;
        ScaffoldMessenger.of(this.context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text(kMessageTimerCopied)));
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
        final confirmed = await showAppAlertConfirm(
          this.context,
          title: kGroupUnsendTitle,
          message: kGroupUnsendBody,
          confirmLabel: 'Unsend',
          destructive: true,
        );
        if (confirmed && mounted) await cubit.unsend(item.id);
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

  Future<void> _openLink(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await launchPostLink(uri)) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Couldn't open link.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GroupThreadCubit, GroupThreadState>(
      listenWhen: (a, b) =>
          (b.notice != null && a.notice != b.notice) || a.thread != b.thread,
      buildWhen: (a, b) =>
          a.thread != b.thread ||
          a.loading != b.loading ||
          a.error != b.error ||
          a.loadingOlder != b.loadingOlder ||
          a.sending != b.sending,
      listener: (context, state) {
        final thread = state.thread;
        if (thread != null) _onThread(thread);
        if (state.notice == null) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.notice!)));
        context.read<GroupThreadCubit>().clearNotice();
      },
      builder: (context, state) {
        final cubit = context.read<GroupThreadCubit>();
        final thread = state.thread;
        if (thread != null && !_anchorSet) _onThread(thread);
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: widget.onBack),
            titleSpacing: 0,
            title: _GroupTitle(
              thread: thread,
              onTap: thread == null ? null : widget.onOpenInfo,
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
              final shown = thread.shown;
              final rows = buildGroupFeed(
                shown,
                queue: thread.queue,
                unreadFromId: _unreadFrom,
                unreadCount: _unreadCount,
                historyComplete: thread.nextPageToken.isEmpty,
                encrypted: thread.encrypted,
              );
              final byId = {for (final i in shown) i.id: i};
              // A new message shifts every index: the keyed lookup lets each
              // row keep its element (and a loaded photo) instead of
              // rebuilding the whole visible feed.
              final indexOfKey = {
                for (var i = 0; i < rows.length; i++) rows[i].key: i,
              };
              return Column(
                children: [
                  if (thread.encrypted && !thread.joined)
                    if (thread.repair case final repair?)
                      _RepairNotice(
                        thread: thread,
                        repair: repair,
                        ownUserId: widget.ownUserId,
                        busy: state.sending,
                        onReset: () =>
                            unawaited(_resetEncryption(cubit, repair)),
                      )
                    else
                      const _Notice(text: kGroupWaitingForWelcome),
                  if (thread.encrypted &&
                      thread.joined &&
                      !(thread.trust?.trusted ?? true))
                    const _Notice(text: kGroupUntrusted),
                  Expanded(
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: (_) => cubit.noteInput(),
                      onPointerSignal: (_) => cubit.noteInput(),
                      child: Stack(
                        children: [
                          ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount:
                                rows.length + (state.loadingOlder ? 1 : 0),
                            findChildIndexCallback: (key) =>
                                key is ValueKey<String>
                                ? indexOfKey[key.value]
                                : null,
                            itemBuilder: (context, i) {
                              if (i == rows.length) {
                                return const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Center(
                                    child: SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              final row = rows[i];
                              return KeyedSubtree(
                                key: ValueKey(row.key),
                                child: _row(context, cubit, thread, row, byId),
                              );
                            },
                          ),
                          if (_away)
                            PositionedDirectional(
                              end: 12,
                              bottom: 12,
                              child: _JumpButton(
                                count: _newWhileAway,
                                onPressed: _jumpToNewest,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        final draft = analyzeMessageDraft(
                          value.text,
                          encrypted: thread.encrypted,
                        );
                        return MessageInputBar(
                          controller: _controller,
                          focusNode: _composerFocus,
                          draft: draft,
                          enabled: !blocked,
                          busy: state.sending,
                          onChanged: (_) => cubit.noteInput(),
                          onSubmit: blocked || state.sending || !draft.canPost
                              ? null
                              : () => _submit(cubit),
                          hintText: thread.repair != null
                              ? kGroupRepairHint
                              : thread.encrypted
                              ? 'Encrypted message'
                              : 'Message',
                          sendTooltip: _editing != null ? 'Save edit' : null,
                          sendIcon: _editing != null ? Icons.check : null,
                          onAttach:
                              thread.encrypted &&
                                  !blocked &&
                                  !state.sending &&
                                  _editing == null &&
                                  watchChatImages(context) != null
                              ? () => unawaited(_sendPhoto(cubit))
                              : null,
                          attachBusy: _photoBusy,
                          header: [
                            if (_photoError != null)
                              MessageInputErrorLine(text: _photoError!),
                            if (_editing != null)
                              _ComposerBanner(
                                title: 'Editing message',
                                text: _editing!.text,
                                color: context.appColors.accentText,
                                onClose: () => setState(_endEdit),
                              )
                            else if (_replyTo != null)
                              _ComposerBanner(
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
                                onClose: () => setState(() => _replyTo = null),
                              ),
                          ],
                        );
                      },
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

  Widget _row(
    BuildContext context,
    GroupThreadCubit cubit,
    GroupThread thread,
    GroupFeedRow row,
    Map<String, GroupThreadItem> byId,
  ) {
    switch (row) {
      case GroupFeedDay():
        return _Pill(text: formatDaySeparator(row.day, widget.now()));
      case GroupFeedUnread():
        return _UnreadDivider(count: row.count);
      case GroupFeedEncryptionNote():
        return _EncryptionNote(encrypted: row.encrypted);
      case GroupFeedSystem():
        return _Pill(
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
        if (row.item.id != _highlightId) return bubble;
        return KeyedSubtree(
          key: _highlightKey,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            color: context.appColors.accentText.withValues(alpha: 0.12),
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
      quote: _quote(context, thread.group, message.replyToMessageId, byId),
      photo: message.media == null
          ? null
          : ChatImageView(
              key: ValueKey('photo-${message.media!.objectId}'),
              scope: ChatScope.group(thread.group.id),
              media: message.media!,
            ),
      progress: message.progress,
      problem: message.problem,
      sendError: message.error,
      onRetry: (id) => unawaited(cubit.retryQueued(id)),
      onDiscard: (id) => unawaited(_discard(cubit, id)),
    );
  }

  /// One discard per message at a time: a double tap asks once.
  final Set<String> _discarding = {};

  Future<void> _discard(GroupThreadCubit cubit, String localId) async {
    if (!_discarding.add(localId)) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final answer = await cubit.discardQueued(localId);
      final line = answer == null ? null : unsentDiscardText(answer);
      if (line != null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(line)));
      }
    } finally {
      _discarding.remove(localId);
    }
  }

  BubbleQuote? _quote(
    BuildContext context,
    pb.Group group,
    String replyId,
    Map<String, GroupThreadItem> byId,
  ) {
    if (replyId.isEmpty) return null;
    final original = byId[replyId];
    return BubbleQuote(
      author: original == null
          ? kGroupReplyEarlier
          : groupNameOf(
              group,
              original.message.senderId,
              ownUserId: widget.ownUserId,
            ),
      text: original == null
          ? kGroupReplyNotLoaded
          : original.kind == GroupItemKind.text
          ? groupItemSnippet(original)
          : kGroupMessageUnreadable,
      color: original == null || original.mine
          ? null
          : groupSenderColor(context, original.message.senderId),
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
        item.message.removed ? kGroupMessageRemoved : kGroupMessageUnsent,
      GroupItemKind.unreadable => kGroupMessageUnreadable,
      GroupItemKind.needsUpdate => kMessageNeedsUpdateText,
      GroupItemKind.waiting => kGroupMessageWaiting,
      GroupItemKind.system => '',
    };
    final replyId = item.replyToMessageId;
    final quote = placeholder ? null : _quote(context, group, replyId, byId);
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
      onOpenQuote: replyId.isEmpty
          ? null
          : () => unawaited(_reveal(cubit, replyId)),
      warning: item.unverified ? kGroupMessageUnverified : null,
      reactions: item.reactions,
      photo: item.media == null || placeholder
          ? null
          : ChatImageView(
              key: ValueKey('photo-${item.media!.objectId}'),
              scope: ChatScope.group(group.id),
              media: item.media!,
            ),
      onToggleReaction: thread.encrypted && !placeholder && _canSend(thread)
          ? (emoji) => unawaited(_toggleReaction(cubit, item, emoji))
          : null,
      onActions: placeholder && !item.mine
          ? null
          : (_) => unawaited(_actions(context, cubit, item)),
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

/// The app bar's title: the group's name over "N members · encrypted", one
/// 48 dp tap target opening the group info.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.thread, required this.onTap});

  final GroupThread? thread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final thread = this.thread;
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                thread?.group.name ?? kGroupsTitle,
                overflow: TextOverflow.ellipsis,
              ),
              if (thread != null)
                Text(
                  '${thread.group.memberCount} members${thread.encrypted ? ' · encrypted' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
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
      padding: const EdgeInsets.all(12),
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
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lock_reset,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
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
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: busy ? null : onReset,
                child: busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(kGroupRepairReset),
              ),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// A centred pill: a day, or a system line ("Ada added Sam").
class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        width: double.infinity,
        color: accent.withValues(alpha: 0.10),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          count == 1 ? '1 unread message' : '$count unread messages',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(
            color: accent,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// The group's encryption note above its oldest message.
class _EncryptionNote extends StatelessWidget {
  const _EncryptionNote({required this.encrypted});

  final bool encrypted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 12, 32, 8),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  encrypted ? Icons.lock_outline : Icons.lock_open_outlined,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    encrypted ? kGroupEncryptedNote : kGroupPlainNote,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round jump-to-newest button, with the count of messages that arrived
/// while scrolled up.
class _JumpButton extends StatelessWidget {
  const _JumpButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: count > 0,
      child: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        backgroundColor: AppPalette.teal,
        textColor: AppPalette.navy,
        child: Material(
          color: theme.colorScheme.surfaceContainerHigh,
          shape: const CircleBorder(),
          elevation: 2,
          child: IconButton(
            key: GroupThreadScreen.jumpKey,
            tooltip: count > 0 ? '$count new messages' : 'Jump to newest',
            icon: const Icon(Icons.keyboard_arrow_down),
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}

/// Above the composer: what is being replied to or edited, with a close.
class _ComposerBanner extends StatelessWidget {
  const _ComposerBanner({
    required this.title,
    required this.text,
    required this.color,
    required this.onClose,
  });

  final String title;
  final String text;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 12, end: 4, top: 4),
      child: Row(
        children: [
          Container(width: 3, height: 36, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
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
}

/// What a quote or the reply banner shows of [item]: its text, or "📷 Photo"
/// (and its caption) for a photo.
String groupItemSnippet(GroupThreadItem item) {
  if (item.media == null) return item.text;
  final caption = item.text.trim();
  return '📷 ${caption.isEmpty ? ChatImageCopy.label : caption}';
}
