import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import 'e2ee/encryption_access_builder.dart';
import 'widgets/not_encrypted_note.dart';
import '../../../core/widgets/layout/dialog_layout.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart' show Folder;
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../graph/presentation/bloc/user_list_cubit.dart';
import '../../graph/presentation/bloc/user_list_state.dart';
import '../../graph/presentation/widgets/paged_user_list.dart';
import '../../graph/presentation/widgets/user_list_row.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/following_people_source.dart';
import '../data/messaging_repository.dart';
import '../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../domain/e2ee/device/encryption_access.dart';
import '../domain/e2ee/device/encryption_device.dart';
import '../domain/message_suggestions.dart';
import '../domain/messaging_feature_flag.dart';
import '../domain/people_source.dart';
import '../domain/share_post_target.dart';
import 'bloc/message_suggestions_cubit.dart';
import 'bloc/recipient_picker_cubit.dart';
import 'bloc/share_post_cubit.dart';
import '../groups/domain/groups_feature_flag.dart';
import 'message_dialog.dart';
import 'messaging_error_messages.dart';
import 'open_conversation.dart';
import 'share_post_error_messages.dart' show sharePostRowReason;
import 'widgets/pick_check.dart';
import 'widgets/share_post_bar.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/vault/vault_status.dart' show VaultStatus;
part 'recipient_resolution.dart';

/// The "To:" field's key.
const kRecipientFieldKey = ValueKey('recipient-field');

/// Key of the "Message @handle" row.
const kRecipientHandleRowKey = ValueKey('recipient-handle-row');

/// Shown when nobody the caller follows matches what is typed.
const kRecipientNoMatchText = 'No one you follow matches';

/// The page of `/messages/new`. [source] is where people come from; null = the
/// caller's Following list.
class RecipientPickerPage extends MessageDialogPage {
  RecipientPickerPage({super.key, PeopleSource? source})
    : super(
        height: kNewMessageDialogHeight,
        builder: (context) => RecipientPicker(source: source),
      );
}

/// The one picker of Messages: a search over a list of people, for a chat, a
/// group and a post to share.
///
/// - Empty field: "Make a group" (flag `groups`), the people of the cached
///   inbox ("Recent"), the server's suggestions, then the people the caller
///   follows (`ListFollowing` through the [PeopleSource], paged). Needs
///   `graph`; without it the list is replaced by a hint to type a handle.
/// - Typing: the source's typeahead (`search` on, debounced, at least two
///   characters), else the loaded rows filtered in place. Text that is a valid
///   handle adds a "Message @handle" row, resolved with `GetProfile` on tap.
/// - Picking a person calls [onPicked]; the default replaces this page with
///   the existing conversation or a draft ([openConversationWith]).
/// - Needs `messaging`; without it, a short "not available" line.
///
/// With [share] set it is the "Send in a message" picker, the same list and
/// search with these additions: a row toggles a check (up to
/// [kSharePostMaxRecipients] people), and a foot with an optional caption and Send sends the post to
/// each person in turn with a result per row ([SharePostCubit]). It needs
/// `messaging` and `dm_post_share` for the caller.
class RecipientPicker extends StatelessWidget {
  const RecipientPicker({super.key, this.source, this.onPicked, this.share});

  /// The post to send; null is the new-message picker.
  final SharePostTarget? share;

  /// Where people come from; defaults to the caller's Following list.
  final PeopleSource? source;

  /// Test seam / navigation: called with the chosen person.
  final void Function(BuildContext context, common.AuthorSnapshot peer)?
  onPicked;

  @override
  Widget build(BuildContext context) {
    final title = share == null ? 'New message' : 'Send in a message';
    if (!isFeatureEnabled(context, kFeatureMessaging) ||
        (share != null &&
            !share!.linkOnly &&
            !isFeatureEnabled(context, kFeatureDmPostShare))) {
      return Column(
        children: [
          AppBackHeader(
            title: title,
            close: true,
            titleMaxLines: 2,
            line: false,
            onBack: () => _close(context, dialogRoute: share != null),
          ),
          const Expanded(
            child: Center(
              child: AppEmptyView(
                icon: DzIcons.mail,
                title: "Messages aren't available yet",
              ),
            ),
          ),
        ],
      );
    }
    return _PickerView(
      source: source,
      searchEnabled: isFeatureEnabled(context, kPickerSearchFlag),
      graphEnabled: isFeatureEnabled(context, kFeatureGraph),
      suggestionsEnabled:
          share == null && isFeatureEnabled(context, kFeatureDmSuggestions),
      groupsEnabled: share == null && isFeatureEnabled(context, kFeatureGroups),
      onPicked: onPicked,
      share: share,
    );
  }
}

/// Closes the picker. The share picker is a plain dialog route, not a page of
/// the router, so it pops itself: `context.pop` would act on the router's
/// pages under it.
void _close(BuildContext context, {bool dialogRoute = false}) {
  if (dialogRoute) {
    Navigator.of(context).pop();
  } else if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRouter.messagesPath);
  }
}

class _PickerView extends StatefulWidget {
  const _PickerView({
    required this.source,
    required this.searchEnabled,
    required this.graphEnabled,
    required this.suggestionsEnabled,
    required this.groupsEnabled,
    required this.onPicked,
    required this.share,
  });

  final PeopleSource? source;
  final SharePostTarget? share;
  final bool searchEnabled;
  final bool graphEnabled;

  /// `dm_suggestions` (new-message mode only): the server's "Suggested"
  /// section before anything is typed.
  final bool suggestionsEnabled;

  /// "Make a group" over the people.
  final bool groupsEnabled;
  final void Function(BuildContext, common.AuthorSnapshot)? onPicked;

  @override
  State<_PickerView> createState() => _PickerViewState();
}

class _PickerViewState extends State<_PickerView> {
  final _controller = TextEditingController();
  late final PeopleSource _source;
  late final UserListCubit _following;
  late final RecipientPickerCubit _picker;
  SharePostCubit? _share;
  MessageSuggestionsCubit? _suggestions;
  String? _ownUserId;

  /// The people of the cached inbox, newest first (no request).
  List<graph.UserListItem> _recents = const [];

  @override
  void initState() {
    super.initState();
    final ownUserId = context.read<OnboardingBloc>().state.myUserId;
    _ownUserId = ownUserId;
    final target = widget.share;
    if (target != null) {
      final repository = context.read<MessagingRepository>();
      // Plan 5b Task 14, fix round A and B: the share cubit ALWAYS gets the
      // provided port, whatever the access is (a send that skips the port
      // bypasses its fail-closed answers). `postId` stays the share target's
      // id (`engagementTargetId`: a REPOST's original), which the check is
      // asked about. `checkEnabled` is true exactly when `dm_share_check` is
      // on, read live at each send. With it on: one `checkPostShare`, then
      // the per-row sends through the port. With it off the cubit routes
      // each row from the cache and the vault's known set without sending: a
      // plain row is today's plain share (the server runs its own check), an
      // encrypted row (or one that could start encrypted, `e2ee_dm` on and no
      // cached conversation) is refused with the flag-off line and no call.
      final port = context.read<EncryptedMessaging?>();
      final onboarding = context.read<OnboardingBloc>();
      final device = context.read<EncryptionDevice?>();
      // The access, read live at each send (the flag and the vault change).
      // No device in the tree reads as `hidden`.
      EncryptionAccess accessNow() => device == null
          ? EncryptionAccess.hidden
          : encryptionAccessOf(
              flagOn: onboarding.state.enabledFeatures.contains(kFeatureE2eeDm),
              vaultKnown: device.vaultKnown,
              status: device.vaultStatus.value,
            );
      _share = SharePostCubit(
        repository: repository,
        postId: target.postId,
        url: target.url,
        ownUserId: ownUserId,
        isEnabled: () => repository.enabled,
        encrypted: port,
        check: port == null ? null : repository.checkPostShare,
        checkEnabled: port == null
            ? null
            : () {
                // The server's check is used only when a vault may exist
                // here (`full` or `manage`); with `hidden` the rows route
                // from the cache and no CheckPostShare is made.
                final access = accessNow();
                return (access == EncryptionAccess.full ||
                        access == EncryptionAccess.manage) &&
                    onboarding.state.enabledFeatures.contains(
                      kFeatureDmShareCheck,
                    );
              },
        vaultNotReady: () =>
            device != null &&
            device.vaultKnown &&
            device.vaultStatus.value != VaultStatus.ready,
        mayStartEncryption: () =>
            onboarding.state.enabledFeatures.contains(kFeatureE2eeDm),
        // Plan 6 Task 1.B: read live before each row; fails closed while the
        // flag set is unknown or another user's. While it answers true no
        // row goes in plaintext.
        encryptionRequired: e2eeRequiredOf(onboarding),
        onUnexpectedError: context.read<UnexpectedErrorReporter>(),
      );
    }
    unawaited(_loadRecents(context.read<MessagingRepository>()));
    if (widget.suggestionsEnabled) {
      _suggestions = MessageSuggestionsCubit(
        repository: context.read<MessagingRepository>(),
        ownUserId: ownUserId,
      )..load();
    }
    _source =
        widget.source ??
        FollowingPeopleSource(
          graphRepository: context.read<GraphRepository>(),
          userId: ownUserId ?? '',
        );
    _following = UserListCubit(
      fetchPage: ({required pageSize, required pageToken}) async {
        final page = await _source.page(
          pageSize: pageSize,
          pageToken: pageToken,
        );
        return GraphPage(items: page.items, nextPageToken: page.nextPageToken);
      },
    );
    if (widget.graphEnabled) _following.loadFirstPage();
    _picker = RecipientPickerCubit(
      source: _source,
      identityRepository: context.read<IdentityRepository>(),
      searchEnabled: widget.searchEnabled,
      ownUserId: ownUserId,
      onUnexpectedError: context.read<UnexpectedErrorReporter>(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    unawaited(_following.close());
    unawaited(_picker.close());
    unawaited(_share?.close());
    unawaited(_suggestions?.close());
    super.dispose();
  }

  /// The first few people of the cached inbox: local only, so opening the
  /// picker costs no request. A broken disk just means no "Recent".
  Future<void> _loadRecents(MessagingRepository repository) async {
    try {
      final snapshot = await repository.cachedConversations(
        Folder.FOLDER_INBOX,
      );
      if (!mounted) return;
      final seen = <String>{};
      final rows = <graph.UserListItem>[];
      for (final c in snapshot.conversations) {
        final id = c.peer.userId;
        if (id.isEmpty || id == _ownUserId || !seen.add(id)) continue;
        rows.add(graph.UserListItem(user: c.peer));
        if (rows.length == kSharePostRecentMax) break;
      }
      setState(() => _recents = rows);
    } on Object {
      // No "Recent" section.
    }
  }

  void _pick(common.AuthorSnapshot peer) {
    final share = _share;
    if (share != null) {
      share.toggle(peer);
      return;
    }
    final handler = widget.onPicked;
    if (handler != null) {
      handler(context, peer);
    } else {
      openConversationWith(context, peer, replace: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<UserListCubit>.value(value: _following),
        BlocProvider<RecipientPickerCubit>.value(value: _picker),
        if (_share != null) BlocProvider<SharePostCubit>.value(value: _share!),
      ],
      child: Column(
        children: [
          AppBackHeader(
            title: _share == null ? 'New message' : 'Send in a message',
            close: true,
            titleMaxLines: 2,
            line: false,
            onBack: () => _close(context, dialogRoute: _share != null),
          ),
          const _PlainNote(),
          if (_share == null) ..._search() else _shareSearch(),
          Expanded(
            child: _share == null
                ? _list()
                : BlocSelector<SharePostCubit, SharePostState, bool>(
                    selector: (state) => state.started,
                    // Once Send was pressed the list is exactly the chosen
                    // people in send order, each with its result: a person
                    // picked through "Send to @handle", or hidden by what is
                    // typed, has a row too.
                    builder: (context, started) =>
                        started ? const _ShareResults() : _list(),
                  ),
          ),
          if (_share != null)
            SharePostBar(onDone: () => _close(context, dialogRoute: true)),
        ],
      ),
    );
  }

  List<Widget> _search() => [
    Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        10,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: AppSearchBox(
        key: kRecipientFieldKey,
        controller: _controller,
        // On a phone the keyboard would stand over the people.
        autofocus: opensAsDialog(context),
        hint: 'Search people or type a handle',
        onChanged: _picker.queryChanged,
      ),
    ),
    const _ResolveError(),
  ];

  /// Share mode: the "To:" field and, under it, the chosen people as
  /// removable chips (an off-list pick is visible and can be dropped). Both
  /// leave once Send was pressed (the results list takes over).
  Widget _shareSearch() {
    return BlocSelector<SharePostCubit, SharePostState, bool>(
      selector: (state) => state.started,
      builder: (context, started) => started
          ? const SizedBox.shrink()
          : Column(children: [..._search(), const _ShareChips()]),
    );
  }

  Widget _list() {
    return BlocBuilder<RecipientPickerCubit, RecipientPickerState>(
      builder: (context, state) => _body(state),
    );
  }

  /// Over the Following rows: who you wrote to last, whom the server
  /// suggests, then their own title. Typing leaves the title alone.
  Widget _header(RecipientPickerState state) {
    if (state.hasQuery) return const PickHeading(_kFollowingTitle);
    return _withSuggestions(
      (s) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [..._before(s), const PickHeading(_kFollowingTitle)],
      ),
    );
  }

  /// [builder] over the server's suggestions; none while they are off.
  Widget _withSuggestions(Widget Function(MessageSuggestionsState) builder) {
    final suggestions = _suggestions;
    return suggestions == null
        ? builder(const MessageSuggestionsState())
        : BlocBuilder<MessageSuggestionsCubit, MessageSuggestionsState>(
            bloc: suggestions,
            builder: (context, s) => builder(s),
          );
  }

  /// "Recent" and "Suggested", each while it has someone.
  List<Widget> _before(MessageSuggestionsState s) {
    final suggested = [
      for (final x in s.suggestions)
        if (!_isRecent(x.user.userId)) x,
    ];
    return [
      if (_recents.isNotEmpty) ...[
        const PickHeading('Recent'),
        for (final item in _recents)
          _PickerRow(
            key: ValueKey('recent-${item.user.userId}'),
            item: item,
            share: _share != null,
            onTap: () => _pick(item.user),
          ),
      ],
      if (suggested.isNotEmpty) ...[
        const PickHeading('Suggested'),
        for (final suggestion in suggested)
          _PickerRow(
            key: ValueKey('suggestion-${suggestion.user.userId}'),
            item: graph.UserListItem(user: suggestion.user),
            subtitle: messageSuggestionReason(suggestion),
            onTap: () => _pick(suggestion.user),
          ),
      ],
    ];
  }

  bool _isRecent(String userId) => _recents.any((r) => r.user.userId == userId);

  /// Whether the Following row [item] shows: it matches the typed text, is
  /// not the caller, and is not already listed under "Recent".
  bool _showFollowing(
    graph.UserListItem item,
    RecipientPickerState state,
    String query,
  ) {
    final id = item.user.userId;
    if (_share != null && id == _ownUserId) return false;
    if (!state.hasQuery && _isRecent(id)) return false;
    return !state.hasQuery || _matches(item.user, query);
  }

  Widget _body(RecipientPickerState state) {
    final remote = state.hasQuery ? state.remote : null;
    final query = state.normalized;
    final candidate = state.hasQuery ? state.handleCandidate : null;
    return Column(
      children: [
        if (widget.groupsEnabled && !state.hasQuery)
          _MakeAGroup(
            onTap: () => context.pushReplacement(AppRouter.groupNewPath),
          ),
        if (candidate != null)
          BlocBuilder<UserListCubit, UserListState>(
            builder: (context, following) {
              final listed = [
                ...following.items,
                ...?remote,
              ].any((i) => i.user.handle.toLowerCase() == candidate);
              return listed
                  ? const SizedBox.shrink()
                  : _HandleRow(
                      verb: _share == null ? 'Message' : 'Send to',
                      handle: candidate,
                      busy: state.resolving,
                      onTap: () => _pickHandle(candidate),
                    );
            },
          ),
        Expanded(
          child: remote != null
              ? _remoteResults(remote)
              : state.hasQuery && state.searching
              ? const SingleChildScrollView(
                  physics: NeverScrollableScrollPhysics(),
                  child: UserListSkeleton(),
                )
              : widget.graphEnabled
              ? _orTheRest(
                  state,
                  PagedUserList(
                    cubit: _following,
                    emptyIcon: DzIcons.mail,
                    emptyMessage: state.hasQuery
                        ? kRecipientNoMatchText
                        : "You're not following anyone yet. Type a handle to "
                              'message someone.',
                    itemFilter: (item) => _showFollowing(item, state, query),
                    header: _header(state),
                    rowBuilder: (context, item) => _PickerRow(
                      key: ValueKey(item.user.userId),
                      item: item,
                      share: _share != null,
                      onTap: () => _pick(item.user),
                    ),
                  ),
                )
              // Without `graph` there is no Following list; the people of the
              // cached inbox and the suggestions still stand.
              : state.hasQuery
              ? (candidate != null
                    ? const SizedBox.shrink()
                    : const _TypeAHandle())
              : _withSuggestions((s) {
                  final rows = _before(s);
                  return rows.isEmpty
                      ? const _TypeAHandle()
                      : ListView(children: rows);
                }),
        ),
      ],
    );
  }

  /// The Following list carries "Recent" and "Suggested" as its header, but it
  /// draws no header while it loads, fails or is empty: then (and only then)
  /// they stand alone, so they show for someone who follows nobody.
  Widget _orTheRest(RecipientPickerState state, Widget paged) {
    if (state.hasQuery) return paged;
    return _withSuggestions((s) {
      final rows = _before(s);
      if (rows.isEmpty) return paged;
      return BlocBuilder<UserListCubit, UserListState>(
        bloc: _following,
        builder: (context, following) {
          final hasRows =
              (following.status == UserListStatus.ready ||
                  following.status == UserListStatus.loadingMore) &&
              following.items.any((i) => _showFollowing(i, state, ''));
          return hasRows ? paged : ListView(children: rows);
        },
      );
    });
  }

  Widget _remoteResults(List<graph.UserListItem> all) {
    final rows = _share == null
        ? all
        : [
            for (final r in all)
              if (r.user.userId != _ownUserId) r,
          ];
    if (rows.isEmpty) {
      return const Center(
        child: AppEmptyView(icon: DzIcons.search, title: kRecipientNoMatchText),
      );
    }
    return ListView.builder(
      itemCount: rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return const PickHeading(_kFollowingTitle);
        final item = rows[index - 1];
        return _PickerRow(
          key: ValueKey(item.user.userId),
          item: item,
          share: _share != null,
          onTap: () => _pick(item.user),
        );
      },
    );
  }
}

const _kFollowingTitle = 'People you follow';

/// The first row of a new message: a group in place of one person.
class _MakeAGroup extends StatelessWidget {
  const _MakeAGroup({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _DiscRow(icon: DzIcons.people, title: 'Make a group', onTap: onTap);
}

/// A row that is not a person: a round icon where the picture would be.
class _DiscRow extends StatelessWidget {
  const _DiscRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.busy = false,
  });

  final DzIconData icon;
  final String title;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      enabled: !busy,
      label: title,
      excludeSemantics: true,
      onTap: busy ? null : onTap,
      child: AppInkWell(
        onTap: busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Container(
                width: AppSize.avatarRow,
                height: AppSize.avatarRow,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.appColors.tealTint,
                ),
                child: DzIcon(
                  icon,
                  size: 22,
                  color: context.appColors.accentText,
                ),
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Text(title, style: AppTextStyles.dzRowTitle(theme)),
              ),
              if (busy) const AppSpinner(),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeAHandle extends StatelessWidget {
  const _TypeAHandle();

  @override
  Widget build(BuildContext context) => const Center(
    child: AppEmptyView(
      icon: DzIcons.at,
      title: 'Type a handle',
      subtitle: 'Enter the @handle of the person.',
    ),
  );
}

/// That messages are not encrypted, while this device has no encryption.
class _PlainNote extends StatelessWidget {
  const _PlainNote();

  @override
  Widget build(BuildContext context) => EncryptionAccessBuilder(
    builder: (context, access) => switch (access) {
      EncryptionAccess.full ||
      EncryptionAccess.manage => const SizedBox.shrink(),
      _ => const Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: NotEncryptedNote(),
        ),
      ),
    },
  );
}

bool _matches(common.AuthorSnapshot user, String query) =>
    user.handle.toLowerCase().contains(query) ||
    user.displayName.toLowerCase().contains(query);

/// The inline answer of a failed "Message @handle" resolve.
class _ResolveError extends StatelessWidget {
  const _ResolveError();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RecipientPickerCubit, RecipientPickerState>(
      buildWhen: (a, b) => a.resolveError != b.resolveError,
      builder: (context, state) {
        final error = state.resolveError;
        if (error == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                _resolveErrorText(error, state.handleCandidate),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One answer for a missing, suspended or blocking account (the server's
/// NOT_FOUND is identical for all three).
String _resolveErrorText(AppException error, String? handle) => switch (error) {
  NotFoundException() =>
    handle == null
        ? "We couldn't find that person."
        : "We couldn't find @$handle.",
  ValidationException() => error.message,
  _ => messagingErrorMessage(error),
};

/// A [UserListRow] without a Follow button that opens the person on tap: one
/// button for a screen reader ("Name, @handle"), at least 48dp tall.
class _PickerRow extends StatelessWidget {
  const _PickerRow({
    super.key,
    required this.item,
    required this.onTap,
    this.share = false,
    this.subtitle,
  });

  /// Why the person is offered (a server suggestion), under the @handle.
  final String? subtitle;

  final graph.UserListItem item;
  final VoidCallback onTap;

  /// Share mode: at the end stand the check and the result of the send
  /// ([SharePostRowTrailing]).
  final bool share;

  @override
  Widget build(BuildContext context) {
    if (!share) return _build(context, null);
    return BlocSelector<SharePostCubit, SharePostState, ShareRecipient?>(
      selector: (state) {
        for (final r in state.recipients) {
          if (r.peer.userId == item.user.userId) return r;
        }
        return null;
      },
      builder: _build,
    );
  }

  Widget _build(BuildContext context, ShareRecipient? chosen) {
    final user = item.user;
    final name = user.displayName.isEmpty
        ? '@${user.handle}'
        : user.displayName;
    // The row's tick is excluded with the rest of it: it is said here,
    // right after the name.
    final who = [
      name,
      ?verifiedKindOf(
        brand: user.verified,
        subscriber: user.subscriptionVerified,
      )?.label,
      if (user.displayName.isNotEmpty) '@${user.handle}',
    ].join(', ');
    return Semantics(
      button: true,
      selected: share ? chosen != null : null,
      label: share
          ? _shareLabel(who, chosen)
          : subtitle == null
          ? 'Message $who'
          : 'Message $who, $subtitle',
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        onTap: onTap,
        child: UserListRow(
          item: item,
          showDivider: false,
          subtitle: subtitle,
          trailing: share
              ? SharePostRowTrailing(recipient: chosen)
              : const SizedBox.shrink(),
        ),
      ),
    );
  }

  /// "Send to Name, @handle", then where this person stands.
  static String _shareLabel(String who, ShareRecipient? chosen) {
    final state = switch (chosen?.status) {
      null => '',
      ShareRowStatus.idle => ', selected',
      ShareRowStatus.sending => ', sending',
      ShareRowStatus.sent => ', sent',
      ShareRowStatus.failed => ', ${sharePostRowReason(chosen!.error!)}',
      ShareRowStatus.skipped => ', not sent',
    };
    return 'Send to $who$state';
  }
}

/// "Message @handle" for text that is a valid handle and not in the loaded
/// Following rows; resolved with `GetProfile` on tap.
class _HandleRow extends StatelessWidget {
  const _HandleRow({
    required this.verb,
    required this.handle,
    required this.busy,
    required this.onTap,
  });

  /// "Message" (the new-message picker) or "Send to" (the share picker).
  final String verb;
  final String handle;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _DiscRow(
    key: kRecipientHandleRowKey,
    icon: DzIcons.at,
    title: '$verb @$handle',
    busy: busy,
    onTap: onTap,
  );
}

/// The people chosen so far, as removable chips (share mode, before Send).
/// Empty: nothing is drawn.
class _ShareChips extends StatelessWidget {
  const _ShareChips();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SharePostCubit, SharePostState>(
      buildWhen: (a, b) =>
          a.recipients.length != b.recipients.length ||
          !_sameIds(a.recipients, b.recipients),
      builder: (context, state) {
        if (state.recipients.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final r in state.recipients)
                  AppFocusRing(
                    child: InputChip(
                      key: ValueKey('share-chip-${r.peer.userId}'),
                      label: Text(
                        r.peer.displayName.isEmpty
                            ? '@${r.peer.handle}'
                            : r.peer.displayName,
                      ),
                      deleteButtonTooltipMessage: 'Remove @${r.peer.handle}',
                      onDeleted: () =>
                          context.read<SharePostCubit>().toggle(r.peer),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static bool _sameIds(List<ShareRecipient> a, List<ShareRecipient> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].peer.userId != b[i].peer.userId) return false;
    }
    return true;
  }
}

/// After Send: exactly the chosen people, in send order, each with the result
/// of their send (sending, sent, the reason it failed, or not sent). Whoever
/// was chosen has a row, however they were found.
class _ShareResults extends StatelessWidget {
  const _ShareResults();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SharePostCubit, SharePostState>(
      buildWhen: (a, b) => a.recipients != b.recipients,
      builder: (context, state) => ListView(
        children: [
          for (final r in state.recipients)
            _PickerRow(
              key: ValueKey('share-result-${r.peer.userId}'),
              item: graph.UserListItem(user: r.peer),
              share: true,
              onTap: () {},
            ),
        ],
      ),
    );
  }
}
