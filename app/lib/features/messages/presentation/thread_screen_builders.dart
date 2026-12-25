part of 'thread_screen.dart';

extension _ThreadViewBuilders on _ThreadViewState {
  Widget _header(
    ThreadCubit cubit,
    ThreadState state,
    bool graphEnabled,
    bool reportsEnabled, {
    required bool infoSheet,
  }) {
    final conversation = state.conversation;
    if (state.status == ThreadStatus.unavailable || conversation == null) {
      return AppBackHeader(
        title: 'Conversation',
        onBack: _back,
        showBack: !ConversationsMasterScope.shownOf(context),
      );
    }
    final peer = conversation.peer;
    final name = peer.displayName.isEmpty
        ? '@${peer.handle}'
        : peer.displayName;
    // Someone who writes for the first time: who they are, not how to go on.
    final request = isReceivedRequest(conversation);
    return AppBackHeader(
      title: name,
      onBack: _back,
      showBack: !ConversationsMasterScope.shownOf(context),
      titleContent: request
          ? SharedLineBuilder(
              userId: peer.userId,
              builder: (context, line) =>
                  ThreadPeerHeader(peer: peer, shared: line),
            )
          : ThreadPeerHeader(peer: peer, encrypted: state.encrypted),
      actions: request
          ? [
              // At large text the name keeps the room; it opens the profile too.
              if (peer.handle.isNotEmpty &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.3)
                AppTextAction(
                  label: 'View profile',
                  onPressed: () =>
                      context.push(AppRouter.profilePath(peer.handle)),
                ),
              const SizedBox(width: AppSpacing.sm),
            ]
          : [
              if (state.status == ThreadStatus.ready && _searchEnabled)
                AppIconButton.dz(
                  icon: DzIcons.search,
                  tooltip: 'Search this conversation',
                  onPressed: _openSearch,
                ),
              if (state.status == ThreadStatus.ready)
                infoSheet
                    ? _InfoSheetButton(
                        enabled:
                            !state.deleting && !state.accepting && !_blocking,
                        peer: peer,
                        canBlock:
                            graphEnabled &&
                            peer.userId.isNotEmpty &&
                            !state.peerBlocked,
                        showReport: reportsEnabled,
                        canReport:
                            widget.onReport != null && peer.userId.isNotEmpty,
                        showEncryption: _showEncryptionEntry(state),
                        showTimer: _showTimerEntry(cubit, state),
                        mute: _muteEntry(state, organized: _organized),
                        onSelected: (action) =>
                            _onMenu(action, cubit, conversation),
                      )
                    : _InfoMenu(
                        showEncryption: _showEncryptionEntry(state),
                        showTimer: _showTimerEntry(cubit, state),
                        mute: _muteEntry(state, organized: _organized),
                        enabled:
                            !state.deleting && !state.accepting && !_blocking,
                        canBlock:
                            graphEnabled &&
                            peer.userId.isNotEmpty &&
                            !state.peerBlocked,
                        peerHandle: peer.handle,
                        showReport: reportsEnabled,
                        // A deleted-account peer has no user id to report.
                        canReport:
                            widget.onReport != null && peer.userId.isNotEmpty,
                        onSelected: (action) =>
                            _onMenu(action, cubit, conversation),
                      ),
            ],
    );
  }

  /// R11 and the blocked statuses: the thread is known to be encrypted and
  /// this device cannot read it now. Checked before `state.encrypted`, which
  /// never unlatches, so decrypted text stops being drawn the moment the vault
  /// closes.
  bool _noVault(ThreadState state, EncryptionStatus? status) =>
      state.mls && (state.vaultBlocked || (status?.vaultNotOpen ?? false));

  Widget _content(
    ThreadCubit cubit,
    ThreadState state,
    bool reportsEnabled, {
    required EncryptionStatus? status,
    required EncryptionAccess encryption,
  }) {
    final noVault = _noVault(state, status);
    // What the vault holds is shown while the server has not answered, or
    // cannot be reached, whatever else is known of the conversation (R6).
    final stored = state.encrypted && !noVault && state.entries.isNotEmpty;
    switch (state.status) {
      case ThreadStatus.loading || ThreadStatus.error when stored:
        break;
      case ThreadStatus.unavailable:
        return const Center(
          child: AppEmptyView(
            icon: Icons.chat_bubble_outline,
            title: kThreadUnavailableText,
          ),
        );
      case ThreadStatus.loading:
        return const ThreadSkeleton();
      case ThreadStatus.error:
        final error = state.error;
        return Center(
          child: AppEmptyView(
            icon: Icons.error_outline,
            title: error == null
                ? "Couldn't load this conversation."
                : messagingErrorMessage(error),
            action: error == null || noticeCanRetry(error)
                ? AppPillButton(
                    label: 'Retry',
                    variant: AppButtonVariant.outline,
                    onPressed: cubit.refresh,
                  )
                : null,
          ),
        );
      case ThreadStatus.ready:
        break;
    }
    return Column(
      children: [
        if (state.notice != null)
          AppNoticeBanner(
            message: conversationsNoticeMessage(state.notice!),
            onRetry: noticeCanRetry(state.notice!) ? cubit.refresh : null,
          ),
        if (state.encrypted && !noVault)
          PinnedBar(
            pinned: state.pinned,
            onOpen: (id) => unawaited(_reveal(id)),
          ),
        Expanded(
          child: BlocBuilder<MessageComposerCubit, MessageComposerState>(
            buildWhen: (a, b) => a.outgoing != b.outgoing,
            builder: (context, composer) {
              final outgoing = _visibleOutgoing(composer, state);
              if (state.encrypted && !noVault) {
                // Nothing is drawn until the port's first thread arrived.
                if (state.security == null) return const ThreadSkeleton();
                return MediaSendsBuilder(
                  scope: ChatScope.conversation(cubit.conversationId),
                  builder: (context, photos) =>
                      state.entries.isNotEmpty ||
                          state.unreadableUnsent.isNotEmpty ||
                          outgoing.isNotEmpty ||
                          photos.isNotEmpty
                      ? _messages(
                          cubit,
                          state,
                          outgoing,
                          reportsEnabled,
                          photos: photos,
                        )
                      : const _EncryptedEmpty(),
                );
              }
              return state.hasMessages || outgoing.isNotEmpty
                  ? _messages(
                      cubit,
                      state,
                      outgoing,
                      reportsEnabled,
                      placeholders: noVault,
                    )
                  : _noMessages(state);
            },
          ),
        ),
      ],
    );
  }

  /// The rows of an encrypted thread, newest first: the port's entries, the
  /// encryption note above the oldest loaded one once nothing older is in the
  /// vault, and above that, the earlier plaintext messages of the cache (older
  /// than the oldest entry) under one separator (security read M12). Server
  /// text newer than the boundary is never drawn; with no entry yet, or while
  /// older rows exist in the vault, no plaintext row is drawn.
  List<ThreadItem> _encryptedItems(ThreadState state) {
    // A request waiting for this user, or one this user sent, shows no lines
    // and no alert (gate 5.3); the messages and their send states stay.
    final security = state.security;
    final rows = [
      // Own unsent rows that no longer open here are the newest: first.
      for (var i = 0; i < state.unreadableUnsent.length; i++)
        UnreadableUnsentItem(
          i,
          state.unreadableUnsent[i],
          setAside: state.setAsideUnsent.contains(state.unreadableUnsent[i]),
        ),
      ...buildEncryptedThreadItems(
        state.entries,
        showLines:
            security == null ||
            !(security.sentRequest ||
                security.state == ConversationEncryptionState.pendingRequest),
      ),
    ];
    if (state.encryptedHasMore || state.entries.isEmpty) return rows;
    final boundary = state.entries.last.at;
    final earlier = [
      for (final m in state.messages)
        if (m.mlsGeneration.toInt() == 0 &&
            m.ciphertext.isEmpty &&
            m.state != MessageState.MESSAGE_STATE_DELETED_ACCOUNT &&
            m.state != MessageState.MESSAGE_STATE_REMOVED &&
            m.hasCreatedAt() &&
            m.createdAt.toDateTime().isBefore(boundary))
          m,
    ];
    return [
      ...rows,
      if (earlier.isNotEmpty) const PlaintextBoundaryItem(),
      ...buildThreadItems(earlier),
    ];
  }

  /// The rows still on their way, newest first: those the thread does not
  /// hold yet (a sent row hides once its id is in the list, deduped by id).
  List<OutgoingMessage> _visibleOutgoing(
    MessageComposerState composer,
    ThreadState state,
  ) {
    if (composer.outgoing.isEmpty) return const [];
    final held = {for (final m in state.messages) m.id};
    return [
      for (final m in composer.outgoing.reversed)
        if (m.sent == null || !held.contains(m.sent!.id)) m,
    ];
  }

  Widget _noMessages(ThreadState state) {
    return state.refreshing
        ? const ThreadSkeleton()
        : const Center(
            child: AppEmptyView(
              icon: Icons.chat_bubble_outline,
              title: 'No messages yet',
              subtitle: 'Messages in this conversation will show here.',
            ),
          );
  }

  Widget _messages(
    ThreadCubit cubit,
    ThreadState state,
    List<OutgoingMessage> outgoing,
    bool reportsEnabled, {
    List<MediaSend> photos = const [],
    bool placeholders = false,
  }) {
    final items = state.encrypted && !placeholders
        ? _encryptedItems(state)
        : buildThreadItems([
            // A disappearing message leaves the screen when its time is up,
            // before the next read drops it from the cache.
            for (final m in state.messages)
              if (placeholders || !messageDisappeared(m, _now)) m,
          ]);
    final conversation = state.conversation;
    final peer = conversation?.peer;
    // The thread's own copy keeps its bare '@' when there is no handle.
    final label = peerLabel(peer);
    final peerName = label.isEmpty ? '@' : label;
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final seenId = _seenMessageId(state, conversation);
    // Row keys must be unique: the day separator above the earlier plaintext
    // rows and the one above the first encrypted row can share a day, and two
    // children with one key would be matched to one index on a rebuild.
    final seen = <String, int>{};
    String unique(String key) {
      final n = seen[key] = (seen[key] ?? 0) + 1;
      return n == 1 ? key : '$key#$n';
    }

    final keys = [
      for (final p in photos) unique('photo-${p.localId}'),
      for (final m in outgoing) unique('outgoing-${m.localId}'),
      for (final i in items) unique(i.key),
    ];
    return ThreadList(
      controller: _controller,
      keys: keys,
      topWhenShort: state.encrypted,
      // Taps and scrolls start with a pointer down: the thread stays hot.
      onTouched: cubit.noteInput,
      newest: _newest,
      heldBack: state.encrypted ? 0 : state.pendingNew,
      onNewest: () => _jumpToNewest(cubit),
      footer: _olderFooter(cubit, state),
      rowBuilder: (context, index) {
        if (index < photos.length) {
          final photo = photos[index];
          return MediaSendBubble(
            send: photo,
            now: _now,
            onOpenLink: _openLink,
            quote: switch (replyTarget(
              state.entries,
              photo.content.replyToMessageId,
            )) {
              null => null,
              final m => replyLines(quoteOfEntry(m), peerName: peerName),
            },
          );
        }
        index -= photos.length;
        if (index < outgoing.length) {
          final row = outgoing[index];
          // Own messages stack: the gap shows only above the
          // first of a run.
          final olderIsOwn = index + 1 < outgoing.length
              ? true
              : items.isNotEmpty &&
                    items.first is MessageItem &&
                    (items.first as MessageItem).message.fromSelf;
          return OutgoingBubble(
            message: row,
            onRetry: (id) =>
                unawaited(context.read<MessageComposerCubit>().retry(id)),
            topGap: olderIsOwn ? AppSpacing.xs : AppSpacing.sm,
            quote: switch (replyTarget(state.entries, row.replyToMessageId)) {
              null => null,
              final m => replyLines(quoteOfEntry(m), peerName: peerName),
            },
          );
        }
        final item = items[index - outgoing.length];
        return switch (item) {
          MessageItem() => _selectable(
            item.message.id,
            selectable: !placeholders,
            MessageBubble(
              message: item.message,
              peerName: peerName,
              now: _now,
              firstOfGroup: item.firstOfGroup,
              lastOfGroup: item.lastOfGroup,
              use24Hour: use24Hour,
              isMls: placeholders,
              seenAt: !placeholders && item.message.id == seenId
                  ? conversation!.peerReadAt.toDateTime()
                  : null,
              linksEnabled:
                  !placeholders &&
                  messageLinksEnabled(conversation, item.message),
              onOpenLink: _openLink,
              onOpenPost: placeholders ? null : _openPost,
              onReport:
                  !placeholders &&
                      reportsEnabled &&
                      conversation != null &&
                      canReportMessage(item.message)
                  ? (anchor) => unawaited(
                      _plainMessageMenu(
                        anchor,
                        cubit,
                        state,
                        conversation,
                        item.message,
                        canReport: true,
                      ),
                    )
                  : null,
              onActions: !placeholders && conversation != null
                  ? (anchor) => unawaited(
                      _plainMessageMenu(
                        anchor,
                        cubit,
                        state,
                        conversation,
                        item.message,
                        canReport: false,
                      ),
                    )
                  : null,
            ),
          ),
          DaySeparatorItem() => ThreadPill(
            text: formatDaySeparator(item.day, _now),
          ),
          EncryptedMessageItem() => _replyable(
            state,
            item.message,
            (reply) => MessageBubble.encrypted(
              entry: item.message,
              peerName: peerName,
              now: _now,
              firstOfGroup: item.firstOfGroup,
              lastOfGroup: item.lastOfGroup,
              use24Hour: use24Hour,
              // A stranger's link is plain text until accepted.
              linksEnabled:
                  item.message.mine ||
                  (conversation != null &&
                      conversation.state !=
                          ConversationState.CONVERSATION_STATE_REQUEST),
              onOpenLink: _openLink,
              onOpenPost: _openPost,
              onRetry: _retryEncrypted,
              onDiscard: (id) => unawaited(_discardEncrypted(id)),
              onReply: reply,
              quote: switch (item.message.quote) {
                null => null,
                final q => replyLines(q, peerName: peerName),
              },
              onOpenQuote: switch (item.message.quote) {
                null || ReplyQuote(kind: ReplyQuoteKind.gone) => null,
                final q => () => unawaited(
                  _reveal(q.messageId, notReached: kReplyTooFarBack),
                ),
              },
              attachment: _attachmentOf(
                cubit.conversationId,
                item.message,
                // A request's photo waits for a tap.
                autoLoad:
                    item.message.mine ||
                    (conversation != null &&
                        conversation.state !=
                            ConversationState.CONVERSATION_STATE_REQUEST),
              ),
              onToggleReaction: _canReact(state, item.message)
                  ? (emoji) => unawaited(
                      _toggleReaction(
                        cubit.conversationId,
                        item.message,
                        emoji,
                      ),
                    )
                  : null,
              onReport:
                  reportsEnabled &&
                      conversation != null &&
                      item.message.canReport &&
                      !item.message.mine &&
                      item.message.state == EncryptedMessageState.visible &&
                      isConversationId(item.message.id)
                  ? (anchor) => unawaited(
                      _encryptedMenu(
                        anchor,
                        cubit,
                        state,
                        conversation,
                        item.message,
                        canReport: true,
                      ),
                    )
                  : null,
              onActions:
                  conversation != null &&
                      messageActions(_encryptedFacts(state, item.message))
                          .isNotEmpty
                  ? (anchor) => unawaited(
                      _encryptedMenu(
                        anchor,
                        cubit,
                        state,
                        conversation,
                        item.message,
                        canReport: false,
                      ),
                    )
                  : null,
            ),
          ),
          UnreadableUnsentItem() => UnreadableUnsentRow(
            setAside: item.setAside,
            onDelete: _deletingUnreadable.contains(item.handle)
                ? null
                : () => unawaited(_deleteUnreadable(item.handle)),
          ),
          SystemLineItem() => SystemLineRow(
            line: item.line,
            peerName: peerName,
          ),
          OwnDeviceAlertItem() => OwnDeviceAlert(
            onCheckDevices: () =>
                unawaited(context.push<void>(AppRouter.encryptionSettingsPath)),
          ),
          PlaintextBoundaryItem() => const _CentredRow(
            child: Text(kNotEncryptedAboveText, textAlign: TextAlign.center),
          ),
        };
      },
    );
  }

  /// The caller's newest message the peer has read ("Seen"), or null: the
  /// server sets `peer_read_at` only with read receipts on for both sides.
  String? _seenMessageId(ThreadState state, pb.Conversation? conversation) {
    if (conversation == null || !conversation.hasPeerReadAt()) return null;
    final readAt = conversation.peerReadAt.toDateTime();
    for (final m in state.messages) {
      if (m.fromSelf &&
          m.hasCreatedAt() &&
          !m.createdAt.toDateTime().isAfter(readAt)) {
        return m.id;
      }
    }
    return null;
  }

  /// The bubble of [message], which a swipe replies to where that can be done.
  Widget _replyable(
    ThreadState state,
    DecryptedMessage message,
    Widget Function(VoidCallback? reply) bubble,
  ) {
    final reply = _canReply(state, message) ? () => _startReply(message) : null;
    return _selectable(
      message.id,
      selectable: messageActions(_encryptedFacts(state, message))
          .contains(MessageAction.select),
      SwipeToReply(onReply: reply, child: bubble(reply)),
    );
  }

  /// A message that a jump can go to and that can be selected.
  Widget _selectable(String id, Widget child, {required bool selectable}) =>
      RevealedMessage(
        jump: _jump,
        id: id,
        child: SelectableMessage(
          selection: _selection,
          id: id,
          selectable: selectable,
          child: child,
        ),
      );

  Widget _olderFooter(ThreadCubit cubit, ThreadState state) {
    if (state.loadingMore) {
      return const AppLoadMoreFooter.loading();
    }
    if (state.loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Center(
          child: AppPillButton(
            label: "Couldn't load earlier messages. Retry",
            variant: AppButtonVariant.text,
            onPressed: cubit.retryLoadMore,
          ),
        ),
      );
    }
    return SizedBox(height: state.encrypted ? 12 : AppSpacing.md);
  }

  /// The bottom of a ready thread: the read-only line, or the request area
  /// and the composer. A received request shows the banner INSTEAD of the
  /// composer (Accept brings the composer); the sender's note sits above it.
  ///
  /// Encrypted threads: [threadBottomOf] decides what replaces or accompanies
  /// the composer (no-vault notice, status card, state notice, read-only line).
  Widget _bottom(
    ThreadCubit cubit,
    ThreadState state,
    bool graphEnabled,
    bool reportsEnabled,
    bool canAccept, {
    required EncryptionStatus? status,
    required EncryptionAccess encryption,
    required EncryptionStatusCubit? statusCubit,
  }) {
    if (state.status != ThreadStatus.ready) return const SizedBox.shrink();
    if (state.readOnly) return const ThreadReadOnlyLine();
    final conversation = state.conversation;
    final received = conversation != null && isReceivedRequest(conversation);
    final security = state.security;
    final kind = threadBottomOf(
      receivedRequest: received,
      messagingReadOnly: !canAccept,
      mls: state.mls,
      vaultBlocked: state.vaultBlocked,
      status: status,
      access: encryption,
      security: security,
    );
    final peer = conversation?.peer;
    final peerName = peer == null || peer.displayName.isEmpty
        ? '@${peer?.handle ?? ''}'
        : peer.displayName;
    Widget notice({required bool replaces}) {
      final s = security!;
      final canBlock =
          s.state == ConversationEncryptionState.changesBlocked &&
          graphEnabled &&
          peer != null &&
          peer.userId.isNotEmpty &&
          !state.peerBlocked;
      return ConversationStateNotice(
        security: s,
        peerName: peerName,
        resetting: state.resetting,
        focusFirstAction: replaces,
        onBlock: canBlock ? () => unawaited(_block(cubit, peer)) : null,
        // The state table gives Reset to these three states only.
        onReset: !s.sentRequest && _offersReset(s.state)
            ? () => unawaited(_resetEncryption(cubit))
            : null,
      );
    }

    Widget deviceNotice() {
      const line = ThreadReadOnlyLine(text: kNotOnThisDeviceText);
      if (encryption != EncryptionAccess.unsupported) return line;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          line,
          AppPillButton(
            label: kUnsupportedEncryptionHelp,
            variant: AppButtonVariant.text,
            onPressed: () =>
                context.push<void>(AppRouter.encryptionSettingsPath),
          ),
        ],
      );
    }

    final bannerBuilder = widget.bannerBuilder;
    // The sender's waiting note promises sends, so read-only mode (no Accept)
    // shows only the received-request banner.
    final banner =
        conversation == null ||
            bannerBuilder == null ||
            (!canAccept && !isReceivedRequest(conversation))
        ? null
        : bannerBuilder(
            context,
            conversation,
            _requestActions(
              cubit,
              state,
              conversation,
              graphEnabled,
              reportsEnabled,
              canAccept,
            ),
          );
    if (banner != null && received) {
      // A received request keeps its banner; with no usable vault the reason
      // sits above it (the read-only line, or the status banner).
      switch (kind) {
        case ThreadBottom.notOnThisDevice:
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [deviceNotice(), banner],
          );
        case ThreadBottom.statusCard:
          return ConnectedThreadStatusBanner(child: banner);
        default:
          return banner;
      }
    }

    switch (kind) {
      case ThreadBottom.notOnThisDevice:
        return deviceNotice();
      case ThreadBottom.statusCard:
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: const SingleChildScrollView(
            child: ConnectedEncryptionStatusCard(),
          ),
        );
      case ThreadBottom.waiting:
        return const SizedBox.shrink();
      case ThreadBottom.readOnlyLine:
        return const ThreadReadOnlyLine(text: kMessagingReadOnlyText);
      case ThreadBottom.noticeInstead:
        // A sent request keeps its waiting note above the notice.
        return banner == null
            ? notice(replaces: true)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [banner, notice(replaces: true)],
              );
      case ThreadBottom.ordinary:
      case ThreadBottom.ordinaryWithNotice:
        break;
    }
    // Above the composer, in this order: the not-encrypted statement of a
    // thread known to be plaintext (access full only, security read H1), then
    // the state notice. Under `e2ee_required` (Plan 6 Task 1.B) no new
    // message there is plaintext: the statement is `kRequiredNoteText`.
    final above = <Widget>[
      if (encryption == EncryptionAccess.full &&
          state.knownPlain &&
          !state.mls &&
          !received)
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Center(
            child: NotEncryptedNote(
              textAlign: TextAlign.center,
              encryptionRequired: _encryptionRequired,
            ),
          ),
        ),
      if (kind == ThreadBottom.ordinaryWithNotice) notice(replaces: false),
    ];
    final composerBuilder = widget.composerBuilder;
    final composer = composerBuilder == null
        ? const SizedBox.shrink()
        : EditLastScope(
            editLast: () => _editLast(cubit),
            child: composerBuilder(context, conversation),
          );
    // The status banner sits directly above the composer of every thread
    // while a vault on this device blocks messaging (a thread whose messaging
    // is read-only draws its own line instead and needs none).
    final bottom = canAccept
        ? ConnectedThreadStatusBanner(child: composer)
        : composer;
    final parts = [...above, ?banner, bottom];
    return parts.length == 1
        ? bottom
        : Column(mainAxisSize: MainAxisSize.min, children: parts);
  }

  /// The state table offers Reset encryption in these states only.
  static bool _offersReset(ConversationEncryptionState s) =>
      s == ConversationEncryptionState.waitingForDevice ||
      s == ConversationEncryptionState.stuck ||
      s == ConversationEncryptionState.changesBlocked;

  /// Asks first, then resets this conversation's encryption through the cubit;
  /// a failure is shown by the `resetError` listener.
  Future<void> _resetEncryption(ThreadCubit cubit) async {
    if (cubit.state.resetting) return;
    final confirmed = await showAppAlertConfirm(
      context,
      title: kConversationResetTitle,
      message: kConversationResetMessage,
      confirmLabel: kConversationResetConfirm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await cubit.resetEncryption();
  }

  ThreadRequestActions _requestActions(
    ThreadCubit cubit,
    ThreadState state,
    pb.Conversation conversation,
    bool graphEnabled,
    bool reportsEnabled,
    bool canAccept,
  ) {
    final peer = conversation.peer;
    // Block stays visible while it runs (the banner turns every button off).
    final canBlock =
        graphEnabled && peer.userId.isNotEmpty && !state.peerBlocked;
    final canReport =
        widget.onReport != null &&
        peer.userId.isNotEmpty &&
        reportsEnabled;
    return ThreadRequestActions(
      // No Accept in read-only mode (it needs `messaging`).
      accept: canAccept ? () => unawaited(_accept(cubit)) : null,
      delete: () => unawaited(_delete(cubit, request: true)),
      block: canBlock ? () => unawaited(_block(cubit, peer)) : null,
      report: canReport ? () => widget.onReport!(context, conversation) : null,
      accepting: state.accepting,
      deleting: state.deleting,
      blocking: _blocking,
      // An unknown one is never called "not encrypted".
      notEncrypted: !state.mls && (!cubit.hasPort || state.knownPlain),
    );
  }
}
