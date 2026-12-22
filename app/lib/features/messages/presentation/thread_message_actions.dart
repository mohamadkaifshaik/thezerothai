part of 'thread_screen.dart';

/// The message controls of a thread (edit, delete for everyone, delete for
/// me, copy) and the disappearing-messages timer: the menus, the dialogs and
/// the calls into [ThreadCubit] (plaintext) or the encrypted port.
extension _ThreadMessageActions on _ThreadViewState {
  EncryptedMessaging? get _encryptedPort => context.read<ThreadCubit>().port;

  /// What decides the menu of a plaintext [message].
  MessageFacts _plainFacts(
    ThreadState state,
    pb.Message message, {
    required bool canReport,
  }) => MessageFacts(
    chat: MessageChat.plain,
    mine: message.fromSelf,
    shown: message.state == MessageState.MESSAGE_STATE_VISIBLE,
    hasText: message.text.isNotEmpty,
    // Only plaintext the server still has can be edited there.
    known: !message.textRemoved && message.ciphertext.isEmpty,
    age: message.hasCreatedAt()
        ? _now.difference(message.createdAt.toDateTime())
        : null,
    writable: state.conversation?.canReply ?? false,
    canEdit: _canWrite(state),
    canReport: canReport,
  );

  /// The long-press menu of a plaintext message, then what was chosen.
  Future<void> _plainMessageMenu(
    MessageMenuAnchor anchor,
    ThreadCubit cubit,
    ThreadState state,
    pb.Conversation conversation,
    pb.Message message, {
    required bool canReport,
  }) async {
    final choice = await showMessageMenu(
      context,
      anchor: anchor,
      actions: messageActions(
        _plainFacts(state, message, canReport: canReport),
      ),
    );
    if (choice is! MessageAction || !mounted) return;
    switch (choice) {
      case MessageAction.reply:
        break; // Never offered: a plaintext message can't say it is one.
      case MessageAction.copy:
        await _copyText(message.text);
      case MessageAction.edit:
        context.read<MessageComposerCubit>().startEdit(
          message.id,
          message.text,
          encrypted: false,
          save: (text) async {
            final error = await cubit.editMessage(message, text);
            return error == null ? null : messagingErrorMessage(error);
          },
        );
      case MessageAction.deleteForEveryone:
        if (!await _confirmUnsend()) return;
        _tellFailure(await cubit.unsendMessage(message));
      case MessageAction.deleteForMe:
        if (!await _confirmHide()) return;
        await cubit.hideMessageForMe(message);
      case MessageAction.report:
        await reportPeerMessage(
          context,
          conversationId: cubit.conversationId,
          message: message,
          peerHandle: conversation.peer.handle,
        );
    }
  }

  /// What decides the menu of a decrypted [message].
  MessageFacts _encryptedFacts(
    ThreadState state,
    DecryptedMessage message, {
    bool canReport = false,
  }) {
    final port = _encryptedPort != null;
    return MessageFacts(
      chat: MessageChat.encrypted,
      mine: message.mine,
      shown:
          message.state == EncryptedMessageState.visible &&
          isConversationId(message.id) &&
          message.progress == SendProgress.delivered,
      hasText: message.text.isNotEmpty,
      known: !message.needsUpdate,
      stored: port && isConversationId(message.id),
      age: _now.difference(message.at),
      writable: port && (state.conversation?.canReply ?? false),
      canEdit: port && _canWrite(state) && (state.security?.canSend ?? false),
      canReply: _canReply(state, message),
      canReport: canReport,
    );
  }

  /// The encrypted image of [message] in this conversation, or null.
  Widget? _photoOf(
    String? conversationId,
    DecryptedMessage message, {
    required bool autoLoad,
  }) {
    final media = message.media;
    if (media == null || conversationId == null) return null;
    return ChatImageView(
      key: ValueKey('photo-${media.objectId}'),
      scope: ChatScope.conversation(conversationId),
      media: media,
      autoLoad: autoLoad,
    );
  }

  /// Whether the caller can react to [message] now.
  bool _canReact(ThreadState state, DecryptedMessage message) =>
      canReactTo(_encryptedFacts(state, message));

  /// Whether a reply to [message] can be started now: the flag is on, the
  /// composer is there and can send, and both sides have the message.
  bool _canReply(ThreadState state, DecryptedMessage message) {
    return _repliesEnabled &&
        _encryptedPort != null &&
        _canWrite(state) &&
        (state.security?.canSend ?? false) &&
        canReplyTo(message);
  }

  /// Whether the composer is there: what [_bottom] draws under the thread.
  bool _canWrite(ThreadState state) {
    final conversation = state.conversation;
    return _messagingFull &&
        widget.composerBuilder != null &&
        conversation != null &&
        conversation.canReply &&
        !state.readOnly &&
        !isReceivedRequest(conversation);
  }

  void _startReply(DecryptedMessage message) =>
      context.read<MessageComposerCubit>().startReply(message.id);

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
    MessageMenuAnchor anchor,
    ThreadCubit cubit,
    ThreadState state,
    pb.Conversation conversation,
    DecryptedMessage message, {
    required bool canReport,
  }) async {
    final port = _encryptedPort;
    final facts = _encryptedFacts(state, message, canReport: canReport);
    final choice = await showMessageMenu(
      context,
      anchor: anchor,
      actions: messageActions(facts),
      react: canReactTo(facts),
      reacted: ownReaction(message.reactions),
    );
    if (!mounted) return;
    final id = cubit.conversationId;
    if (choice is String) {
      await _toggleReaction(id, message, choice);
      return;
    }
    if (choice is! MessageAction) return;
    switch (choice) {
      case MessageAction.reply:
        _startReply(message);
      case MessageAction.copy:
        await _copyText(message.text);
      case MessageAction.edit:
        if (port == null) return;
        context.read<MessageComposerCubit>().startEdit(
          message.id,
          message.text,
          encrypted: true,
          save: (text) async =>
              _controlProblem(await port.editMessage(id, message.id, text)),
        );
      case MessageAction.deleteForEveryone:
        if (!await _confirmUnsend() || port == null) return;
        _tellPortResult(await port.deleteForEveryone(id, message.id));
      case MessageAction.deleteForMe:
        if (!await _confirmHide() || port == null) return;
        await port.deleteForMe(id, message.id);
      case MessageAction.report:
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

  Future<bool> _confirmUnsend() async =>
      await confirmDeleteForEveryone(context) && mounted;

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
    final problem = _controlProblem(result);
    if (!mounted || problem == null) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(problem)));
  }

  static String? _controlProblem(MessageControlResult result) =>
      switch (result) {
        MessageControlResult.done => null,
        MessageControlResult.tooLate => kMessageEditTooLateText,
        MessageControlResult.editLimit => kMessageEditLimitText,
        MessageControlResult.unavailable =>
          "Couldn't do that right now. Try again in a moment.",
      };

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
      builder: (sheetContext) => MessageTimerSheet(current: current),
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
