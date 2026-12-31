import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        LogicalKeyboardKey,
        PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/states/app_tap_area.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/vault/vault_status.dart' show VaultStatus;
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../shared/format/view_count.dart';
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../notifications/presentation/bloc/push_cubit.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/messaging_repository.dart';
import '../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../domain/e2ee/device/encryption_access.dart';
import '../domain/e2ee/device/encryption_device.dart';
import '../domain/chat_settings.dart';
import '../domain/message_search.dart';
import '../domain/messaging_feature_flag.dart';
import '../domain/messaging_feature_gate.dart';
import '../groups/domain/group_chats.dart';
import '../groups/domain/groups_feature_flag.dart';
import '../groups/presentation/group_copy.dart' show groupErrorMessage;
import '../groups/presentation/group_cubits.dart';
import '../groups/presentation/group_inbox_row.dart';
import 'inbox_items.dart';
import 'bloc/conversations_cubit.dart';
import 'bloc/conversations_session.dart';
import 'bloc/messages_badge_cubit.dart';
import 'e2ee/encryption_access_builder.dart';
import 'e2ee/encryption_status.dart';
import 'e2ee/encryption_status_banner.dart';
import 'messaging_error_messages.dart';
import 'messages_list_detail.dart';
import 'thread/page_keys.dart';
import 'widgets/chat_row_actions.dart';
import 'widgets/conversation_row.dart';
import 'widgets/message_search_panel.dart';
import 'widgets/request_banner.dart';
import 'widgets/request_row.dart';
import 'widgets/messaging_access_builder.dart';
import 'widgets/messaging_update_required.dart';
import 'widgets/messages_encryption_note.dart';
import 'widgets/inbox_filters.dart';
import '../../graph/presentation/bloc/common_ground_cubit.dart';
import '../../graph/presentation/widgets/shared_line_builder.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/widgets/shell/shell_shortcuts.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';

final _kAndroidPlayListingUri = Uri.parse(
  'https://play.google.com/store/apps/details?id=com.dzeroth.dzeroth',
);

void _openAndroidPlayListing() {
  unawaited(
    launchUrl(
      _kAndroidPlayListingUri,
      mode: LaunchMode.externalApplication,
    ).catchError((Object _) => false, test: (e) => e is PlatformException),
  );
}

/// `/messages`, `/messages/requests` and `/messages/archived`: the inbox.
///
/// One screen, three folders: [Folder.FOLDER_INBOX] (title "Messages", the
/// "New message" action, the "Message requests" card and the "Archived" row),
/// [Folder.FOLDER_REQUESTS] (a back header, the received requests) and
/// [Folder.FOLDER_ARCHIVED] (a back header, the archived chats and groups;
/// flag `inbox_organize`).
///
/// The cached list renders at once; one `since` refresh follows on open and
/// another on resume (throttled to 60 s). There is no timer. A foreground
/// message push (`PushState.messagePushes`) calls
/// `ConversationsCubit.refreshIfStale`.
/// On desktop the list sits in the 600dp main column (no master-detail in v1).
///
/// - [onOpenConversation] opens `/messages/<id>`. The route belongs to another screen;
///   until it is wired the rows are drawn without a tap action.
/// - [onNewMessage] opens `/messages/new` (the people picker). Null
///   (a test, or a caller that cannot) shows the action disabled.
class ConversationsScreen extends StatelessWidget {
  const ConversationsScreen({
    super.key,
    this.folder = Folder.FOLDER_INBOX,
    this.onOpenConversation,
    this.onNewMessage,
    this.refreshClock,
  });

  final Folder folder;
  final void Function(String conversationId)? onOpenConversation;
  final VoidCallback? onNewMessage;

  /// Test seam: the clock behind the 60 s refresh throttle.
  final DateTime Function()? refreshClock;

  @override
  Widget build(BuildContext context) {
    // This build is older than the server's floor for messaging: the update
    // prompt takes the inbox's place (the Messages tab and every messages
    // deep link land here). Nothing below is built, so no cubit starts.
    if (featureNeedsUpdate(context, kFeatureMessaging)) {
      return Scaffold(
        appBar: const AppPageBar(title: 'Messages', showBack: false),
        body: const MessagingUpdateRequired(onUpdate: _openAndroidPlayListing),
      );
    }
    // `readOnly` (messaging off for this caller only) keeps the list,
    // the requests and the clean-up, and drops the New message action.
    return MessagingAccessBuilder(
      builder: (context, access) {
        if (access == MessagingAccess.hidden) {
          return Scaffold(
            appBar: const AppPageBar(title: 'Messages'),
            body: const Center(
              child: AppEmptyView(
                icon: DzIcons.mail,
                title: "Messages aren't available yet",
              ),
            ),
          );
        }
        final newMessage = access == MessagingAccess.full ? onNewMessage : null;
        Widget list(BuildContext context) => ConversationsList(
          folder: folder,
          onOpenConversation: onOpenConversation,
          onNewMessage: newMessage,
          canCompose: access == MessagingAccess.full,
          answersOnRows: true,
        );
        // The app's hoisted folders: the same
        // cubit for this route, the band B list pane and the split page, so
        // crossing 840dp sends nothing. Without one (a screen test) the
        // screen owns its cubit, as before.
        final session = context.read<ConversationsSession?>();
        if (session != null) {
          return ConversationsSessionScope(
            session: session,
            folder: folder,
            // Every visit opens (cache, then one refresh), as a new screen
            // cubit did.
            open: true,
            builder: (context) =>
                // Band B with the list pane beside this page (`MainShell`
                // decides): the detail placeholder instead of the list.
                ConversationsMasterScope.shownOf(context)
                ? ConversationsDetailPlaceholder(onNewMessage: newMessage)
                : list(context),
          );
        }
        return BlocProvider<ConversationsCubit>(
          create: (context) {
            final previews = _previewSource(context);
            return ConversationsCubit(
              repository: context.read<MessagingRepository>(),
              folder: folder,
              now: refreshClock,
              encrypted: previews.port,
              previewsAllowed: previews.allowed,
              onUnexpectedError: context.read<UnexpectedErrorReporter>(),
              // A first Inbox page loaded: its rows are the server's unread
              // state, so the Messages badge re-syncs from them (0 extra
              // reads, D10).
              onInboxSynced: (rows, {required hasMore}) => context
                  .read<MessagesBadgeCubit>()
                  .resync(rows, hasMore: hasMore),
            )..load();
          },
          child: Builder(builder: list),
        );
      },
    );
  }
}

/// The list of one folder over the [ConversationsCubit] above it: the
/// `/messages` route's body, and the tablet list panes' (band B), which pass
/// [selectedId] and their own navigation.
///
/// - [onOpenConversation] opens a row; null draws the rows without a tap.
/// - [onOpenRequests] opens the Requests folder from the inbox's "Message
///   requests (N)" row; default `push('/messages/requests')`.
/// - [onOpenArchive] opens the archive from the Archived filter;
///   default `push('/messages/archived')`.
/// - [onBack] is the back of the Requests folder and the archive; default pop, or `go('/messages')`
///   with nothing to pop.
/// - [storage] keeps the scroll offset across remounts (the split page's
///   list pane, one bucket per folder).
class ConversationsList extends StatefulWidget {
  const ConversationsList({
    super.key,
    required this.folder,
    required this.onOpenConversation,
    required this.onNewMessage,
    required this.canCompose,
    this.answersOnRows = false,
    this.selectedId,
    this.onOpenRequests,
    this.onOpenArchive,
    this.onBack,
    this.storage,
    this.selectedGroupId,
    this.onOpenGroup,
  });

  final Folder folder;
  final void Function(String conversationId)? onOpenConversation;
  final VoidCallback? onNewMessage;

  /// False in read-only mode: no New message action.
  final bool canCompose;

  /// Accept and Delete on the rows of the Requests folder, where no request
  /// opens beside the list.
  final bool answersOnRows;

  /// The conversation open beside the list (band B), highlighted.
  final String? selectedId;
  final VoidCallback? onOpenRequests;
  final VoidCallback? onOpenArchive;
  final VoidCallback? onBack;
  final PageStorageBucket? storage;

  /// The group open beside the list (band B), highlighted.
  final String? selectedGroupId;

  /// Opens a group row; default `push` (the list panes replace the open
  /// page instead). New group lives in Messages settings.
  final void Function(String groupId)? onOpenGroup;

  @override
  State<ConversationsList> createState() => _ConversationsViewState();
}

class _ConversationsViewState extends State<ConversationsList>
    with WidgetsBindingObserver {
  final ScrollController _controller = ScrollController();
  late DateTime _now = DateTime.now();

  /// The in-place message search (flag `message_search`) is open: it swaps
  /// the list for results. Never in the URL; the query dies with the panel.
  bool _searching = false;

  /// The search by name is open: its field takes the header's place.
  bool _finding = false;
  final _peopleSearch = TextEditingController();

  /// The filter without the app's session (a screen test).
  final _ownFilter = ValueNotifier(InboxFilter.all);
  late final ValueNotifier<InboxFilter> _filters =
      context.read<ConversationsSession?>()?.filter ?? _ownFilter;
  InboxFilter get _filter => _isInbox ? _filters.value : InboxFilter.all;

  /// The groups of the inbox or the archive (flag `groups`), merged into the
  /// one list with the conversations. Null when groups are off.
  GroupListCubit? _groups;

  /// Whether this screen is covered by a route above it (its tickers are off).
  /// Read without subscribing: the notifier tells when it is shown again.
  ValueListenable<TickerModeData>? _tickerMode;

  /// A message push arrived while covered: one refresh follows on return.
  bool _pushWhileCovered = false;

  /// What you share with the senders of requests.
  CommonGroundCubit? _common;

  bool get _isInbox => widget.folder == Folder.FOLDER_INBOX;
  bool get _isRequests => widget.folder == Folder.FOLDER_REQUESTS;
  bool get _isArchive => widget.folder == Folder.FOLDER_ARCHIVED;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onScroll);
    if (_isRequests) _common = commonGroundOf(context);
    // Another list of the inbox may choose it (the pane beside a chat).
    _filters.addListener(_filterChanged);
  }

  void _filterChanged() {
    if (_isInbox) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = TickerMode.getValuesNotifier(context);
    if (notifier != _tickerMode) {
      _tickerMode?.removeListener(_onTickerMode);
      _tickerMode = notifier..addListener(_onTickerMode);
    }
  }

  /// Starts (or drops) the inbox's groups as the `groups` flag says. Called
  /// from build: the flag is read with `select`.
  void _syncGroups(BuildContext context) {
    final on = !_isRequests && _groupsOn(context);
    if (on && _groups == null) {
      _groups = GroupListCubit(
        context.read<GroupChats>(),
        archivedOnly: _isArchive,
      )..load();
    } else if (!on && _groups != null) {
      unawaited(_groups!.close());
      _groups = null;
    }
  }

  bool _groupsOn(BuildContext context) => _on(context, kFeatureGroups);

  bool _on(BuildContext context, String feature) {
    try {
      return isFeatureEnabled(context, feature);
    } on ProviderNotFoundException {
      return false;
    }
  }

  void _onTickerMode() {
    if (_tickerMode?.value.enabled != true) return;
    // Shown again (a group was open over the list): its row may have moved.
    // One ListGroups page, merged into the pages already loaded (audit M12).
    final groups = _groups;
    if (groups != null) unawaited(groups.refresh());
    final push = _pushWhileCovered;
    _pushWhileCovered = false;
    // After the frame: the notifier fires while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Relative times ("2m") were refreshed only on app resume (audit L16).
      setState(() => _now = DateTime.now());
      if (push) unawaited(context.read<ConversationsCubit>().refreshOnPush());
    });
  }

  /// A foreground message push. While this list is covered by a route
  /// (its tickers are off, e.g. a thread is open over it) nothing is requested:
  /// the push is remembered and one throttled refresh runs on return, so the
  /// row of the conversation that moved is fresh when the list is shown again.
  /// While it is on top, a push that names an open conversation is skipped
  /// (that thread polls); any other push refreshes (throttled).
  void _onMessagePush(String? conversationId) {
    if (_tickerMode?.value.enabled == false) {
      _pushWhileCovered = true;
      return;
    }
    if (conversationId != null &&
        context.read<MessagesBadgeCubit>().isOpen(conversationId)) {
      return;
    }
    unawaited(context.read<ConversationsCubit>().refreshOnPush());
  }

  @override
  void dispose() {
    _filters.removeListener(_filterChanged);
    _peopleSearch.dispose();
    _ownFilter.dispose();
    final groups = _groups;
    if (groups != null) unawaited(groups.close());
    unawaited(_common?.close());
    _tickerMode?.removeListener(_onTickerMode);
    WidgetsBinding.instance.removeObserver(this);
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Resume only: never poll in the background or on a timer.
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _now = DateTime.now());
      unawaited(context.read<ConversationsCubit>().refreshIfStale());
      final groups = _groups;
      if (groups != null) unawaited(groups.refresh());
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.maxScrollExtent > 0 &&
        position.pixels >= kPrefetchFraction * position.maxScrollExtent) {
      unawaited(context.read<ConversationsCubit>().loadMore());
      final groups = _groups;
      if (groups != null) unawaited(groups.loadMore());
    }
  }

  /// The unified list holds back rows older than a source's next page
  /// (`mergeInbox`): when the loaded rows do not fill the viewport there is
  /// no scroll to page on, so page now. Both cubits ignore the call while a
  /// page is loading, after a failed page, or with nothing more.
  void _fillViewport() {
    if (!mounted || widget.folder == Folder.FOLDER_REQUESTS) return;
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasContentDimensions || position.maxScrollExtent > 0) return;
    final cubit = context.read<ConversationsCubit>();
    if (cubit.state.status != ConversationsStatus.ready) return;
    unawaited(cubit.loadMore());
    final groups = _groups;
    if (groups != null) unawaited(groups.loadMore());
  }

  Future<void> _refresh(ConversationsCubit cubit) async {
    final groups = _groups;
    await Future.wait([cubit.refresh(), if (groups != null) groups.load()]);
  }

  /// One chat pinned, archived or muted. The list follows at once; what the
  /// server refuses is put back and said.
  Future<void> _change(InboxItem item, ChatSettingsChange change) async {
    final messenger = ScaffoldMessenger.of(context);
    final cubit = context.read<ConversationsCubit>();
    final chats = _groups == null ? null : context.read<GroupChats>();
    Future<String?> apply(ChatSettingsChange change) async {
      switch (item) {
        case ConversationInboxItem(:final conversation):
          final error = await cubit.updateChatSettings(conversation.id, change);
          return error == null ? null : messagingErrorMessage(error);
        case GroupInboxItem(:final group):
          try {
            await chats!.updateChatSettings(group, change);
            return null;
          } on Object catch (error) {
            return groupErrorMessage(error);
          }
      }
    }

    Future<void> undo(ChatSettingsChange change) async {
      final error = await apply(change);
      if (error != null && messenger.mounted) messenger.showAppSnack(error);
    }

    final archived = change.archived;
    if (archived != null) {
      messenger.hideCurrentSnackBar();
      messenger.showAppSnack(
        archived ? 'Chat archived' : 'Chat moved to the inbox',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () =>
              unawaited(undo(ChatSettingsChange(archived: !archived))),
        ),
      );
    }
    final error = await apply(change);
    if (error == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showAppSnack(error);
  }

  Future<void> _accept(pb.Conversation request) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await context.read<ConversationsCubit>().answerRequest(
      request.id,
      accept: true,
    );
    messenger.hideCurrentSnackBar();
    if (error != null) {
      messenger.showAppSnack(messagingErrorMessage(error));
      return;
    }
    final open = widget.onOpenConversation;
    messenger.showAppSnack(
      'Moved to your inbox',
      persist: false,
      action: open == null
          ? null
          : SnackBarAction(label: 'Open', onPressed: () => open(request.id)),
    );
  }

  Future<void> _deleteRequest(pb.Conversation request) async {
    final cubit = context.read<ConversationsCubit>();
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDeleteRequest(context)) return;
    final error = await cubit.answerRequest(request.id, accept: false);
    messenger.hideCurrentSnackBar();
    messenger.showAppSnack(
      error == null ? kRequestDeletedText : messagingErrorMessage(error),
    );
  }

  void _back() {
    final onBack = widget.onBack;
    if (onBack != null) {
      onBack();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.messagesPath);
    }
  }

  /// Whether the text of messages can be searched: flag on, not the requests.
  /// A missing flag source (a screen test without onboarding) means off.
  bool _searchOn(BuildContext context) =>
      !_isRequests && _on(context, kFeatureMessageSearch);

  void _find(bool open) {
    if (!open) _peopleSearch.clear();
    setState(() => _finding = open);
  }

  /// The archive is a list of its own: its filter opens it, and every other
  /// one leaves it.
  void _choose(InboxFilter filter) {
    if (filter == InboxFilter.archived) {
      if (_isArchive) return;
      final open = widget.onOpenArchive;
      if (open != null) {
        open();
      } else {
        unawaited(context.push<void>(AppRouter.messageArchivedPath));
      }
      return;
    }
    _filters.value = filter;
    if (_isArchive) _back();
  }

  void _openHit(MessageSearchHit hit) {
    final id = hit.conversation.id;
    final location = Uri(
      path: AppRouter.messagePath(id),
      queryParameters: {'m': hit.message.id},
    ).toString();
    unawaited(context.push<void>(location));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ConversationsCubit>();
    _syncGroups(context);
    final searchOn = _searchOn(context);
    final query = _peopleSearch.text.trim();
    void openSearch() {
      FocusScope.of(context).unfocus();
      setState(() => _searching = true);
    }

    if (searchOn && _searching) {
      return Scaffold(
        body: SafeArea(
          child: MessageSearchPanel(
            initialQuery: _peopleSearch.text.trim(),
            onClose: () => setState(() => _searching = false),
            onOpenHit: _openHit,
            onOpenConversation: widget.onOpenConversation,
            onOpenGroup: (id, messageId) => unawaited(
              context.push<void>(
                Uri(
                  path: AppRouter.groupPath(id),
                  queryParameters: messageId == null ? null : {'m': messageId},
                ).toString(),
              ),
            ),
          ),
        ),
      );
    }
    // A foreground message push refreshes the list: an
    // FCM nudge, throttled, never a timer.
    final view = MultiBlocListener(
      listeners: [
        BlocListener<PushCubit, PushState>(
          listenWhen: (a, b) => b.messagePushes > a.messagePushes,
          listener: (context, push) =>
              _onMessagePush(push.lastMessageConversationId),
        ),
        if (_groups != null)
          BlocListener<PushCubit, PushState>(
            listenWhen: (a, b) => b.groupPushes > a.groupPushes,
            listener: (context, _) => unawaited(_groups!.load()),
          ),
      ],
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            final inset = ShellGeometry.readableInset(
              context,
              constraints.maxWidth,
            );
            return BlocBuilder<ConversationsCubit, ConversationsState>(
              builder: (context, state) => _GroupsBuilder(
                cubit: _groups,
                builder: (context, groupState) {
                  // Previews and the vault's word show only while access is
                  // full or manage; with it lost, the cubit drops them too.
                  return EncryptionAccessBuilder(
                    builder: (context, access) {
                      // Previews follow the vault: none unless it is ready.
                      final showPreviews =
                          (access == EncryptionAccess.full ||
                              access == EncryptionAccess.manage) &&
                          context
                                  .read<EncryptionDevice?>()
                                  ?.vaultStatus
                                  .value ==
                              VaultStatus.ready;
                      if (!showPreviews &&
                          (state.previews.isNotEmpty ||
                              state.knownEncrypted.isNotEmpty)) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!cubit.isClosed) cubit.accessChanged();
                        });
                      }
                      return RefreshIndicator(
                        onRefresh: () => _refresh(cubit),
                        child: CustomScrollView(
                          key: PageStorageKey<String>(
                            'conversations-${widget.folder.value}',
                          ),
                          controller: _controller,
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (_isRequests)
                              _inset(
                                inset,
                                SliverToBoxAdapter(
                                  child: AppBackHeader(
                                    title: 'Message requests',
                                    onBack: _back,
                                    line: false,
                                  ),
                                ),
                              )
                            else ...[
                              _header(),
                              _inset(
                                inset,
                                SliverToBoxAdapter(
                                  child: InboxFilters(
                                    selected: _isArchive
                                        ? InboxFilter.archived
                                        : _filter,
                                    onSelected: _choose,
                                    groups: _groupsOn(context),
                                    archived: _on(
                                      context,
                                      kFeatureInboxOrganize,
                                    ),
                                  ),
                                ),
                              ),
                              if (searchOn && query.isNotEmpty)
                                _inset(
                                  inset,
                                  SliverToBoxAdapter(
                                    child: _SearchMessagesRow(
                                      query: query,
                                      onTap: openSearch,
                                    ),
                                  ),
                                ),
                            ],
                            if (state.notice != null)
                              _inset(
                                inset,
                                SliverToBoxAdapter(
                                  child: AppNoticeBanner(
                                    message: conversationsNoticeMessage(
                                      state.notice!,
                                    ),
                                    onRetry: noticeCanRetry(state.notice!)
                                        ? cubit.refresh
                                        : null,
                                  ),
                                ),
                              ),
                            // The encryption status line (INBOX only). Nothing is
                            // added to the list without the encryption wiring.
                            if (_isInbox &&
                                context.read<EncryptionStatusCubit?>() != null)
                              _inset(
                                inset,
                                const SliverToBoxAdapter(
                                  child: _InboxEncryptionBanner(),
                                ),
                              ),
                            if (_isInbox &&
                                !_finding &&
                                _filter == InboxFilter.all &&
                                (state.requestCount ?? 0) > 0)
                              _inset(
                                inset,
                                SliverToBoxAdapter(
                                  child: _RequestsRow(
                                    count: state.requestCount!,
                                    onTap:
                                        widget.onOpenRequests ??
                                        () => context.push(
                                          AppRouter.messageRequestsPath,
                                        ),
                                  ),
                                ),
                              ),
                            ..._body(
                              context,
                              cubit,
                              state,
                              groupState,
                              inset,
                              showPreviews: showPreviews,
                            ),
                            const ShellBottomInsetSliver(),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            );
          },
        ),
      ),
    );
    // The Requests header's Back reaches the pane's edge (T8f).
    final region = AppBleedHitRegion(allowsScrollView: true, child: view);
    final storage = widget.storage;
    final list = storage == null
        ? region
        : PageStorage(bucket: storage, child: region);
    return widget.selectedId == null && widget.selectedGroupId == null
        ? list
        : PageKeys(onKey: _onKey, child: list);
  }

  /// Messages with its search and New message; while a name is searched, the
  /// field.
  Widget _header() => _finding
      ? AppTopBar.search(
          onBack: () => _find(false),
          searchHeight: AppSearchBox.height(context),
          search: ShellSearchTarget(
            child: AppSearchBox(
              controller: _peopleSearch,
              autofocus: true,
              hint: 'Search people and groups',
              onChanged: (_) => setState(() {}),
            ),
          ),
        )
      : AppTopBar(
          title: 'Messages',
          divider: false,
          actions: [
            // The shell's `/` opens the search.
            ShellSearchTarget(
              onOpen: () => _find(true),
              child: AppIconButton(
                icon: DzIcons.search,
                tooltip: 'Search people and groups',
                onPressed: () => _find(true),
              ),
            ),
            if (widget.canCompose)
              AppIconButton(
                icon: DzIcons.compose,
                tooltip: kNewMessageLabel,
                onPressed: widget.onNewMessage,
              ),
          ],
        );

  /// The rows as they were last drawn.
  List<InboxItem> _rows = const [];

  /// Beside an open chat, Alt+Down and Alt+Up open the next and the previous
  /// one of the list.
  bool _onKey(KeyEvent event) {
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (step == 0 || !HardwareKeyboard.instance.isAltPressed) return false;
    if (event is! KeyDownEvent) return true;
    final at = _rows.indexWhere(
      (i) => switch (i) {
        ConversationInboxItem(:final conversation) =>
          conversation.id == widget.selectedId,
        GroupInboxItem(:final group) => group.id == widget.selectedGroupId,
      },
    );
    final next = at + step;
    if (at < 0 || next < 0 || next >= _rows.length) return true;
    switch (_rows[next]) {
      case ConversationInboxItem(:final conversation):
        widget.onOpenConversation?.call(conversation.id);
      case GroupInboxItem(:final group):
        widget.onOpenGroup?.call(group.id);
    }
    return true;
  }

  /// [sliver] in the reading column. Its header's divider (the Requests
  /// folder's back header) spans the pane: the inset is its bleed (0
  /// wherever the column fills the pane).
  Widget _inset(double inset, Widget sliver) => SliverPadding(
    padding: EdgeInsets.symmetric(horizontal: inset),
    sliver: AppMainColumnBleed(bleed: inset, child: sliver),
  );

  List<Widget> _body(
    BuildContext context,
    ConversationsCubit cubit,
    ConversationsState state,
    GroupListState groups,
    double inset, {
    required bool showPreviews,
  }) {
    final query = _peopleSearch.text.trim().toLowerCase();
    final filtering =
        !_isRequests && (_filter != InboxFilter.all || query.isNotEmpty);
    final groupsOn = _groups != null;
    final organized = !_isRequests && _on(context, kFeatureInboxOrganize);
    // What is in the other list (the archive, or the inbox) is not here.
    bool here(pb.ChatSettings s) => !organized || s.archived == _isArchive;
    final hasChats = state.conversations.any((c) => here(c.settings));
    final hasGroups = groupsOn && groups.groups.any((g) => here(g.settings));
    // The loaded pages may hold only archived chats: the next one is fetched.
    final paging =
        organized &&
        ((state.hasMore && !state.loadMoreFailed) ||
            (groupsOn && groups.hasMore && groups.error == null));
    final showFilteredRows =
        filtering &&
        state.status == ConversationsStatus.ready &&
        !state.refreshing;
    if (paging && !hasChats && !hasGroups) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fillViewport());
    }
    if (!hasChats && !hasGroups && !showFilteredRows) {
      final Widget child;
      if (state.status == ConversationsStatus.error && state.error != null) {
        child = AppEmptyView(
          icon: DzIcons.warning,
          title: messagingErrorMessage(state.error!),
          action: noticeCanRetry(state.error!)
              ? AppPillButton(
                  label: 'Retry',
                  variant: AppButtonVariant.outline,
                  onPressed: () => _refresh(cubit),
                )
              : null,
        );
      } else if (state.status == ConversationsStatus.loading ||
          state.refreshing ||
          paging ||
          (groupsOn && groups.loading)) {
        child = const UserListSkeleton(semanticsLabel: 'Loading conversations');
      } else if (groupsOn && groups.error != null) {
        // The groups are unknown, so this is no empty inbox.
        child = AppEmptyView(
          icon: DzIcons.warning,
          title: groups.error!,
          action: AppPillButton(
            label: 'Retry',
            variant: AppButtonVariant.outline,
            onPressed: () => _refresh(cubit),
          ),
        );
      } else if (_isInbox) {
        final newMessage = widget.canCompose ? widget.onNewMessage : null;
        // The action follows the view's own alignment: centred on phones,
        // at the start on wider panes (roadmap P2-1, W7).
        final centered =
            MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
        child = AppEmptyView(
          icon: DzIcons.mail,
          title: 'Welcome to your inbox',
          subtitle: 'Start a conversation',
          // "Start a conversation" was text only: the way to do it sits
          // under it (the phone also has the floating button).
          action: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: centered
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (newMessage != null) ...[
                AppPillButton(
                  label: kNewMessageLabel,
                  compact: true,
                  onPressed: newMessage,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              MessagesEncryptionNote(
                textAlign: centered ? TextAlign.center : TextAlign.start,
              ),
            ],
          ),
        );
      } else if (_isArchive) {
        child = const AppEmptyView(
          icon: DzIcons.archive,
          title: 'No archived chats',
          subtitle: 'Chats you archive wait here. $kArchivedChatsNote',
        );
      } else {
        child = const AppEmptyView(
          icon: DzIcons.mail,
          title: 'No message requests',
          subtitle:
              'When someone new wants to message you, it will show up '
              'here. '
              'Requests from accounts you blocked or muted are hidden.',
        );
      }
      return [_inset(inset, SliverToBoxAdapter(child: child))];
    }
    // Only with groups on: alone, the chat list holds nothing back, so a
    // short inbox costs no extra page.
    if ((groupsOn || organized) &&
        (state.hasMore || (groupsOn && groups.hasMore)) &&
        !loadingMoreAny(state, groups)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fillViewport());
    }
    // One list, one row widget: chats and groups merged by last activity
    // (pinned first); the pills and the search narrow it in place.
    final items = !_isRequests
        ? mergeInbox(
            conversations: state.conversations,
            conversationsHaveMore: state.hasMore,
            groups: groupsOn ? groups.groups : const [],
            groupsHaveMore: groupsOn && groups.hasMore,
            filter: _filter,
            query: query,
            organized: organized,
            archive: _isArchive,
          )
        : [for (final c in state.conversations) ConversationInboxItem(c)];
    _rows = items;
    final loadingMore = loadingMoreAny(state, groups);
    unawaited(
      _common?.look([for (final c in state.conversations) c.peer.userId]),
    );
    final open = widget.onOpenConversation;
    final openGroup =
        widget.onOpenGroup ??
        (String id) => unawaited(context.push<void>(AppRouter.groupPath(id)));
    final ownUserId = groupsOn
        ? context.read<OnboardingBloc>().state.myUserId ?? ''
        : '';
    final chats = groupsOn ? context.read<GroupChats>() : null;
    // Names this session already holds, for "Alex: ..." (0 reads): members
    // of groups opened this session, then one-to-one peers.
    final peerNames = <String, String>{
      for (final c in state.conversations)
        if (c.peer.displayName.isNotEmpty) c.peer.userId: c.peer.displayName,
    };
    String? nameOf(String userId) =>
        chats?.knownName(userId) ?? peerNames[userId];
    return [
      if (_isRequests || _isArchive)
        _inset(
          inset,
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(
                _isArchive ? kArchivedChatsNote : kRequestsUnseenText,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      if (groupsOn &&
          groups.error != null &&
          !groups.loading &&
          groups.groups.isEmpty &&
          state.hasConversations)
        _inset(
          inset,
          SliverToBoxAdapter(
            child: AppNoticeBanner(
              message: groups.error!,
              onRetry: () => unawaited(_groups!.load()),
            ),
          ),
        ),
      if (items.isEmpty && !loadingMore)
        _inset(
          inset,
          SliverToBoxAdapter(
            child: AppEmptyView(
              icon: _filter == InboxFilter.groups
                  ? DzIcons.people
                  : DzIcons.search,
              title: switch (_filter) {
                InboxFilter.groups when query.isEmpty =>
                  'No group conversations',
                InboxFilter.unread when query.isEmpty =>
                  'No unread conversations',
                _ => 'No conversations found',
              },
            ),
          ),
        ),
      _inset(
        inset,
        SliverSemantics(
          role: SemanticsRole.list,
          label: switch (widget.folder) {
            Folder.FOLDER_REQUESTS => 'Message requests',
            Folder.FOLDER_ARCHIVED => 'Archived conversations',
            _ => 'Conversations',
          },
          sliver: SliverList.builder(
            itemCount: items.length,
            findChildIndexCallback: (key) {
              if (key is! ValueKey<String>) return null;
              final index = items.indexWhere((i) => i.key == key.value);
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) {
              final item = items[index];
              ConversationRow chatRow(
                pb.Conversation conversation, {
                ChatRowMenu? menu,
                String? note,
              }) => ConversationRow(
                conversation: conversation,
                now: _now,
                selected: conversation.id == widget.selectedId,
                preview: showPreviews ? state.previews[conversation.id] : null,
                knownEncrypted:
                    showPreviews &&
                    state.knownEncrypted.contains(conversation.id),
                menu: menu,
                lines: _isRequests ? 2 : 1,
                note: note,
                onTap: open == null ? null : () => open(conversation.id),
              );
              Widget rowOf(ChatRowMenu? menu) => switch (item) {
                ConversationInboxItem(:final conversation) when _isRequests =>
                  RequestRow(
                    row: (note) => chatRow(conversation, note: note),
                    commonGround: _common,
                    onAccept: widget.answersOnRows && widget.canCompose
                        ? () => _accept(conversation)
                        : null,
                    onDelete: widget.answersOnRows
                        ? () => _deleteRequest(conversation)
                        : null,
                  ),
                ConversationInboxItem(:final conversation) => chatRow(
                  conversation,
                  menu: menu,
                ),
                GroupInboxItem(:final group) => GroupInboxRow(
                  group: group,
                  ownUserId: ownUserId,
                  now: _now,
                  // Decrypted text shows only while previews do (vault
                  // ready, access full or manage), as for chats.
                  local: showPreviews ? groups.previews[group.id] : null,
                  nameOf: nameOf,
                  selected: group.id == widget.selectedGroupId,
                  menu: menu,
                  onTap: () => openGroup(group.id),
                ),
              };
              return Semantics(
                key: ValueKey(item.key),
                role: SemanticsRole.listItem,
                child: !organized
                    ? rowOf(null)
                    : OrganizedChatRow(
                        key: ValueKey('organized-${item.key}'),
                        settings: switch (item) {
                          ConversationInboxItem(:final conversation) =>
                            conversation.settings,
                          GroupInboxItem(:final group) => group.settings,
                        },
                        now: _now,
                        onChange: (change) => unawaited(_change(item, change)),
                        builder: (context, menu) => rowOf(menu),
                      ),
              );
            },
          ),
        ),
      ),
      _inset(
        inset,
        SliverToBoxAdapter(
          child: _footer(cubit, state, groups, filtering: filtering),
        ),
      ),
    ];
  }

  bool loadingMoreAny(ConversationsState state, GroupListState groups) =>
      state.loadingMore || (_groups != null && groups.loadingMore);

  Widget _footer(
    ConversationsCubit cubit,
    ConversationsState state,
    GroupListState groups, {
    required bool filtering,
  }) {
    final groupsMore = _groups != null && groups.hasMore;
    if (state.loadingMore || (_groups != null && groups.loadingMore)) {
      return const AppLoadMoreFooter.loading();
    }
    // Until its next page is here, a failed source also holds back the older
    // rows of the other one.
    final groupsFailed = groupsMore && groups.error != null;
    if (state.loadMoreFailed || groupsFailed) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Center(
          child: AppPillButton(
            label: "Couldn't load more. Retry",
            variant: AppButtonVariant.text,
            onPressed: () {
              if (state.loadMoreFailed) unawaited(cubit.retryLoadMore());
              if (groupsFailed) unawaited(_groups!.retryLoadMore());
            },
          ),
        ),
      );
    }
    final chatsMore = _filter != InboxFilter.groups && state.hasMore;
    if (filtering && (chatsMore || groupsMore)) {
      return Center(
        child: AppPillButton(
          label: 'Load more conversations',
          variant: AppButtonVariant.text,
          onPressed: () {
            if (chatsMore) unawaited(cubit.loadMore());
            if (groupsMore) unawaited(_groups!.loadMore());
          },
        ),
      );
    }
    return const SizedBox(height: AppSpacing.lg);
  }
}

/// The encryption status line above the inbox: [EncryptionStatusBanner] over
/// the nearest [EncryptionStatusCubit]. Zero height when there is nothing to
/// say. Details opens the encryption settings; Dismiss hides the
/// history-lost line. It never replaces the list.
class _InboxEncryptionBanner extends StatelessWidget {
  const _InboxEncryptionBanner();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EncryptionStatusCubit?>();
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<EncryptionStatusCubit, EncryptionStatus>(
      bloc: cubit,
      builder: (context, status) => EncryptionStatusBanner(
        status: status,
        onDetails: () =>
            unawaited(context.push(AppRouter.encryptionSettingsPath)),
        onDismissHistoryLost: cubit.dismissHistoryLost,
      ),
    );
  }
}

/// The port and the access check a screen-owned [ConversationsCubit] takes
/// from the tree: null without the encryption wiring (today's inbox). Closed
/// over objects, not the context, so the cubit may outlive the widget.
({EncryptedMessaging? port, bool Function()? allowed}) _previewSource(
  BuildContext context,
) {
  final port = context.read<EncryptedMessaging?>();
  final device = context.read<EncryptionDevice?>();
  if (port == null || device == null) return (port: null, allowed: null);
  final onboarding = context.read<OnboardingBloc>();
  return (
    port: port,
    allowed: () {
      // Previews follow the vault (fix round C): none unless it is ready.
      if (device.vaultStatus.value != VaultStatus.ready) return false;
      final access = encryptionAccessOf(
        flagOn: onboarding.state.enabledFeatures.contains(kFeatureE2eeDm),
        vaultKnown: device.vaultKnown,
        status: device.vaultStatus.value,
      );
      return access == EncryptionAccess.full ||
          access == EncryptionAccess.manage;
    },
  );
}

/// Over the archived chats: when one comes back.
const kArchivedChatsNote =
    'A new message brings a chat back to the inbox, unless you muted it.';

/// The way to the message requests: one quiet row over the chats.
class _RequestsRow extends StatelessWidget {
  const _RequestsRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _QuietRow(
    icon: DzIcons.personAdd,
    title: 'Message requests',
    count: formatCompactCount(count),
    semanticsLabel: 'Message requests ($count)',
    onTap: onTap,
  );
}

/// From a name to the messages: [query] searched in what was said.
class _SearchMessagesRow extends StatelessWidget {
  const _SearchMessagesRow({required this.query, required this.onTap});

  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _QuietRow(
    icon: DzIcons.search,
    title: 'Search messages for “$query”',
    onTap: onTap,
  );
}

class _QuietRow extends StatelessWidget {
  const _QuietRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.count,
    this.semanticsLabel,
  });

  final DzIconData icon;
  final String title;
  final String? count;
  final String? semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = context.appColors.accentText;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppMessagesLayout.gutter,
        0,
        AppMessagesLayout.gutter,
        6,
      ),
      child: AppTapArea(
        child: Semantics(
          button: true,
          label: semanticsLabel ?? title,
          excludeSemantics: true,
          onTap: onTap,
          child: Material(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.field),
            clipBehavior: Clip.antiAlias,
            child: AppInkWell(
              borderRadius: BorderRadius.circular(AppRadius.field),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    DzIcon(icon, size: 21, color: accent),
                    const SizedBox(width: AppSpacing.smd),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: AppFontSize.body,
                          fontWeight: AppTypeTokens.weightLabel,
                        ),
                      ),
                    ),
                    if (count case final count?) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        count,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: AppTypeTokens.weightUi,
                          color: accent,
                        ),
                      ),
                    ],
                    const SizedBox(width: AppSpacing.sm),
                    DzIcon(
                      DzIcons.chevronRight,
                      size: 17,
                      color: colors.onSurfaceVariant,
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

/// [builder] over [cubit]'s state; with no cubit (groups off), an empty
/// loaded state.
class _GroupsBuilder extends StatelessWidget {
  const _GroupsBuilder({required this.cubit, required this.builder});

  final GroupListCubit? cubit;
  final Widget Function(BuildContext context, GroupListState state) builder;

  static const _none = GroupListState(loading: false);

  @override
  Widget build(BuildContext context) {
    final cubit = this.cubit;
    if (cubit == null) return builder(context, _none);
    return BlocBuilder<GroupListCubit, GroupListState>(
      bloc: cubit,
      builder: builder,
    );
  }
}
