import '../../../core/widgets/shell/shell_side_column.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import 'widgets/thread_side_boxes.dart';

import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, HapticFeedback;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import 'thread_route_page.dart' show threadInfoAsSheetAt;
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/post/card/post_card.dart' show launchPostLink;
import '../../../shared/widgets/user/verified_badge.dart';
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
import '../data/messaging_store.dart' show messageDisappeared;
import '../domain/message_controls.dart';
import '../data/timer_thread_poller.dart';
import '../domain/message_search.dart';
import '../domain/messaging_feature_flag.dart'
    show e2eeRequiredNow, e2eeRequiredOf;
import '../domain/messaging_feature_gate.dart';
import '../domain/thread_poller.dart';
import '../domain/thread_push_coverage.dart';
import '../../../core/vault/vault_status.dart';
import '../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../domain/e2ee/device/encryption_access.dart';
import '../domain/e2ee/device/encryption_device.dart';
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
import 'widgets/message_reactions.dart';
import 'widgets/message_search_panel.dart';
import 'widgets/message_timer_sheet.dart';
import 'widgets/messaging_access_builder.dart';
import 'widgets/outgoing_bubble.dart';
import 'widgets/request_banner.dart';
import 'widgets/thread_info_sheet.dart';
import 'widgets/thread_push_scope.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';

part 'thread_message_actions.dart';
part 'thread_screen_builders.dart';
part 'thread_screen_widgets.dart';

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
///   conversation. On the tablet layout (600-1199dp), and on a desktop
///   split page without the peer's side column, the same button opens the
///   chat info side sheet instead ([ThreadInfoSheet]: the peer's profile
///   card, then the same actions; [threadInfoAsSheetAt]); phones and a
///   desktop with the side column keep the menu.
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

enum _MenuAction { viewProfile, encryption, timer, block, report, delete }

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

/// The Disappearing messages entry: a chat the caller can write to; an
/// encrypted one only with the port (the timer goes inside the encryption).
bool _showTimerEntry(ThreadCubit cubit, ThreadState state) {
  final conversation = state.conversation;
  if (conversation == null || !conversation.canReply) return false;
  if (state.encrypted || cubit.isMls) return cubit.port != null;
  return true;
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
              if (_showTimerEntry(cubit, state))
                ThreadSideAction(
                  icon: Icons.timer_outlined,
                  label: kMessageTimerTitle,
                  onTap: enabled ? () => run(_MenuAction.timer) : null,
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
      case _MenuAction.timer:
        await _chooseMessageTimer(cubit, cubit.state);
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
    // The tablet layout (600-1199dp) and the desktop split page without the
    // peer's side column have the chat info side sheet in place of the menu.
    final infoSheet = threadInfoAsSheetAt(context);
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
}
