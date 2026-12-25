part of 'thread_screen.dart';

/// Avatar, name and handle in the header; one button to the profile. Public
/// since then: the draft thread draws the same header.
class ThreadPeerHeader extends StatelessWidget {
  const ThreadPeerHeader({
    super.key,
    required this.peer,
    this.encrypted = false,
    this.shared,
  });

  final bool encrypted;

  /// What the viewer shares with them, after the handle.
  final String? shared;

  final common.AuthorSnapshot peer;

  @override
  Widget build(BuildContext context) {
    final hasName = peer.displayName.isNotEmpty;
    final name = hasName ? peer.displayName : '@${peer.handle}';
    final canOpen = peer.handle.isNotEmpty;
    final verified = verifiedKindOf(
      brand: peer.verified,
      subscriber: peer.subscriptionVerified,
    );
    final label = [
      name,
      // The tick's own node is excluded with the rest: it is said here.
      ?verified?.label,
      if (encrypted)
        'End-to-end encrypted'
      else if (hasName && peer.handle.isNotEmpty)
        '@${peer.handle}',
      ?shared,
      if (canOpen) 'View profile',
    ].join(', ');
    return ThreadTitle(
      name: name,
      avatarUrl: peer.avatarUrl,
      line: encrypted
          ? 'End-to-end encrypted'
          : [
              if (hasName && peer.handle.isNotEmpty) '@${peer.handle}',
              if (shared case final shared?)
                '${shared[0].toLowerCase()}${shared.substring(1)}',
            ].join(', '),
      encrypted: encrypted,
      verified: verified,
      semanticLabel: label,
      onTap: canOpen ? () => _open(context) : null,
    );
  }

  void _open(BuildContext context) =>
      context.push(AppRouter.profilePath(peer.handle));
}

/// The "Conversation info" overflow menu: Block, Report, Delete.
class _InfoMenu extends StatelessWidget {
  const _InfoMenu({
    required this.showEncryption,
    required this.showTimer,
    required this.mute,
    required this.enabled,
    required this.canBlock,
    required this.peerHandle,
    required this.showReport,
    required this.canReport,
    required this.onSelected,
  });

  final bool showEncryption;
  final bool showTimer;
  final ChatAction? mute;
  final bool enabled;
  final bool canBlock;
  final String peerHandle;

  /// The `reports` flag: with it off there is no Report item at all.
  final bool showReport;

  /// False when no report flow is wired: the item stays, disabled.
  final bool canReport;
  final ValueChanged<_MenuAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final handle = peerHandle.isEmpty ? '' : ' @$peerHandle';
    return PopupMenuButton<_MenuAction>(
      tooltip: 'Conversation info',
      enabled: enabled,
      icon: const DzIcon(DzIcons.info, size: AppIconButton.iconSize),
      onSelected: onSelected,
      itemBuilder: (context) => [
        if (showEncryption)
          const PopupMenuItem(
            value: _MenuAction.encryption,
            child: AppMenuItemRow(
              icon: Icons.lock_outline,
              label: kEncryptionEntryLabel,
            ),
          ),
        if (showTimer)
          const PopupMenuItem(
            value: _MenuAction.timer,
            child: AppMenuItemRow(
              icon: Icons.timer_outlined,
              label: kMessageTimerTitle,
            ),
          ),
        if (mute case final mute?)
          PopupMenuItem(
            value: _MenuAction.mute,
            child: AppMenuItemRow(icon: mute.icon, label: mute.label),
          ),
        if (canBlock)
          PopupMenuItem(
            value: _MenuAction.block,
            child: AppMenuItemRow(icon: Icons.block, label: 'Block$handle'),
          ),
        if (showReport)
          PopupMenuItem(
            value: _MenuAction.report,
            enabled: canReport,
            child: AppMenuItemRow(
              icon: Icons.flag_outlined,
              label: 'Report$handle',
            ),
          ),
        const PopupMenuItem(
          value: _MenuAction.delete,
          child: AppMenuItemRow(
            icon: Icons.delete_outline,
            label: 'Delete conversation',
            destructive: true,
          ),
        ),
      ],
    );
  }
}

/// The tablet layout's info button (600-1199dp): the same glyph and tooltip
/// as the menu, opening the chat info side sheet. The chosen action runs the
/// menu's flow from the thread's own context once the sheet has closed.
class _InfoSheetButton extends StatelessWidget {
  const _InfoSheetButton({
    required this.enabled,
    required this.peer,
    required this.canBlock,
    required this.showReport,
    required this.canReport,
    required this.showEncryption,
    required this.showTimer,
    required this.mute,
    required this.onSelected,
  });

  final bool showEncryption;
  final bool showTimer;
  final ChatAction? mute;
  final bool enabled;
  final common.AuthorSnapshot peer;
  final bool canBlock;
  final bool showReport;
  final bool canReport;
  final ValueChanged<_MenuAction> onSelected;

  Future<void> _open(BuildContext context) async {
    final choice = await ThreadInfoSheet.show(
      context,
      peer: peer,
      canBlock: canBlock,
      showReport: showReport,
      canReport: canReport,
      showEncryption: showEncryption,
      showTimer: showTimer,
      mute: mute,
    );
    if (choice == null || !context.mounted) return;
    onSelected(switch (choice) {
      ThreadInfoAction.viewProfile => _MenuAction.viewProfile,
      ThreadInfoAction.encryption => _MenuAction.encryption,
      ThreadInfoAction.timer => _MenuAction.timer,
      ThreadInfoAction.mute => _MenuAction.mute,
      ThreadInfoAction.block => _MenuAction.block,
      ThreadInfoAction.report => _MenuAction.report,
      ThreadInfoAction.delete => _MenuAction.delete,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppIconButton.dz(
      icon: DzIcons.info,
      tooltip: kConversationInfoLabel,
      onPressed: enabled ? () => unawaited(_open(context)) : null,
    );
  }
}

/// Replaces the composer on a conversation nobody can reply to (public since
/// the draft thread uses it too).
class ThreadReadOnlyLine extends StatelessWidget {
  const ThreadReadOnlyLine({super.key, this.text = kThreadReadOnlyText});

  /// The line; [kMessagingReadOnlyText] for read-only Messages.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// A quiet centred row (the encryption note, the plaintext separator), in the
/// bubble column's width, wrapping at any text scale.
class _CentredRow extends StatelessWidget {
  const _CentredRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Center(
        child: DefaultTextStyle.merge(
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Hands [builder] the current [EncryptionStatus], or null with no status
/// cubit in the tree (nothing is added to the tree either way).
class _WithStatus extends StatelessWidget {
  const _WithStatus({required this.cubit, required this.builder});

  final EncryptionStatusCubit? cubit;
  final Widget Function(BuildContext context, EncryptionStatus? status) builder;

  @override
  Widget build(BuildContext context) {
    final cubit = this.cubit;
    if (cubit == null) return builder(context, null);
    return BlocBuilder<EncryptionStatusCubit, EncryptionStatus>(
      bloc: cubit,
      builder: builder,
    );
  }
}

/// The empty state of an encrypted thread: "No messages yet" with the
/// encryption note as its body.
class _EncryptedEmpty extends StatelessWidget {
  const _EncryptedEmpty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: AppEmptyView(
        icon: Icons.chat_bubble_outline,
        title: 'No messages yet',
        action: ConversationEncryptionNote(textAlign: TextAlign.center),
      ),
    );
  }
}
