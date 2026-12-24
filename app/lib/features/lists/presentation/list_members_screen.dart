import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/context_pane_slots.dart';
import '../../../core/widgets/shell/shell_side_column.dart'
    show ShellSideColumnLease;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/presentation/bloc/user_list_cubit.dart';
import '../../graph/presentation/bloc/user_list_state.dart';
import '../../graph/presentation/widgets/paged_user_list.dart';
import '../../graph/presentation/widgets/user_list_row.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/lists_repository.dart';
import '../domain/lists_feature_flag.dart';
import 'lists_error_messages.dart';
import 'widgets/add_people_dialog.dart';
import 'widgets/list_suggested_members_card.dart';
import 'widgets/list_unavailable_view.dart';

/// `/lists/:id/members`: the people on a List, newest first, each with a
/// Follow button, and a search among them.
///
/// - 1 `ListListMembers` per page (20). A page can be short or empty while a
///   token is set, so the repository follows empty pages (up to 5) and the
///   list pages on scroll; a search reads the rest (a List holds at most 150).
/// - The owner has Add people, and Remove in each row's menu: the row leaves at
///   once, with Undo, and returns with a message if the call fails.
/// - With `list_suggestions` the owner sees who else may fit (up to 10), beside
///   the page where there is a side column, else above the people.
/// - The owner is read from the header the List's page holds; a deep link with
///   none asks for it once.
/// - NOT_FOUND shows the same "This List is unavailable" as the List's page;
///   FEATURE_DISABLED / UNIMPLEMENTED shows "not available yet".
class ListMembersScreen extends StatefulWidget {
  const ListMembersScreen({super.key, required this.listId});

  final String listId;

  @override
  State<ListMembersScreen> createState() => _ListMembersScreenState();
}

class _ListMembersScreenState extends State<ListMembersScreen> {
  late final ListsRepository _lists = context.read<ListsRepository>();
  late final UserListCubit _cubit = UserListCubit(fetchPage: _fetch)
    ..loadFirstPage();
  late final Stream<pb.ListInfo> _headers = _lists.headerChanges.where(
    (h) => h.listId == widget.listId,
  );
  final _side = ShellSideColumnLease();
  final _keys = <String, String>{};
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (_lists.header(widget.listId) == null) unawaited(_askHeader());
  }

  Future<void> _askHeader() async {
    try {
      await _lists.getList(widget.listId); // it arrives through the stream
    } on AppException {
      // The people say why; without a header nobody is offered to manage them.
    }
  }

  Future<GraphPage> _fetch({
    required int pageSize,
    required String pageToken,
  }) async {
    final page = await _lists.listMembers(
      listId: widget.listId,
      pageSize: pageSize,
      pageToken: pageToken,
      maxEmptyPages: 5,
    );
    return GraphPage(items: page.users, nextPageToken: page.nextPageToken);
  }

  @override
  void dispose() {
    _side.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _back() => context.canPop()
      ? context.pop()
      : context.go(AppRouter.listPath(widget.listId));

  Future<void> _search(String text) async {
    setState(() => _query = text.trim().toLowerCase());
    while (mounted &&
        _query.isNotEmpty &&
        _cubit.state.status == UserListStatus.ready &&
        _cubit.state.hasMore &&
        _cubit.state.loadMoreError == null) {
      await _cubit.loadMore();
    }
  }

  bool _matches(graph.UserListItem item) =>
      item.user.displayName.toLowerCase().contains(_query) ||
      '@${item.user.handle.toLowerCase()}'.contains(_query);

  Future<void> _addPeople() => showAddPeople(
    context,
    listId: widget.listId,
    onList: {for (final item in _cubit.state.items) item.user.userId},
    onAdded: _cubit.insertFirst,
  );

  Future<void> _remove(graph.UserListItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final userId = item.user.userId;
    final removed = _cubit.removeUser(userId);
    if (removed == null) return;
    final (person, index) = removed;
    try {
      await _lists.removeMember(
        // The same key for another try of the same person.
        idempotencyKey: _keys[userId] ??= ListsRepository.newIdempotencyKey(),
        listId: widget.listId,
        userId: userId,
      );
      _keys.remove(userId);
      messenger.showAppSnack(
        'Removed @${item.user.handle} from this List.',
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(_putBack(messenger, person, index)),
        ),
      );
    } on AppException catch (error) {
      _cubit.restoreItem(person, index);
      messenger.showAppSnack(listsErrorMessage(error));
    }
  }

  Future<void> _putBack(
    ScaffoldMessengerState messenger,
    graph.UserListItem person,
    int index,
  ) async {
    _cubit.restoreItem(person, index);
    try {
      await _lists.addMember(
        idempotencyKey: ListsRepository.newIdempotencyKey(),
        listId: widget.listId,
        userId: person.user.userId,
      );
    } on AppException catch (error) {
      _cubit.removeUser(person.user.userId);
      messenger.showAppSnack(listsErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<pb.ListInfo>(
    initialData: _lists.header(widget.listId),
    stream: _headers,
    builder: (context, header) => _page(context, header.data),
  );

  Widget _page(BuildContext context, pb.ListInfo? list) {
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    final isOwner = viewerUserId != null && list?.owner.userId == viewerUserId;
    final suggest =
        isOwner && isFeatureEnabled(context, kFeatureListSuggestions);
    final beside = shellSideColumnBeside(context);
    _side.set(
      context,
      active: suggest,
      builder: (_) => ListSuggestedMembersCard(
        listId: widget.listId,
        onAdded: _cubit.insertFirst,
      ),
    );
    final count = list?.memberCount ?? 0;
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind it
        // and ends with the bar's inset.
        bottom: false,
        child: AppMainColumn(
          child: BlocBuilder<UserListCubit, UserListState>(
            bloc: _cubit,
            buildWhen: (a, b) => a.error.runtimeType != b.error.runtimeType,
            builder: (context, state) {
              final ready =
                  state.error is! NotFoundException &&
                  state.error is! FeatureDisabledException;
              return Column(
                children: [
                  AppBackHeader(
                    title: list?.name ?? 'People on this List',
                    titleMaxLines: null,
                    onBack: _back,
                    subtitle: list == null
                        ? null
                        : count == 1
                        ? '1 person'
                        : '$count people',
                    actions: [
                      if (isOwner && ready)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.sm,
                          ),
                          // Large text leaves the title no room beside a pill.
                          child: MediaQuery.textScalerOf(context).scale(1) > 1.3
                              ? AppIconButton(
                                  icon: Icons.person_add_alt,
                                  tooltip: 'Add people',
                                  onPressed: () => unawaited(_addPeople()),
                                )
                              : AppPillButton(
                                  label: 'Add people',
                                  compact: true,
                                  onPressed: () => unawaited(_addPeople()),
                                ),
                        ),
                    ],
                  ),
                  if (ready && count > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        0,
                      ),
                      child: AppSearchBox(
                        hint: 'Search this List',
                        onChanged: (text) => unawaited(_search(text)),
                      ),
                    ),
                  // With nobody on the List there is no list to scroll it in.
                  if (ready && suggest && !beside && list?.memberCount == 0)
                    Flexible(
                      child: SingleChildScrollView(child: _suggestions()),
                    ),
                  Expanded(
                    child: ready
                        ? _people(
                            viewerUserId,
                            isOwner: isOwner,
                            suggestions: suggest && !beside,
                          )
                        : _unavailable(state.error!),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _suggestions() => ListSuggestedMembersCard(
    listId: widget.listId,
    onAdded: _cubit.insertFirst,
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.smd,
      AppSpacing.md,
      AppSpacing.xs,
    ),
  );

  Widget _unavailable(AppException error) => Center(
    child: SingleChildScrollView(
      child: error is NotFoundException
          ? const ListUnavailableView()
          : const AppEmptyView(
              icon: Icons.list_alt_outlined,
              title: "Lists aren't available right now",
              subtitle: 'Please try again in a little while.',
            ),
    ),
  );

  Widget _people(
    String? viewerUserId, {
    required bool isOwner,
    required bool suggestions,
  }) => PagedUserList(
    cubit: _cubit,
    emptyMessage: _query.isEmpty
        ? 'No one is on this List yet'
        : 'No one on this List matches',
    itemFilter: _query.isEmpty ? null : _matches,
    header: suggestions && _query.isEmpty ? _suggestions() : null,
    rowBuilder: (context, item) => UserListRow(
      key: ValueKey(item.user.userId),
      item: item,
      showDivider: false,
      onProfileTap: item.user.userId.isEmpty
          ? null
          : () => context.push(AppRouter.profileByIdPath(item.user.userId)),
      extraAction: isOwner && item.user.userId != viewerUserId
          ? PopupMenuButton<VoidCallback>(
              tooltip: 'Options for @${item.user.handle}',
              icon: const Icon(Icons.more_horiz),
              onSelected: (choice) => choice(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => unawaited(_remove(item)),
                  child: const AppMenuItemRow(
                    icon: Icons.person_remove_outlined,
                    label: 'Remove from this List',
                    destructive: true,
                  ),
                ),
              ],
            )
          : null,
    ),
  );
}
