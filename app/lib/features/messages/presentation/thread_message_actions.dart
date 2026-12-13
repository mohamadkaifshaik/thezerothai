part of 'thread_screen.dart';

/// What the long-press menu of one message offers.
enum _MessageAction { copy, edit, unsend, hide, report }

/// The message controls of a thread (edit, delete for everyone, delete for
/// me, copy) and the disappearing-messages timer: the menus, the dialogs and
/// the calls into [ThreadCubit] (plaintext) or the encrypted port.
extension _ThreadMessageActions on _ThreadViewState {
  EncryptedMessaging? get _encryptedPort => context.read<ThreadCubit>().port;

  /// Shows the menu at [anchor] with [actions] (in that order) and answers
  /// the chosen one, or null (dismissed, or the screen went away).
  ///
  /// With [react] the menu opens with [ReactionQuickBar] ([reacted] is the
  /// caller's current reaction); picking an emoji answers that `String`.
  Future<Object?> _chooseAction(
    Rect anchor,
    List<_MessageAction> actions, {
    bool react = false,
    String? reacted,
  }) async {
    if (actions.isEmpty && !react) return null;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
      items: [
        if (react) ReactionMenuEntry(selected: reacted),
        for (final a in actions)
          PopupMenuItem(
            value: a,
            child: switch (a) {
              _MessageAction.copy => const AppMenuItemRow(
                icon: Icons.copy_outlined,
                label: kMessageCopyLabel,
              ),
              _MessageAction.edit => const AppMenuItemRow(
                icon: Icons.edit_outlined,
                label: kMessageEditLabel,
              ),
              _MessageAction.unsend => const AppMenuItemRow(
                icon: Icons.delete_sweep_outlined,
                label: kMessageDeleteForEveryoneLabel,
                destructive: true,
              ),
              _MessageAction.hide => const AppMenuItemRow(
                icon: Icons.delete_outline,
                label: kMessageDeleteForMeLabel,
              ),
              _MessageAction.report => const AppMenuItemRow(
                icon: Icons.flag_outlined,
                label: kReportMessageLabel,
              ),
            },
          ),
      ],
    );
    return mounted ? choice : null;
  }

  /// The actions a plaintext [message] offers the caller now.
  List<_MessageAction> _plainActions(
    ThreadState state,
    pb.Message message, {
    required bool canReport,
  }) {
    final visible = message.state == MessageState.MESSAGE_STATE_VISIBLE;
    final writable = state.conversation?.canReply ?? false;
    return [
      if (visible && message.text.isNotEmpty) _MessageAction.copy,
      if (writable && canEditPlainMessage(message, _now)) _MessageAction.edit,
      if (canUnsendPlainMessage(message)) _MessageAction.unsend,
      _MessageAction.hide,
      if (canReport) _MessageAction.report,
    ];
  }

  /// The long-press menu of a plaintext message, then what was chosen.
  Future<void> _plainMessageMenu(
    Rect anchor,
    ThreadCubit cubit,
    ThreadState state,
    pb.Conversation conversation,
    pb.Message message, {
    required bool canReport,
  }) async {
    final choice = await _chooseAction(
      anchor,
      _plainActions(state, message, canReport: canReport),
    );
    if (choice is! _MessageAction || !mounted) return;
    switch (choice) {
      case _MessageAction.copy:
        await _copyText(message.text);
      case _MessageAction.edit:
        final text = await _askEditedText(message.text);
        if (text == null || !mounted) return;
        _tellFailure(await cubit.editMessage(message, text));
      case _MessageAction.unsend:
        if (!await _confirmUnsend()) return;
        _tellFailure(await cubit.unsendMessage(message));
      case _MessageAction.hide:
        if (!await _confirmHide()) return;
        await cubit.hideMessageForMe(message);
      case _MessageAction.report:
        await reportPeerMessage(
          context,
          conversationId: cubit.conversationId,
          message: message,
          peerHandle: conversation.peer.handle,
        );
    }
  }

  /// The actions a decrypted [message] offers the caller now.
  List<_MessageAction> _encryptedActions(
    ThreadState state,
    DecryptedMessage message, {
    required bool canReport,
  }) {
    final delivered =
        message.state == EncryptedMessageState.visible &&
        isConversationId(message.id) &&
        message.progress == SendProgress.delivered;
    final writable = state.conversation?.canReply ?? false;
    final port = _encryptedPort;
    // No "Copy text" on an encrypted message: decrypted text is not put on
    // the clipboard without a security read.
    return [
      if (port != null &&
          writable &&
          delivered &&
          message.mine &&
          _now.difference(message.at) < kMessageEditWindow)
        _MessageAction.edit,
      if (port != null && writable && delivered && message.mine)
        _MessageAction.unsend,
      if (port != null && isConversationId(message.id)) _MessageAction.hide,
      if (canReport) _MessageAction.report,
    ];
  }

  /// Whether the caller can react to [message] now: a stored visible
  /// message of a chat they can write to, with the port there.
  bool _canReact(ThreadState state, DecryptedMessage message) =>
      _encryptedPort != null &&
      (state.conversation?.canReply ?? false) &&
      message.state == EncryptedMessageState.visible &&
      isConversationId(message.id) &&
      message.progress == SendProgress.delivered;

  /// Sets the caller's reaction on [message] to [emoji], or takes it back
  /// when it already is [emoji].
  Future<void> _toggleReaction(
    String conversationId,
    DecryptedMessage message,
    String emoji,
  ) async {
    final port = _encryptedPort;
    if (port == null) return;
    unawaited(HapticFeedback.selectionClick());
    final remove = ownReaction(message.reactions) == emoji;
    _tellPortResult(
      await port.react(conversationId, message.id, emoji, remove: remove),
    );
  }

  /// The long-press menu of a decrypted message, then what was chosen. The
  /// report payload is read only after "Report message" is chosen.
  Future<void> _encryptedMenu(
    Rect anchor,
    ThreadCubit cubit,
    ThreadState state,
    pb.Conversation conversation,
    DecryptedMessage message, {
    required bool canReport,
  }) async {
    final port = _encryptedPort;
    final canReact = _canReact(state, message);
    final choice = await _chooseAction(
      anchor,
      _encryptedActions(state, message, canReport: canReport),
      react: canReact,
      reacted: ownReaction(message.reactions),
    );
    if (!mounted) return;
    final id = cubit.conversationId;
    if (choice is String) {
      await _toggleReaction(id, message, choice);
      return;
    }
    if (choice is! _MessageAction) return;
    switch (choice) {
      case _MessageAction.copy:
        await _copyText(message.text);
      case _MessageAction.edit:
        final text = await _askEditedText(message.text);
        if (text == null || !mounted || port == null) return;
        _tellPortResult(await port.editMessage(id, message.id, text));
      case _MessageAction.unsend:
        if (!await _confirmUnsend() || port == null) return;
        _tellPortResult(await port.deleteForEveryone(id, message.id));
      case _MessageAction.hide:
        if (!await _confirmHide() || port == null) return;
        await port.deleteForMe(id, message.id);
      case _MessageAction.report:
        await reportEncryptedMessage(
          context,
          conversationId: id,
          message: message,
          peerHandle: conversation.peer.handle,
        );
    }
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(kMessageTimerCopied)));
  }

  /// The edit dialog: the text prefilled; the new text (trimmed, not empty,
  /// changed), or null when cancelled.
  Future<String?> _askEditedText(String current) async {
    final text = await showAppDialog<String>(
      context: context,
      maxWidth: AppSize.alertDialogMax,
      builder: (dialogContext) => _EditMessageDialog(current: current),
    );
    return mounted ? text : null;
  }

  Future<bool> _confirmUnsend() async {
    final ok = await showAppAlertConfirm(
      context,
      title: 'Delete for everyone?',
      message:
          'This message will be deleted for everyone in this chat. They may '
          'have seen it already.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    return ok && mounted;
  }

  Future<bool> _confirmHide() async {
    final ok = await showAppAlertConfirm(
      context,
      title: 'Delete for you?',
      message:
          'This message will be removed from this device. Others in the chat '
          'still see it.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    return ok && mounted;
  }

  void _tellFailure(AppException? error) {
    if (error == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(messagingErrorMessage(error))));
  }

  void _tellPortResult(MessageControlResult result) {
    if (!mounted || result == MessageControlResult.done) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(switch (result) {
          MessageControlResult.tooLate =>
            "This message can't be edited anymore.",
          MessageControlResult.unavailable =>
            "Couldn't do that right now. Try again in a moment.",
          MessageControlResult.done => '',
        }),
      ),
    );
  }

  /// The disappearing-messages chooser: plaintext through the server, an
  /// encrypted conversation through the port (inside the encryption).
  Future<void> _chooseMessageTimer(ThreadCubit cubit, ThreadState state) async {
    final port = _encryptedPort;
    final encrypted = state.encrypted || cubit.isMls;
    final current = encrypted
        ? (port == null
              ? 0
              : await port.disappearingTimer(cubit.conversationId))
        : (state.conversation?.messageTtlSeconds.toInt() ?? 0);
    if (!mounted) return;
    final chosen = await showAppSheet<int>(
      context: context,
      builder: (sheetContext) => _MessageTimerSheet(current: current),
    );
    if (chosen == null || chosen == current || !mounted) return;
    if (encrypted) {
      if (port == null) return;
      _tellPortResult(
        await port.setDisappearingTimer(cubit.conversationId, chosen),
      );
    } else {
      _tellFailure(await cubit.setMessageTimer(chosen));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(messageTimerSummary(chosen))));
  }
}

/// The list of timers, the current one checked.
class _MessageTimerSheet extends StatelessWidget {
  const _MessageTimerSheet({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Text(kMessageTimerTitle, style: theme.textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Text(
              'New messages in this chat disappear after the time you '
              'choose. Messages already sent keep their own timer.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final ttl in kMessageTimerChoices)
            ListTile(
              key: ValueKey('message-timer-$ttl'),
              title: Text(messageTimerLabel(ttl)),
              trailing: ttl == current ? const Icon(Icons.check) : null,
              selected: ttl == current,
              onTap: () => Navigator.of(context).pop(ttl),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}

/// The edit dialog. It owns its text controller, so the controller lives as
/// long as the dialog (also through its closing animation).
class _EditMessageDialog extends StatefulWidget {
  const _EditMessageDialog({required this.current});

  final String current;

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.current,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: 'Edit message',
      body: TextField(
        key: const ValueKey('message-edit-field'),
        controller: _controller,
        autofocus: true,
        minLines: 1,
        maxLines: 6,
        maxLength: 280,
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            final next = value.text.trim();
            final ok = next.isNotEmpty && next != widget.current.trim();
            return TextButton(
              key: const ValueKey('message-edit-save'),
              onPressed: ok ? () => Navigator.of(context).pop(next) : null,
              child: const Text('Save'),
            );
          },
        ),
      ],
    );
  }
}
