import '../../../core/widgets/shell_side_column.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import 'widgets/thread_side_boxes.dart';

import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:flutter/foundation.dart' show ValueListenable;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/feature_flags/ui_shell_feature_flag.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll_constants.dart';
import '../../../core/widgets/shell_geometry.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../shared/widgets/primitives/app_avatar.dart';
import '../../../shared/widgets/primitives/app_back_header.dart';
import '../../../shared/widgets/primitives/app_empty_view.dart';
import '../../../shared/widgets/primitives/app_main_column.dart';
import '../../../shared/widgets/primitives/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/app_notice_banner.dart';
import '../../../shared/widgets/primitives/app_sheet.dart';
import '../../../shared/widgets/post/post_card.dart' show launchPostLink;
import '../../moderation/domain/reports_feature_flag.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../graph/presentation/bloc/relationship_cubit.dart';
import '../../graph/presentation/graph_error_messages.dart';
import '../../notifications/domain/notifications_feature_flag.dart';
import '../../notifications/presentation/bloc/push_cubit.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../profile/presentation/widgets/block_confirmation_dialog.dart';
import '../data/messaging_repository.dart';
import '../data/timer_thread_poller.dart';
import '../domain/message_search.dart';
import '../domain/messaging_feature_flag.dart'
    show e2eeRequiredNow, e2eeRequiredOf;
import '../domain/messaging_feature_gate.dart';
import '../domain/thread_poller.dart';
import '../domain/thread_push_coverage.dart';
import '../../../core/vault/vault_status.dart';
import '../domain/e2ee/encrypted_messaging.dart';
import '../domain/e2ee/encryption_access.dart';
import '../domain/e2ee/encryption_device.dart';
import 'e2ee/connected_encryption_status_card.dart';
import 'e2ee/conversation_encryption_panel.dart';
import 'e2ee/encryption_copy.dart';
import 'e2ee/encryption_error_messages.dart';
import 'e2ee/encryption_status.dart';
import 'e2ee/thread_bottom.dart';
import 'e2ee/widgets/conversation_encryption_note.dart';
import 'e2ee/widgets/conversation_state_notice.dart';
import 'e2ee/widgets/thread_status_banner.dart';
import 'widgets/not_encrypted_note.dart';
import 'e2ee/widgets/own_device_alert.dart';
import 'e2ee/widgets/system_line_row.dart';
import 'e2ee/widgets/unreadable_unsent_row.dart';
import 'e2ee/encrypted_thread_items.dart';
import 'e2ee/encryption_access_builder.dart';
import 'e2ee/screen_encrypted_port.dart';
import 'bloc/message_composer_cubit.dart';
import 'bloc/messages_badge_cubit.dart';
import 'bloc/thread_cubit.dart';
import 'messaging_error_messages.dart';
import 'report_conversation.dart';
import 'thread_items.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_search_panel.dart';
import 'widgets/messaging_access_builder.dart';
import 'widgets/outgoing_bubble.dart';
import 'widgets/request_banner.dart';
import 'widgets/thread_info_sheet.dart';
import 'widgets/thread_push_scope.dart';
import '../../../shared/widgets/primitives/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/app_dialog.dart';

/// The line that replaces the composer on a read-only conversation.
const kThreadReadOnlyText = "You can't reply to this conversation";

/// The line that replaces the composer when messaging is off for this caller
/// but not for everyone: list, read, delete, report and
/// block still work.
const kMessagingReadOnlyText = "You can't send messages right now.";

/// Shown for a malformed id, NOT_FOUND, a non-participant and a deleted
/// conversation alike.
const kThreadUnavailableText = "This conversation isn't available";

/// The toast after a request was deleted, as the "Conversation
/// deleted". Accept has none: the composer appearing is the answer.
const kRequestDeletedText = 'Request deleted';

/// What the "Delete this request?" dialog says (founder-approved wording): the
/// sender is not told, and a sender who can still send may message again.
const kDeleteRequestDetail =
    "They won't be told. If they still can, they may message you again.";

/// How close to the newest message (dp) still counts as "at the bottom".
const double kThreadAtBottomSlack = 24;

/// Builds the poller of a conversation. [pull] is the cubit's poll; the
/// default is a [TimerThreadPoller] on the repository's read hold.
typedef ThreadPollerBuilder = ThreadPoller Function(
  Future<PollResult> Function() pull,
  MessagingRepository repository,
);

/// Builds the request area at the bottom of a conversation: the
/// received-request banner (it replaces the composer), the sender's waiting
/// note (above the composer), or null for none. [actions] is what its buttons
/// call.
typedef ThreadBannerBuilder = Widget? Function(
  BuildContext context,
  pb.Conversation conversation,
  ThreadRequestActions actions,
);

/// `/messages/:id`: one conversation.
///
/// - A reversed message list (newest at the bottom): own bubbles on the
///   brand gradient, the peer's on the light bubble, grouped by sender with the time
///   under the last of a group and a separator per day. Cache first, one
///   refresh on open, older pages on scroll up.
/// - [ThreadPoller] runs while the app is in the foreground and this route is
///   on top (the `setVisible` feed below); a tap or scroll calls `noteInput`.
///   Nothing is live: delivery is bounded by the poll interval.
/// - New messages while the reader is at the bottom just appear; otherwise a
///   "New messages" pill. MarkConversationRead runs on open and when messages
///   arrive while visible, only with unread above 0.
/// - Info menu: Block (the graph flow), Report (the [onReport] seam;
///   hidden with `reports` off, disabled until it is wired) and Delete
///   conversation. On the tablet layout (`ui_shell` + `ui_tablet`,
///   600-1199dp) the same button opens the chat info side sheet instead
///   ([ThreadInfoSheet]: the peer's profile card, then the same actions);
///   phones and desktop keep the menu.
/// - A long press on a peer's visible bubble offers "Report message"
///   (`reports` on): the shared report sheet with the message target; the
///   thread does not change.
/// - Read-only (`can_reply` false, or a send answered CANNOT_MESSAGE): no
///   composer, the line [kThreadReadOnlyText].
/// - Sends: a [MessageComposerCubit] is provided next to the
///   `ThreadCubit`. Its outgoing rows draw at the bottom of the list as
///   [OutgoingBubble]s, hidden once the thread holds the server's message (deduped
///   by id); a send scrolls to the newest.
///
/// Seams for later tickets:
/// - [composerBuilder] draws the composer under the list when the
///   conversation can be replied to (the router passes a `MessageComposer`).
/// - [bannerBuilder] draws the request area at the bottom: the
///   "`name` wants to message you" banner with Accept, Delete and Block
///   replaces the composer of a received request; the sender's waiting note
///   sits above the composer. Accept moves the conversation to the Inbox and
///   the composer appears.
/// - [onReport] opens the report sheet for the peer's account.
/// - The cubit is provided above [ThreadScreen]'s view, so `ThreadCubit`
///   methods (`onPush`) can be reached with `context.read`.
class ThreadScreen extends StatelessWidget {
  const ThreadScreen({
    super.key,
    required this.conversationId,
    this.pollerBuilder,
    this.composerBuilder,
    this.bannerBuilder,
    this.onReport,
    this.onOpenLink,
    this.now,
    this.highlightMessageId,
  });

  final String conversationId;

  /// A message to scroll to and highlight on open (a search result's `?m=`).
  final String? highlightMessageId;

  /// Test seam: the poller. Defaults to a [TimerThreadPoller].
  final ThreadPollerBuilder? pollerBuilder;

  /// The composer, shown only when the conversation can be replied to.
  final Widget Function(BuildContext context, pb.Conversation? conversation)?
  composerBuilder;

  /// The request banner or note at the bottom (null for none).
  final ThreadBannerBuilder? bannerBuilder;

  /// Opens the report flow for the peer's account. Null leaves "Report"
  /// in the menu disabled (with `reports` off the item is not shown at all).
  final void Function(BuildContext context, pb.Conversation conversation)?
  onReport;

  /// Opens an `http(s)` link; defaults to the external browser.
  final void Function(Uri uri)? onOpenLink;

  /// Test seam: the clock relative times are drawn against.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    // `readOnly` keeps the thread (read, delete, report, block) and
    // drops the composer and Accept.
    return MessagingAccessBuilder(
      builder: (context, access) => access == MessagingAccess.hidden
          ? Scaffold(
              appBar: AppBar(title: const Text('Messages')),
              body: const Center(
                child: AppEmptyView(
                  icon: Icons.mail_outline,
                  title: "Messages aren't available yet",
                ),
              ),
            )
          : _body(context),
    );
  }

  Widget _body(BuildContext context) {
    // Two ports (see [ScreenEncryptedPort]): the composer ALWAYS gets the
    // provided port (a send never skips the port's fail-closed answers), the
    // thread draws from it only while the access shows it, and takes it later
    // when the access opens up (upgrade-only, [_PortUpgrade]).
    return ScreenEncryptedPort(
      builder: (context, ports) => MultiBlocProvider(
        providers: [
          BlocProvider<ThreadCubit>(
            create: (context) => _createThreadCubit(context, ports.read),
          ),
          BlocProvider<MessageComposerCubit>(
            create: (context) {
              final thread = context.read<ThreadCubit>();
              final status = context.read<EncryptionStatusCubit?>();
              final onboarding = context.read<OnboardingBloc>();
              return MessageComposerCubit(
                vaultNotOpen: () => status?.state.vaultNotOpen ?? false,
                // Plan 6 Task 1.B: read live at each send; fails closed
                // while the flag set is unknown or another user's.
                encryptionRequired: e2eeRequiredOf(onboarding),
                repository: context.read<MessagingRepository>(),
                conversationId: conversationId,
                outbox: context.read<MessagingRepository>().outbox,
                // A plaintext thread sends through the port too and gets
                // `notEncrypted` back (the port reads the cache only, with no
                // vault).
                encrypted: ports.send,
                onActivity: thread.noteInput,
                onSent: thread.noteSent,
                onCannotMessage: thread.markCannotMessage,
                onUnexpectedError: context.read<UnexpectedErrorReporter>(),
              );
            },
          ),
        ],
        // The badge knows this conversation is open; a foreground push
        // for it pulls the thread.
        child: _PortUpgrade(
          port: ports.read,
          child: ThreadPushScope(
            conversationId: conversationId,
            child: _ThreadView(
              composerBuilder: composerBuilder,
              bannerBuilder: bannerBuilder,
              onReport: onReport,
              onOpenLink: onOpenLink,
              now: now,
              highlightMessageId: highlightMessageId,
            ),
          ),
        ),
      ),
    );
  }

  ThreadCubit _createThreadCubit(
    BuildContext context,
    EncryptedMessaging? port,
  ) {
    final repository = context.read<MessagingRepository>();
    final report = context.read<UnexpectedErrorReporter>();
    final push = context.read<PushCubit>();
    final onboarding = context.read<OnboardingBloc>();
    late final ThreadCubit cubit;
    Future<PollResult> pull() => cubit.pull();
    final poller = pollerBuilder != null
        ? pollerBuilder!(pull, repository)
        : TimerThreadPoller(
            pull: pull,
            rateLimitHold: repository.rateLimitHold,
            // Android with push that can reach this thread: the hot interval
            // is 30 s (D7). Asked at every schedule, so a muted or request
            // conversation, the flag off, or a registration that is not (or
            // no longer) answered polls at 15 s.
            pushCoverage: () => pushCoversThread(
              deviceRegistered: push.pushCoversThreads,
              notificationsEnabled: onboarding.state.enabledFeatures.contains(
                kFeatureNotifications,
              ),
              conversation: cubit.state.conversation,
            ),
            onError: report,
          );
    // Encrypted messaging is absent today (no provider) and ignored with
    // access `hidden` ([port] is then null): the thread is exactly the
    // plaintext thread.
    final device = context.read<EncryptionDevice?>();
    cubit = ThreadCubit(
      repository: repository,
      poller: poller,
      conversationId: conversationId,
      onUnexpectedError: report,
      onOpenedUnread: context.read<MessagesBadgeCubit>().clearUnread,
      encrypted: port,
      vaultUsable: () => device?.vaultStatus.value == VaultStatus.ready,
    )..load();
    return cubit;
  }
}

enum _MenuAction { viewProfile, encryption, block, report, delete }

/// How the thread names the peer in its copy: the display name, else the
/// `@handle`, else '' (the copy's own fallback applies).
String _peerLabel(common.AuthorSnapshot? peer) {
  if (peer == null) return '';
  if (peer.displayName.isNotEmpty) return peer.displayName;
  return peer.handle.isEmpty ? '' : '@${peer.handle}';
}

/// The Encryption entry: an encrypted thread whose security is known and is
/// not an incoming request (nothing to compare there).
bool _showEncryptionEntry(ThreadState state) {
  final security = state.security;
  return state.encrypted &&
      security != null &&
      security.state != ConversationEncryptionState.pendingRequest;
}

/// Hands the thread cubit the read port when the screen's access opens up
/// after the cubit was made without one (upgrade-only).
class _PortUpgrade extends StatefulWidget {
  const _PortUpgrade({required this.port, required this.child});

  final EncryptedMessaging? port;
  final Widget child;

  @override
  State<_PortUpgrade> createState() => _PortUpgradeState();
}

class _PortUpgradeState extends State<_PortUpgrade> {
  @override
  void didUpdateWidget(_PortUpgrade old) {
    super.didUpdateWidget(old);
    final port = widget.port;
    if (old.port == null && port != null) {
      context.read<ThreadCubit>().usePort(port);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ThreadView extends StatefulWidget {
  const _ThreadView({
    required this.composerBuilder,
    required this.bannerBuilder,
    required this.onReport,
    required this.onOpenLink,
    required this.now,
    required this.highlightMessageId,
  });

  final String? highlightMessageId;
  final Widget Function(BuildContext, pb.Conversation?)? composerBuilder;
  final ThreadBannerBuilder? bannerBuilder;
  final void Function(BuildContext, pb.Conversation)? onReport;
  final void Function(Uri)? onOpenLink;
  final DateTime? now;

  @override
  State<_ThreadView> createState() => _ThreadViewState();
}

class _ThreadViewState extends State<_ThreadView> with WidgetsBindingObserver {
  final ScrollController _controller = ScrollController();
  bool _blocking = false;
  late DateTime _now = widget.now ?? DateTime.now();
  bool _appVisible = true;
  bool _routeVisible = true;
  RelationshipCubit? _relationship;

  /// The message a search result pointed at, tinted until [_highlightTimer].
  String? _highlightId;
  final GlobalKey _highlightKey = GlobalKey(debugLabel: 'search-highlight');
  Timer? _highlightTimer;
  StreamSubscription<ThreadState>? _readyWait;
  bool _revealing = false;

  /// Scrolls to [id] and highlights it. Pages back while the thread does not
  /// hold it (bounded); a message older than the 200 this device keeps for the
  /// chat cannot be reached, which is said, not hidden.
  Future<void> _reveal(String id) async {
    if (_revealing || !mounted) return;
    _revealing = true;
    try {
      final cubit = context.read<ThreadCubit>();
      // An encrypted thread holds its rows as port entries, under the same
      // message id the vault search reports (plan 5b Task 14, carried item
      // 5); without this the reveal paged back 12 times and said the message
      // was too old.
      bool held() => cubit.state.encrypted
          ? cubit.state.entries.any((e) => e.id == id)
          : cubit.state.messages.any((m) => m.id == id);
      bool more() => cubit.state.encrypted
          ? cubit.state.encryptedHasMore
          : cubit.state.hasMore;
      for (var i = 0; i < 12 && !held() && more(); i++) {
        await cubit.loadMore();
        if (!mounted) return;
      }
      if (!held()) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'That message is older than this device keeps for the chat.',
              ),
            ),
          );
        return;
      }
      setState(() => _highlightId = id);
      _highlightTimer?.cancel();
      _highlightTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _highlightId = null);
      });
      // The list is lazy and reversed: step toward the older end until the
      // keyed row is built, then centre it.
      for (var step = 0; step < 60; step++) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || !_controller.hasClients) return;
        final target = _highlightKey.currentContext;
        if (target != null && target.mounted) {
          await Scrollable.ensureVisible(
            target,
            alignment: 0.5,
            duration: Duration.zero,
          );
          return;
        }
        final position = _controller.position;
        if (position.pixels >= position.maxScrollExtent) return;
        _controller.jumpTo(
          (position.pixels + position.viewportDimension * 0.8).clamp(
            0.0,
            position.maxScrollExtent,
          ),
        );
      }
    } finally {
      _revealing = false;
    }
  }

  /// The in-chat search: this conversation only (sheet on a phone, dialog on
  /// wider screens). A hit closes it and reveals the message here.
  Future<void> _openSearch() async {
    final id = context.read<ThreadCubit>().conversationId;
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final hit = await (wide
        ? showAppMaterialDialog<MessageSearchHit>(
            context: context,
            builder: (context) => Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 560,
                  maxHeight: 640,
                ),
                child: _searchPanel(context, id),
              ),
            ),
          )
        : showAppSheet<MessageSearchHit>(
            context: context,
            material: const MaterialSheetOptions(
              isScrollControlled: true,
              useSafeArea: true,
            ),
            builder: (context) => SizedBox(
              height: MediaQuery.sizeOf(context).height,
              child: _searchPanel(context, id),
            ),
          ));
    if (hit != null && mounted) unawaited(_reveal(hit.message.id));
  }

  Widget _searchPanel(BuildContext context, String id) => MessageSearchPanel(
    conversationId: id,
    onClose: () => Navigator.of(context).pop(),
    onOpenHit: (hit) => Navigator.of(context).pop(hit),
  );

  /// The desktop Chat mock's side column (peer card, shared plans, the info
  /// menu's actions), inside the shell from 1200 dp.
  final _sideColumn = ShellSideColumnLease();

  void _lendSideColumn(
    ThreadCubit cubit, {
    required bool graphEnabled,
    required bool reportsEnabled,
  }) {
    final graphRepository = graphEnabled
        ? context.read<GraphRepository?>()
        : null;
    final beaconsRepository =
        isFeatureEnabled(context, kFeatureBeacons) &&
            isFeatureEnabled(context, kFeatureChatSharedPlans)
        ? context.read<BeaconsRepository?>()
        : null;
    _sideColumn.set(
      context,
      active: shellSideColumnBeside(context),
      builder: (_) => BlocBuilder<ThreadCubit, ThreadState>(
        bloc: cubit,
        buildWhen: (a, b) =>
            a.conversation != b.conversation ||
            a.status != b.status ||
            a.deleting != b.deleting ||
            a.accepting != b.accepting ||
            a.peerBlocked != b.peerBlocked ||
            a.encrypted != b.encrypted ||
            a.security?.state != b.security?.state,
        builder: (context, state) {
          final conversation = state.conversation;
          if (state.status != ThreadStatus.ready || conversation == null) {
            return const SizedBox.shrink();
          }
          final peer = conversation.peer;
          final enabled = !state.deleting && !state.accepting && !_blocking;
          void run(_MenuAction action) {
            if (mounted) unawaited(_onMenu(action, cubit, conversation));
          }

          final handle = peer.handle.isEmpty ? '' : ' @${peer.handle}';
          return ThreadSideBoxes(
            peer: peer,
            silent: conversation.silent,
            graphRepository: graphRepository,
            beaconsRepository: beaconsRepository,
            onViewProfile: peer.handle.isEmpty
                ? null
                : () => run(_MenuAction.viewProfile),
            actions: [
              if (_showEncryptionEntry(state))
                ThreadSideAction(
                  icon: Icons.lock_outline,
                  label: kEncryptionEntryLabel,
                  onTap: enabled ? () => run(_MenuAction.encryption) : null,
                ),
              if (graphEnabled && peer.userId.isNotEmpty && !state.peerBlocked)
                ThreadSideAction(
                  icon: Icons.block,
                  label: 'Block$handle',
                  onTap: enabled ? () => run(_MenuAction.block) : null,
                ),
              if (reportsEnabled)
                ThreadSideAction(
                  icon: Icons.flag_outlined,
                  label: 'Report$handle',
                  onTap:
                      enabled &&
                          widget.onReport != null &&
                          peer.userId.isNotEmpty
                      ? () => run(_MenuAction.report)
                      : null,
                ),
              ThreadSideAction(
                icon: Icons.delete_outline,
                label: 'Delete conversation',
                destructive: true,
                onTap: enabled ? () => run(_MenuAction.delete) : null,
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onScroll);
    // A vault that becomes usable (or stops being) re-runs the cubit's rules.
    _vaultStatus = context.read<EncryptionDevice?>()?.vaultStatus
      ?..addListener(_onVaultChanged);
    final target = widget.highlightMessageId;
    if (target != null && target.isNotEmpty) {
      final cubit = context.read<ThreadCubit>();
      if (cubit.state.status == ThreadStatus.ready) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(target));
      } else {
        _readyWait = cubit.stream.listen((state) {
          if (state.status != ThreadStatus.ready) return;
          unawaited(_readyWait?.cancel());
          _readyWait = null;
          unawaited(_reveal(target));
        });
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Covered by another page (the peer's profile): not visible, no polling.
    _routeVisible = TickerMode.valuesOf(context).enabled;
    _syncVisible();
  }

  ValueListenable<VaultStatus>? _vaultStatus;

  void _onVaultChanged() {
    if (mounted) context.read<ThreadCubit>().refreshVault();
  }

  @override
  void dispose() {
    _vaultStatus?.removeListener(_onVaultChanged);
    _highlightTimer?.cancel();
    unawaited(_readyWait?.cancel());
    _sideColumn.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_relationship?.close());
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is a system sheet or an unfocused desktop window: still on
    // screen. Hidden (tab hidden on the web, app in the background) is not.
    switch (state) {
      case AppLifecycleState.resumed:
        _appVisible = true;
        if (mounted && widget.now == null) _now = DateTime.now();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _appVisible = false;
      case AppLifecycleState.inactive:
        break;
    }
    if (mounted) {
      setState(() {});
      _syncVisible();
    }
  }

  void _syncVisible() {
    context.read<ThreadCubit>().setVisible(_appVisible && _routeVisible);
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final cubit = context.read<ThreadCubit>();
    final position = _controller.position;
    cubit.setAtBottom(position.pixels <= kThreadAtBottomSlack);
    if (position.maxScrollExtent > 0 &&
        position.pixels >= kPrefetchFraction * position.maxScrollExtent) {
      unawaited(cubit.loadMore());
    }
  }

  /// A short thread that does not fill the screen can never be scrolled up:
  /// ask for the older page right away.
  void _maybeFill() {
    if (!mounted || !_controller.hasClients) return;
    if (_controller.position.maxScrollExtent <= 0) {
      unawaited(context.read<ThreadCubit>().loadMore());
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.messagesPath);
    }
  }

  Future<void> _openLink(Uri uri) async {
    final handler = widget.onOpenLink;
    if (handler != null) {
      handler(uri);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (!await launchPostLink(uri)) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Couldn't open link.")));
    }
  }

  /// "Not sent. Tap to retry" on a retryable row of an encrypted thread. The
  /// port owns the retry; a failure is reported as a fixed StateError.
  void _retryEncrypted(String localId) {
    final composer = context.read<MessageComposerCubit>();
    if (!composer.hasPort) return;
    // One call per row at a time: a double tap retries once.
    if (!_retrying.add(localId)) return;
    // The composer's retry calls `retrySend` and reports a failure as a fixed
    // StateError.
    unawaited(
      composer.retry(localId).whenComplete(() => _retrying.remove(localId)),
    );
  }

  final Set<String> _retrying = {};

  /// One discard per row at a time: a double tap asks once.
  final Set<String> _discarding = {};

  /// "Discard" under an own row that is not delivered: the port's answer, and
  /// its line when the answer needs one (`held` is "may still be delivered",
  /// never "discarded"; the thread shows `discarded` and `delivered` itself).
  Future<void> _discardEncrypted(String localId) async {
    final composer = context.read<MessageComposerCubit>();
    if (!composer.hasPort || !_discarding.add(localId)) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final answer = await composer.discardUnsent(localId);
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

  /// One delete per unreadable row at a time (the handle is only compared,
  /// never shown or logged).
  final Set<String> _deletingUnreadable = {};

  /// "Delete" on an unreadable unsent row: the handle goes back to the port
  /// unchanged. The port does not send the rows that waited behind it, so
  /// when own rows are still waiting the user is offered one retry.
  Future<void> _deleteUnreadable(String handle) async {
    final composer = context.read<MessageComposerCubit>();
    final cubit = context.read<ThreadCubit>();
    if (!composer.hasPort || _deletingUnreadable.contains(handle)) return;
    // The row shows its Delete disabled while the call runs.
    setState(() => _deletingUnreadable.add(handle));
    final messenger = ScaffoldMessenger.of(context);
    try {
      final deleted = await composer.deleteUnreadableUnsent(handle);
      if (!deleted || !mounted) return;
      // Oldest waiting own row first: the head of the queue.
      final waiting = cubit.state.entries.whereType<DecryptedMessage>().where(
        (m) => m.mine && m.progress == SendProgress.waiting,
      );
      if (waiting.isEmpty) return;
      final oldest = waiting.last.id;
      // The port sends nothing past an unreadable row: while others remain
      // the retry would do nothing, so only the line shows.
      final othersLeft = cubit.state.unreadableUnsent.isNotEmpty;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text(kUnsentDeletedWaitingText),
            action: othersLeft
                ? null
                : SnackBarAction(
                    label: kUnsentRetryWaitingAction,
                    onPressed: () => unawaited(composer.retry(oldest)),
                  ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _deletingUnreadable.remove(handle));
      } else {
        _deletingUnreadable.remove(handle);
      }
    }
  }

  /// A shared post's card opens the post in the app (GetPost decides again).
  void _openPost(String postId) =>
      unawaited(context.push<void>(AppRouter.postPath(postId)));

  void _jumpToNewest(ThreadCubit cubit) {
    cubit.showNew();
    if (!_controller.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(0);
    } else {
      unawaited(
        _controller.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  Future<void> _onMenu(
    _MenuAction action,
    ThreadCubit cubit,
    pb.Conversation conversation,
  ) async {
    switch (action) {
      case _MenuAction.viewProfile:
        if (conversation.peer.handle.isEmpty) return;
        unawaited(
          context.push<void>(AppRouter.profilePath(conversation.peer.handle)),
        );
      case _MenuAction.encryption:
        unawaited(
          showConversationEncryption(
            context,
            conversationId: cubit.conversationId,
            peerName: _peerLabel(conversation.peer),
            initialSecurity: cubit.state.security,
            securityChanges: cubit.stream.map((s) => s.security),
            initialEntries: cubit.state.entries,
            entryChanges: cubit.stream.map((s) => s.entries),
          ),
        );
      case _MenuAction.block:
        await _block(cubit, conversation.peer);
      case _MenuAction.report:
        widget.onReport?.call(context, conversation);
      case _MenuAction.delete:
        await _delete(cubit, request: isReceivedRequest(conversation));
    }
  }

  Future<void> _block(ThreadCubit cubit, common.AuthorSnapshot peer) async {
    if (_blocking) return;
    final confirmed = await showBlockConfirmationDialog(context);
    if (!confirmed || !mounted) return;
    final repository = context.read<GraphRepository>();
    final messenger = ScaffoldMessenger.of(context);
    // Kept for the screen's life: a retry after a failed block reuses the
    // cubit's idempotency key.
    final relationship = _relationship ??= RelationshipCubit(
      graphRepository: repository,
      userId: peer.userId,
      initial:
          repository.cached(peer.userId) ??
          graph.Relationship(userId: peer.userId),
    );
    setState(() => _blocking = true);
    await relationship.block();
    if (mounted) setState(() => _blocking = false);
    final error = relationship.state.error;
    messenger.hideCurrentSnackBar();
    if (error != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(relationshipErrorMessage(error))),
      );
      return;
    }
    cubit.markPeerBlocked();
    messenger.showSnackBar(SnackBar(content: Text('Blocked @${peer.handle}')));
  }

  Future<void> _accept(ThreadCubit cubit) async {
    if (cubit.state.accepting || cubit.state.deleting || _blocking) return;
    final messenger = ScaffoldMessenger.of(context);
    final error = await cubit.acceptRequest();
    messenger.hideCurrentSnackBar();
    if (error != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(messagingErrorMessage(error))),
      );
    }
  }

  /// The `message_search` flag, read in [build] (a `select` is only allowed
  /// there) for the header builder below.
  bool _searchEnabled = false;

  /// `e2ee_required` (Plan 6 Task 1.B), selected in [build] with the same
  /// fail-closed rule the composer's sends use ([e2eeRequiredNow]: required
  /// while the flag set is unknown or another user's), so the note never says
  /// "not end-to-end encrypted" while sends are refused: a thread that is not
  /// encrypted yet then says `kRequiredNoteText`.
  bool _encryptionRequired = false;

  bool _searchFlag(BuildContext context) {
    try {
      return isFeatureEnabled(context, kFeatureMessageSearch);
    } on ProviderNotFoundException {
      return false;
    }
  }

  Future<void> _delete(ThreadCubit cubit, {bool request = false}) async {
    if (cubit.state.accepting || cubit.state.deleting || _blocking) return;
    final confirmed = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          request ? 'Delete this request?' : 'Delete this conversation?',
        ),
        content: Text(
          request
              ? kDeleteRequestDetail
              : 'It only removes the conversation for you. The other person '
                    'keeps their copy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final error = await cubit.deleteConversation();
    messenger.hideCurrentSnackBar();
    if (error != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(messagingErrorMessage(error))),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(request ? kRequestDeletedText : 'Conversation deleted'),
      ),
    );
    if (mounted) _back();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ThreadCubit>();
    // Read here: `select` is only allowed in `build`, not in a builder.
    final graphEnabled = isFeatureEnabled(context, kFeatureGraph);
    final reportsEnabled = isFeatureEnabled(context, kFeatureReports);
    _searchEnabled = _searchFlag(context);
    _encryptionRequired = context.select(
      (OnboardingBloc bloc) => e2eeRequiredNow(bloc),
    );
    // The tablet layout (600-1199dp, `ui_shell` + `ui_tablet`) has the chat
    // info side sheet in place of the menu (tablet plan section 4.2).
    final infoSheet =
        ShellBand.of(MediaQuery.sizeOf(context).width).isTablet &&
        isFeatureEnabled(context, kFeatureUiShell) &&
        isFeatureEnabled(context, kFeatureUiTablet);
    _lendSideColumn(
      cubit,
      graphEnabled: graphEnabled,
      reportsEnabled: reportsEnabled,
    );
    // Absent today (nothing provides it): the thread is then today's.
    final statusCubit = context.watch<EncryptionStatusCubit?>();
    return MessagingAccessBuilder(
      builder: (context, access) => EncryptionAccessBuilder(
        builder: (context, encryption) => _scaffold(
          cubit,
          graphEnabled: graphEnabled,
          reportsEnabled: reportsEnabled,
          canAccept: access == MessagingAccess.full,
          infoSheet: infoSheet,
          encryption: encryption,
          statusCubit: statusCubit,
        ),
      ),
    );
  }

  Widget _scaffold(
    ThreadCubit cubit, {
    required bool graphEnabled,
    required bool reportsEnabled,
    required bool canAccept,
    required bool infoSheet,
    required EncryptionAccess encryption,
    required EncryptionStatusCubit? statusCubit,
  }) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.light
          ? AppThread.canvas
          : null,
      body: SafeArea(
        child: AppMainColumn(
          child: MultiBlocListener(
            listeners: [
              BlocListener<ThreadCubit, ThreadState>(
                listenWhen: (a, b) =>
                    a.messages != b.messages ||
                    a.hasMore != b.hasMore ||
                    a.entries != b.entries ||
                    a.encryptedHasMore != b.encryptedHasMore,
                listener: (context, state) {
                  if (widget.now == null) _now = DateTime.now();
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => _maybeFill(),
                  );
                },
              ),
              // CANNOT_MESSAGE: the thread went read-only; say why once.
              BlocListener<ThreadCubit, ThreadState>(
                listenWhen: (a, b) => !a.cannotMessage && b.cannotMessage,
                listener: (context, state) => ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text(CannotMessageException.userMessage),
                    ),
                  ),
              ),
              // A refused or failed reset is said once, by its reason.
              BlocListener<ThreadCubit, ThreadState>(
                listenWhen: (a, b) =>
                    b.resetError != null &&
                    !identical(a.resetError, b.resetError),
                listener: (context, state) => ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        conversationResetErrorMessage(state.resetError!),
                      ),
                    ),
                  ),
              ),
              // A new send scrolls to the newest message.
              BlocListener<MessageComposerCubit, MessageComposerState>(
                listenWhen: (a, b) => b.outgoing.length > a.outgoing.length,
                listener: (context, state) => _jumpToNewest(cubit),
              ),
            ],
            child: _WithStatus(
              cubit: statusCubit,
              builder: (context, status) => Column(
                children: [
                  BlocBuilder<ThreadCubit, ThreadState>(
                    buildWhen: (a, b) =>
                        a.conversation != b.conversation ||
                        a.status != b.status ||
                        a.deleting != b.deleting ||
                        a.accepting != b.accepting ||
                        a.peerBlocked != b.peerBlocked ||
                        a.encrypted != b.encrypted ||
                        a.security?.state != b.security?.state,
                    builder: (context, state) => _header(
                      cubit,
                      state,
                      graphEnabled,
                      reportsEnabled,
                      infoSheet: infoSheet,
                    ),
                  ),
                  Expanded(
                    child: BlocBuilder<ThreadCubit, ThreadState>(
                      builder: (context, state) => _content(
                        cubit,
                        state,
                        reportsEnabled,
                        status: status,
                        encryption: encryption,
                      ),
                    ),
                  ),
                  BlocBuilder<ThreadCubit, ThreadState>(
                    buildWhen: (a, b) =>
                        a.status != b.status ||
                        a.conversation != b.conversation ||
                        a.peerBlocked != b.peerBlocked ||
                        a.cannotMessage != b.cannotMessage ||
                        a.accepting != b.accepting ||
                        a.deleting != b.deleting ||
                        a.mls != b.mls ||
                        a.knownPlain != b.knownPlain ||
                        a.encrypted != b.encrypted ||
                        a.vaultBlocked != b.vaultBlocked ||
                        a.security != b.security ||
                        a.resetting != b.resetting,
                    builder: (context, state) => _bottom(
                      cubit,
                      state,
                      graphEnabled,
                      canAccept,
                      status: status,
                      encryption: encryption,
                      statusCubit: statusCubit,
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

  Widget _header(
    ThreadCubit cubit,
    ThreadState state,
    bool graphEnabled,
    bool reportsEnabled, {
    required bool infoSheet,
  }) {
    final conversation = state.conversation;
    if (state.status == ThreadStatus.unavailable || conversation == null) {
      return AppBackHeader(title: 'Conversation', onBack: _back);
    }
    final peer = conversation.peer;
    final name = peer.displayName.isEmpty
        ? '@${peer.handle}'
        : peer.displayName;
    return AppBackHeader(
      title: name,
      onBack: _back,
      verticalPadding: state.encrypted ? 5.5 : AppSpacing.sm,
      dividerColor: AppPostDetail.rule(context),
      titleContent: ThreadPeerHeader(peer: peer, encrypted: state.encrypted),
      actions: [
        if (state.status == ThreadStatus.ready && _searchEnabled)
          IconButton(
            tooltip: 'Search this conversation',
            onPressed: _openSearch,
            icon: const Icon(Icons.search),
          ),
        if (state.status == ThreadStatus.ready)
          infoSheet
              ? _InfoSheetButton(
                  enabled: !state.deleting && !state.accepting && !_blocking,
                  peer: peer,
                  canBlock:
                      graphEnabled &&
                      peer.userId.isNotEmpty &&
                      !state.peerBlocked,
                  showReport: reportsEnabled,
                  canReport: widget.onReport != null && peer.userId.isNotEmpty,
                  showEncryption: _showEncryptionEntry(state),
                  onSelected: (action) => _onMenu(action, cubit, conversation),
                )
              : _InfoMenu(
                  showEncryption: _showEncryptionEntry(state),
                  enabled: !state.deleting && !state.accepting && !_blocking,
                  canBlock:
                      graphEnabled &&
                      peer.userId.isNotEmpty &&
                      !state.peerBlocked,
                  peerHandle: peer.handle,
                  showReport: reportsEnabled,
                  // A deleted-account peer has no user id to report.
                  canReport: widget.onReport != null && peer.userId.isNotEmpty,
                  onSelected: (action) => _onMenu(action, cubit, conversation),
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
    switch (state.status) {
      case ThreadStatus.unavailable:
        return const Center(
          child: AppEmptyView(
            icon: Icons.chat_bubble_outline,
            title: kThreadUnavailableText,
          ),
        );
      case ThreadStatus.loading:
        return const _ThreadSkeleton();
      case ThreadStatus.error:
        final error = state.error;
        return Center(
          child: AppEmptyView(
            icon: Icons.error_outline,
            title: error == null
                ? "Couldn't load this conversation."
                : messagingErrorMessage(error),
            action: error == null || noticeCanRetry(error)
                ? FilledButton.tonal(
                    onPressed: cubit.refresh,
                    child: const Text('Retry'),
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
        Expanded(
          child: BlocBuilder<MessageComposerCubit, MessageComposerState>(
            buildWhen: (a, b) => a.outgoing != b.outgoing,
            builder: (context, composer) {
              final outgoing = _visibleOutgoing(composer, state);
              if (state.encrypted && !noVault) {
                // Nothing is drawn until the port's first thread arrived.
                if (state.security == null) return const _ThreadSkeleton();
                return state.entries.isNotEmpty ||
                        state.unreadableUnsent.isNotEmpty ||
                        outgoing.isNotEmpty
                    ? _messages(cubit, state, outgoing, reportsEnabled)
                    : const _EncryptedEmpty();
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
        UnreadableUnsentItem(i, state.unreadableUnsent[i]),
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
      const EncryptionNoteItem(),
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
        ? const _ThreadSkeleton()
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
    bool placeholders = false,
  }) {
    final items = state.encrypted && !placeholders
        ? _encryptedItems(state)
        : buildThreadItems(state.messages);
    final conversation = state.conversation;
    final peer = conversation?.peer;
    // The thread's own copy keeps its bare '@' when there is no handle.
    final label = _peerLabel(peer);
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
      for (final m in outgoing) unique('outgoing-${m.localId}'),
      for (final i in items) unique(i.key),
    ];
    final indexOfKey = {for (var i = 0; i < keys.length; i++) keys[i]: i};
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // Taps and scrolls start with a pointer down: the thread stays hot.
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => cubit.noteInput(),
          onPointerSignal: (_) => cubit.noteInput(),
          child: CustomScrollView(
            shrinkWrap: state.encrypted,
            reverse: true,
            controller: _controller,
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
              SliverSemantics(
                role: SemanticsRole.list,
                label: 'Messages',
                sliver: SliverList.builder(
                  itemCount: outgoing.length + items.length,
                  findChildIndexCallback: (key) {
                    if (key is! ValueKey<String>) return null;
                    return indexOfKey[key.value];
                  },
                  itemBuilder: (context, index) {
                    if (index < outgoing.length) {
                      final row = outgoing[index];
                      // Own messages stack: the gap shows only above the
                      // first of a run.
                      final olderIsOwn = index + 1 < outgoing.length
                          ? true
                          : items.isNotEmpty &&
                                items.first is MessageItem &&
                                (items.first as MessageItem).message.fromSelf;
                      return Semantics(
                        key: ValueKey(keys[index]),
                        role: SemanticsRole.listItem,
                        container: true,
                        child: OutgoingBubble(
                          message: row,
                          onRetry: (id) => unawaited(
                            context.read<MessageComposerCubit>().retry(id),
                          ),
                          topGap: olderIsOwn ? AppSpacing.xs : AppSpacing.sm,
                        ),
                      );
                    }
                    final item = items[index - outgoing.length];
                    // One list item per row, so the list node does not
                    // absorb the times and day labels.
                    return Semantics(
                      key: ValueKey(keys[index]),
                      role: SemanticsRole.listItem,
                      container: true,
                      child: switch (item) {
                        MessageItem() => _highlighted(
                          item.message.id,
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
                                    _messageMenu(
                                      anchor,
                                      cubit,
                                      conversation,
                                      item.message,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        DaySeparatorItem() => _DaySeparator(
                          label: formatDaySeparator(item.day, _now),
                        ),
                        EncryptedMessageItem() => _highlighted(
                          item.message.id,
                          MessageBubble.encrypted(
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
                                        ConversationState
                                            .CONVERSATION_STATE_REQUEST),
                            onOpenLink: _openLink,
                            onOpenPost: _openPost,
                            onRetry: _retryEncrypted,
                            onDiscard: (id) => unawaited(_discardEncrypted(id)),
                            onReport:
                                reportsEnabled &&
                                    conversation != null &&
                                    item.message.canReport &&
                                    !item.message.mine &&
                                    item.message.state ==
                                        EncryptedMessageState.visible &&
                                    isConversationId(item.message.id)
                                ? (anchor) => unawaited(
                                    _encryptedMessageMenu(
                                      anchor,
                                      cubit,
                                      conversation,
                                      item.message,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        UnreadableUnsentItem() => UnreadableUnsentRow(
                          onDelete: _deletingUnreadable.contains(item.handle)
                              ? null
                              : () => unawaited(_deleteUnreadable(item.handle)),
                        ),
                        SystemLineItem() => SystemLineRow(
                          line: item.line,
                          peerName: peerName,
                        ),
                        OwnDeviceAlertItem() => OwnDeviceAlert(
                          onCheckDevices: () => unawaited(
                            context.push<void>(
                              AppRouter.encryptionSettingsPath,
                            ),
                          ),
                        ),
                        EncryptionNoteItem() => const Padding(
                          padding: EdgeInsets.fromLTRB(14, 4, 14, 8),
                          child: Center(
                            child: ConversationEncryptionNote(
                              encrypted: true,
                              chatBanner: true,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        PlaintextBoundaryItem() => const _CentredRow(
                          child: Text(
                            kNotEncryptedAboveText,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      },
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(child: _olderFooter(cubit, state)),
            ],
          ),
        ),
        if (state.pendingNew > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: AppSpacing.sm,
            child: Center(
              child: Semantics(
                liveRegion: true,
                child: FilledButton.icon(
                  onPressed: () => _jumpToNewest(cubit),
                  icon: const Icon(Icons.arrow_downward, size: AppIconSize.md),
                  label: const Text('New messages'),
                ),
              ),
            ),
          ),
      ],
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

  /// [bubble] of message [id], tinted while it is the search target.
  Widget _highlighted(String id, Widget bubble) {
    if (id != _highlightId) return bubble;
    return KeyedSubtree(
      key: _highlightKey,
      child: DecoratedBox(
        key: ValueKey('search-highlight-$id'),
        decoration: BoxDecoration(
          color: AppPalette.tealElectric.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: bubble,
      ),
    );
  }

  Widget _olderFooter(ThreadCubit cubit, ThreadState state) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (state.loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Center(
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.minTapTarget),
            ),
            onPressed: cubit.retryLoadMore,
            child: const Text("Couldn't load earlier messages. Retry"),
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
            children: [
              const ThreadReadOnlyLine(text: kNotOnThisDeviceText),
              banner,
            ],
          );
        case ThreadBottom.statusCard:
          return ConnectedThreadStatusBanner(child: banner);
        default:
          return banner;
      }
    }

    switch (kind) {
      case ThreadBottom.notOnThisDevice:
        return const ThreadReadOnlyLine(text: kNotOnThisDeviceText);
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
        : composerBuilder(context, conversation);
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
    bool canAccept,
  ) {
    final peer = conversation.peer;
    // Block stays visible while it runs (the banner turns every button off).
    final canBlock =
        graphEnabled && peer.userId.isNotEmpty && !state.peerBlocked;
    return ThreadRequestActions(
      // No Accept in read-only mode (it needs `messaging`).
      accept: canAccept ? () => unawaited(_accept(cubit)) : null,
      delete: () => unawaited(_delete(cubit, request: true)),
      block: canBlock ? () => unawaited(_block(cubit, peer)) : null,
      accepting: state.accepting,
      deleting: state.deleting,
      blocking: _blocking,
      note: _requestNote(cubit, state),
    );
  }

  /// Today's note unless encrypted messaging is present here: an encrypted
  /// conversation says so; a conversation known to be plaintext keeps the old
  /// note; an unknown one shows neither (UNSPECIFIED is never "not encrypted").
  RequestNote _requestNote(ThreadCubit cubit, ThreadState state) {
    if (state.mls) return RequestNote.encrypted;
    if (!cubit.hasPort || state.knownPlain) return RequestNote.notEncrypted;
    return RequestNote.none;
  }

  /// A long press on a peer's bubble: a one-item menu "Report message" at the
  /// press point, then the shared report sheet.
  Future<bool> _chooseReport(Rect anchor) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
      items: const [
        PopupMenuItem(
          value: true,
          child: AppMenuItemRow(
            icon: Icons.flag_outlined,
            label: kReportMessageLabel,
          ),
        ),
      ],
    );
    return choice == true && mounted;
  }

  /// The same menu for a decrypted peer message; the payload is read only
  /// after "Report message" is chosen.
  Future<void> _encryptedMessageMenu(
    Rect anchor,
    ThreadCubit cubit,
    pb.Conversation conversation,
    DecryptedMessage message,
  ) async {
    if (!await _chooseReport(anchor)) return;
    // The helper already checked `mounted`; repeated for the analyzer.
    if (!mounted) return;
    await reportEncryptedMessage(
      context,
      conversationId: cubit.conversationId,
      message: message,
      peerHandle: conversation.peer.handle,
    );
  }

  Future<void> _messageMenu(
    Rect anchor,
    ThreadCubit cubit,
    pb.Conversation conversation,
    pb.Message message,
  ) async {
    if (!await _chooseReport(anchor)) return;
    // The helper already checked `mounted`; repeated for the analyzer.
    if (!mounted) return;
    await reportPeerMessage(
      context,
      conversationId: cubit.conversationId,
      message: message,
      peerHandle: conversation.peer.handle,
    );
  }
}

/// Avatar, name and handle in the header; one button to the profile. Public
/// since then: the draft thread draws the same header.
class ThreadPeerHeader extends StatelessWidget {
  const ThreadPeerHeader({
    super.key,
    required this.peer,
    this.encrypted = false,
  });

  final bool encrypted;

  final common.AuthorSnapshot peer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasName = peer.displayName.isNotEmpty;
    final name = hasName ? peer.displayName : '@${peer.handle}';
    final canOpen = peer.handle.isNotEmpty;
    final label = [
      name,
      if (encrypted)
        'End-to-end encrypted'
      else if (hasName && peer.handle.isNotEmpty)
        '@${peer.handle}',
      if (canOpen) 'View profile',
    ].join(', ');
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Row(
        children: [
          AppAvatar(
            url: peer.avatarUrl,
            radius: encrypted ? 20 : AppMessagesLayout.headerAvatar / 2,
            fallbackTint: encrypted ? AppPalette.communityAvatarBlue : null,
            fallbackFontSize: encrypted ? 14 : null,
            name: name,
          ),
          SizedBox(width: encrypted ? 8 : AppSpacing.smd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: encrypted
                      ? theme.textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        )
                      : theme.textTheme.titleMedium,
                ),
                if (encrypted)
                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 12,
                        color: context.appColors.accentText,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'End-to-end encrypted',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.appColors.accentText,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (hasName && peer.handle.isNotEmpty)
                  Text(
                    '@${peer.handle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: canOpen,
      label: label,
      excludeSemantics: true,
      onTap: canOpen ? () => _open(context) : null,
      child: canOpen
          ? InkWell(onTap: () => _open(context), child: content)
          : content,
    );
  }

  void _open(BuildContext context) =>
      context.push(AppRouter.profilePath(peer.handle));
}

/// The "Conversation info" overflow menu: Block, Report, Delete.
class _InfoMenu extends StatelessWidget {
  const _InfoMenu({
    required this.showEncryption,
    required this.enabled,
    required this.canBlock,
    required this.peerHandle,
    required this.showReport,
    required this.canReport,
    required this.onSelected,
  });

  final bool showEncryption;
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
      icon: const Icon(Icons.info_outline, size: 22),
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
    required this.onSelected,
  });

  final bool showEncryption;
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
    );
    if (choice == null || !context.mounted) return;
    onSelected(switch (choice) {
      ThreadInfoAction.viewProfile => _MenuAction.viewProfile,
      ThreadInfoAction.encryption => _MenuAction.encryption,
      ThreadInfoAction.block => _MenuAction.block,
      ThreadInfoAction.report => _MenuAction.report,
      ThreadInfoAction.delete => _MenuAction.delete,
    });
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: kConversationInfoLabel,
      icon: const Icon(Icons.info_outline, size: 22),
      onPressed: enabled ? () => unawaited(_open(context)) : null,
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Center(
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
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
        action: ConversationEncryptionNote(
          encrypted: true,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// Placeholder bubbles while the first fetch runs (nothing cached).
class _ThreadSkeleton extends StatelessWidget {
  const _ThreadSkeleton();

  @override
  Widget build(BuildContext context) {
    final fill = Theme.of(context).colorScheme.surfaceContainerHigh;
    Widget bar(double fraction, {required bool own}) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Align(
        alignment: own
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: fraction,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: const SizedBox(height: AppSpacing.xl + AppSpacing.xs),
          ),
        ),
      ),
    );
    return Semantics(
      label: 'Loading messages',
      liveRegion: true,
      excludeSemantics: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          bar(0.5, own: false),
          bar(0.65, own: true),
          bar(0.4, own: false),
          bar(0.55, own: true),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}
