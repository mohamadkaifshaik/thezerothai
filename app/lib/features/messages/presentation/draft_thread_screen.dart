import '../../../core/widgets/shell/shell_side_column.dart';
import '../../../shared/widgets/post/link_preview/open_link.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import 'widgets/thread_side_boxes.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../graph/presentation/bloc/common_ground_cubit.dart';
import '../../graph/presentation/widgets/common_ground_line.dart';
import '../../graph/presentation/widgets/shared_with_line.dart'
    show commonGroundOf;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../domain/first_message_openers.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../core/vault/vault_status.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/messaging_repository.dart';
import '../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../domain/e2ee/device/encryption_access.dart';
import '../domain/e2ee/device/encryption_device.dart';
import '../domain/messaging_feature_flag.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import 'bloc/message_composer_cubit.dart';
import 'e2ee/encrypted_thread_items.dart';
import 'e2ee/encryption_access_builder.dart';
import 'e2ee/encryption_copy.dart' show kRequiredDraftNoteText;
import 'e2ee/encryption_status.dart';
import 'e2ee/screen_encrypted_port.dart';
import 'e2ee/widgets/thread_status_banner.dart';
import 'thread/unsent_actions.dart';
import 'thread_items.dart' show EncryptedMessageItem;
import 'widgets/message_bubble.dart';
import 'widgets/not_encrypted_note.dart';
import 'thread_screen.dart'
    show ThreadPeerHeader, ThreadReadOnlyLine, kThreadReadOnlyText;
import 'widgets/message_composer.dart';
import 'widgets/outgoing_bubble.dart';

/// `/messages/new/draft`: a thread with someone the
/// caller has no cached conversation with. Nothing exists on the server yet,
/// so nothing is read and nothing polls: it shows the header, an empty
/// thread, the [MessageComposer] and the rows of the first message while it
/// is on its way.
///
/// - The first send goes out with `recipient_user_id`
///   ([MessageComposerCubit] in draft mode, one idempotency key per intent,
///   reused by a retry). The server returns the conversation; the screen then
///   replaces itself with `/messages/<id>` (which renders from the cache the
///   send filled).
/// - A refusal (CANNOT_MESSAGE, a limit, a degraded mode) keeps the screen:
///   the composer shows the friendly text; CANNOT_MESSAGE swaps the composer
///   for [kThreadReadOnlyText].
/// - Reached only by an in-app `push` carrying the [peer] (route `extra`); a
///   reload has no peer and the router sends the caller to the picker.
class DraftThreadScreen extends StatelessWidget {
  const DraftThreadScreen({
    super.key,
    required this.peer,
    this.onConversationCreated,
  });

  final common.AuthorSnapshot peer;

  /// Test seam: replaces the default switch to `/messages/<id>`.
  final void Function(BuildContext context, String conversationId)?
  onConversationCreated;

  @override
  Widget build(BuildContext context) {
    if (!isFeatureEnabled(context, kFeatureMessaging)) {
      return Scaffold(
        appBar: const AppPageBar(title: 'Messages'),
        body: const Center(
          child: AppEmptyView(
            icon: Icons.mail_outline,
            title: "Messages aren't available yet",
          ),
        ),
      );
    }
    // Two ports (see [ScreenEncryptedPort]): the composer always gets the
    // provided one (a first message never skips the port's fail-closed
    // answers); the person's thread watch and the not-encrypted note follow
    // the visible one, which only ever upgrades.
    return ScreenEncryptedPort(
      builder: (context, ports) => BlocProvider<MessageComposerCubit>(
        create: (context) => MessageComposerCubit(
          vaultNotOpen: _vaultNotOpenOf(context),
          // Plan 6 Task 1.B: read live at each send; fails closed.
          encryptionRequired: e2eeRequiredOf(context.read<OnboardingBloc>()),
          repository: context.read<MessagingRepository>(),
          recipientUserId: peer.userId,
          // R1: the person is addressed from this snapshot only.
          recipient: peer,
          encrypted: ports.send,
          outbox: context.read<MessagingRepository>().outbox,
          onConversationCreated: (id) {
            if (!context.mounted) return;
            final handler = onConversationCreated;
            if (handler != null) {
              handler(context, id);
            } else {
              unawaited(
                GoRouter.of(context)
                    .pushReplacement<void>(AppRouter.messagePath(id)),
              );
            }
          },
          onUnexpectedError: context.read<UnexpectedErrorReporter>(),
        ),
        child: _DraftView(peer: peer, port: ports.read),
      ),
    );
  }
}

/// Asks the status (when one is provided) whether the vault is not open.
bool Function() _vaultNotOpenOf(BuildContext context) {
  final status = context.read<EncryptionStatusCubit?>();
  return () => status?.state.vaultNotOpen ?? false;
}

class _DraftView extends StatefulWidget {
  const _DraftView({required this.peer, required this.port});

  final common.AuthorSnapshot peer;

  /// The screen's one port (null: today's draft).
  final EncryptedMessaging? port;

  @override
  State<_DraftView> createState() => _DraftViewState();
}

class _DraftViewState extends State<_DraftView> {
  common.AuthorSnapshot get peer => widget.peer;

  /// The desktop Chat mock's peer card (nothing else exists yet: no
  /// conversation to mute, delete or share plans in), inside the shell from
  /// 1200 dp.
  final _sideColumn = ShellSideColumnLease();

  /// With a port: the person's thread (nothing known yet is an empty `ready`
  /// thread; the first queued message shows as a row, and its conversation
  /// id switches the screen to `/messages/<id>`).
  StreamSubscription<EncryptedThread>? _watch;
  List<EncryptedMessageItem> _rows = const [];

  /// Decrypted rows do not outlive the vault: when its status is not `ready`
  /// they are dropped and not drawn (they come back with the next update).
  EncryptionDevice? _device;

  bool get _vaultReady =>
      _device == null || _device!.vaultStatus.value == VaultStatus.ready;

  void _onVaultStatus() {
    if (!mounted) return;
    // A vault change is what lets a stream that ended be tried again.
    _waitForVaultChange = false;
    _resubscribed = false;
    if (_vaultReady) {
      _startWatch();
    } else if (_rows.isNotEmpty) {
      setState(() => _rows = const []);
    }
  }

  late final UnexpectedErrorReporter _report;

  /// What you share with the person, for the line under their name and the
  /// words to begin with.
  CommonGroundCubit? _common;

  /// Set once a stream ended and was already tried again (or the vault is not
  /// ready): no new subscription until the vault status changes.
  bool _waitForVaultChange = false;

  /// One automatic new subscription per vault change.
  bool _resubscribed = false;

  @override
  void initState() {
    super.initState();
    _report = context.read<UnexpectedErrorReporter>();
    _device = context.read<EncryptionDevice?>();
    _device?.vaultStatus.addListener(_onVaultStatus);
    _startWatch();
    _common = commonGroundOf(context, hosting: true);
    unawaited(_common?.look([peer.userId]));
  }

  void _startWatch() {
    final port = widget.port;
    if (port == null || _watch != null || _waitForVaultChange) return;
    final sub = port
        .watchThread(ThreadRef.recipientOf(peer))
        .listen(
          _onThread,
          // Never the thrown object: a fixed step.
          onError: (Object _, StackTrace stack) =>
              _report(StateError('draftWatch'), stack),
        );
    sub.onDone(() => _onWatchEnded(sub));
    _watch = sub;
  }

  /// The port's stream ENDS when the vault it reads changes. The draft is
  /// still on screen, so it listens to a new stream: once. A new stream that
  /// ends at once, or a vault that is not ready, waits for the next vault
  /// status change instead of looping.
  void _onWatchEnded(StreamSubscription<EncryptedThread> ended) {
    if (!mounted || !identical(_watch, ended)) return;
    _watch = null;
    // The vault it read changed: its decrypted rows are not drawn while the
    // new stream has not answered.
    if (_rows.isNotEmpty) setState(() => _rows = const []);
    if (_resubscribed || !_vaultReady) {
      _waitForVaultChange = true;
      return;
    }
    _resubscribed = true;
    _startWatch();
  }

  @override
  void didUpdateWidget(_DraftView old) {
    super.didUpdateWidget(old);
    // Upgrade-only: a port that appears later is watched; one never goes.
    if (old.port == null) _startWatch();
  }

  void _onThread(EncryptedThread thread) {
    if (!mounted) return;
    setState(() {
      // No system line exists in a thread that has no conversation yet.
      _rows = _vaultReady
          ? buildEncryptedThreadItems(
              thread.entries,
              showLines: false,
            ).whereType<EncryptedMessageItem>().toList(growable: false)
          : const [];
    });
    final id = thread.conversationId;
    if (id != null) context.read<MessageComposerCubit>().conversationKnown(id);
  }

  @override
  void dispose() {
    _device?.vaultStatus.removeListener(_onVaultStatus);
    unawaited(_watch?.cancel());
    unawaited(_common?.close());
    _sideColumn.dispose();
    super.dispose();
  }

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.messagesPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    _sideColumn.set(
      context,
      active: shellSideColumnBeside(context),
      builder: (context) => ThreadSideBoxes(
        peer: peer,
        onViewProfile: peer.handle.isEmpty
            ? null
            : () => context.push(AppRouter.profilePath(peer.handle)),
      ),
    );
    final name = peer.displayName.isEmpty
        ? '@${peer.handle}'
        : peer.displayName;
    return Scaffold(
      body: SafeArea(
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(
                title: name,
                onBack: () => _back(context),
                titleContent: ThreadPeerHeader(peer: peer),
              ),
              Expanded(
                child: BlocBuilder<MessageComposerCubit, MessageComposerState>(
                  buildWhen: (a, b) => a.outgoing != b.outgoing,
                  builder: (context, state) => _rows.isNotEmpty
                      ? _encryptedList(context, name)
                      : state.outgoing.isEmpty
                      ? _FirstMessageHero(peer: peer, ground: _common)
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                          itemCount: state.outgoing.length,
                          itemBuilder: (context, index) {
                            final row = state
                                .outgoing[state.outgoing.length - 1 - index];
                            return OutgoingBubble(
                              key: ValueKey('outgoing-${row.localId}'),
                              message: row,
                              onRetry: (id) => unawaited(
                                context.read<MessageComposerCubit>().retry(id),
                              ),
                            );
                          },
                        ),
                ),
              ),
              BlocSelector<MessageComposerCubit, MessageComposerState, bool>(
                selector: (state) => state.cannotMessage,
                // The status banner sits above the composer of a draft too
                // while a vault on this device blocks messaging.
                builder: (context, cannotMessage) => cannotMessage
                    ? const ThreadReadOnlyLine()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Gone once the port's thread shows a row: that
                          // message is encrypted, whatever it is waiting for.
                          if (_rows.isEmpty)
                            _DraftNotEncryptedNote(
                              hasPort: widget.port != null,
                            ),
                          if (_rows.isEmpty)
                            _Openers(ground: _common, userId: peer.userId),
                          const ConnectedThreadStatusBanner(
                            child: MessageComposer(),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The rows of the person's thread under the first message's place: the
  /// caller's own queued, waiting or not-sent messages (no peer message and
  /// no system line exists before a conversation does).
  Widget _encryptedList(BuildContext context, String peerName) {
    final now = DateTime.now();
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      itemCount: _rows.length,
      itemBuilder: (context, index) {
        final item = _rows[index];
        return MessageBubble.encrypted(
          key: ValueKey('bubble-${item.message.id}'),
          entry: item.message,
          peerName: peerName,
          now: now,
          firstOfGroup: item.firstOfGroup,
          lastOfGroup: item.lastOfGroup,
          use24Hour: use24Hour,
          linksEnabled: item.message.mine,
          onOpenLink: (uri) => unawaited(openExternalLink(context, uri)),
          onRetry: _retryRow,
          onDiscard: (id) => unawaited(_discardRow(id)),
        );
      },
    );
  }

  final UnsentActions _unsent = UnsentActions();

  /// "Discard" under an own row that is not delivered (the first message of
  /// a new conversation included: the port's init discard decides).
  Future<void> _discardRow(String localId) async {
    final composer = context.read<MessageComposerCubit>();
    if (!composer.hasPort) return;
    await _unsent.discard(
      context,
      localId,
      () => composer.discardUnsent(localId),
    );
  }

  void _retryRow(String localId) => unawaited(
    _unsent.retry(
      localId,
      () => context.read<MessageComposerCubit>().retry(localId),
    ),
  );
}

/// "Messages are not end-to-end encrypted." above the composer of a draft,
/// before the first send, for a user with access `full` and a usable vault
/// (security read H1): what the first message is until the pipeline says
/// otherwise. The thread screen's own rule, with no conversation to ask.
/// Under `e2ee_required` (Plan 6 Task 1.B) the first message is never
/// plaintext, so the same place says `kRequiredDraftNoteText` instead (a
/// draft has no earlier messages), decided by the same fail-closed rule the
/// composer's sends use ([e2eeRequiredNow]), live.
class _DraftNotEncryptedNote extends StatelessWidget {
  const _DraftNotEncryptedNote({required this.hasPort});

  /// The screen has a port (its one answer, taken at open).
  final bool hasPort;

  @override
  Widget build(BuildContext context) {
    final requiredOn = context.select(
      (OnboardingBloc bloc) => e2eeRequiredNow(bloc),
    );
    return EncryptionAccessBuilder(
      builder: (context, access) {
        final device = context.read<EncryptionDevice?>();
        final show =
            access == EncryptionAccess.full &&
            hasPort &&
            device?.vaultStatus.value == VaultStatus.ready;
        if (!show) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Center(
            child: NotEncryptedNote(
              textAlign: TextAlign.center,
              encryptionRequired: requiredOn,
              requiredText: kRequiredDraftNoteText,
            ),
          ),
        );
      },
    );
  }
}

/// The empty draft: who the first message goes to, what you share with them
/// and how it arrives. The words to begin with stand over the composer.
class _FirstMessageHero extends StatelessWidget {
  const _FirstMessageHero({required this.peer, required this.ground});

  final common.AuthorSnapshot peer;
  final CommonGroundCubit? ground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = peer.displayName.isEmpty
        ? '@${peer.handle}'
        : peer.displayName;
    final body = theme.textTheme.bodyLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // Centred while it fits; scrolls on a short window or at a large text
    // scale instead of overflowing.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppMessagesLayout.heroWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    ExcludeSemantics(
                      child: AppAvatar(
                        url: peer.avatarUrl,
                        radius: AppMessagesLayout.heroAvatar / 2,
                        name: name,
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        'Say hello to $name',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    CommonGroundLine(
                      cubit: ground,
                      userId: peer.userId,
                      builder: (context, line) => line == null
                          ? const SizedBox.shrink()
                          : Text(
                              line,
                              textAlign: TextAlign.center,
                              style: body,
                            ),
                    ),
                    Text(
                      'Unless you follow each other, your first message '
                      'arrives as a request.',
                      textAlign: TextAlign.center,
                      style: body,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Words to begin with, over the empty field: a tap puts them in it. They go
/// once something is written or sent.
class _Openers extends StatelessWidget {
  const _Openers({required this.ground, required this.userId});

  final CommonGroundCubit? ground;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final ground = this.ground;
    if (ground == null) return const SizedBox.shrink();
    return BlocSelector<MessageComposerCubit, MessageComposerState, bool>(
      selector: (state) => state.draft.text.isEmpty && state.outgoing.isEmpty,
      builder: (context, empty) => !empty
          ? const SizedBox.shrink()
          : BlocSelector<
              CommonGroundCubit,
              Map<String, graph.CommonGround>,
              graph.CommonGround?
            >(
              bloc: ground,
              selector: (people) => people[userId],
              builder: (context, shared) {
                final openers = firstMessageOpeners(shared);
                if (openers.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.smd,
                    0,
                    AppSpacing.smd,
                    AppSpacing.sm,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final opener in openers)
                          AppFilterPill(
                            // A long title stays whole, over two lines.
                            label: opener,
                            maxLines: 3,
                            selected: false,
                            onPressed: () => context
                                .read<MessageComposerCubit>()
                                .textChanged(opener),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
