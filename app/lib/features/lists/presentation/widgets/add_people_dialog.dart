import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/app_form_header.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../graph/presentation/bloc/user_list_cubit.dart';
import '../../../graph/presentation/widgets/paged_user_list.dart';
import '../../../graph/presentation/widgets/user_list_row.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/lists_repository.dart';
import '../lists_error_messages.dart';
import 'list_suggested_members_card.dart' show AddSuggestionButton;

const _typing = Duration(milliseconds: 300);

/// "Add people" to the List [listId]: the people the viewer follows, with a
/// search among them and an Add button each. A page on a phone, a dialog from
/// 600 dp. [onList] is who is known to be on it; [onAdded] hears of each one
/// added.
Future<void> showAddPeople(
  BuildContext context, {
  required String listId,
  required Set<String> onList,
  required ValueChanged<graph.UserListItem> onAdded,
}) {
  final body = _AddPeople(
    listId: listId,
    onList: onList,
    onAdded: onAdded,
    lists: context.read<ListsRepository>(),
    people: context.read<GraphRepository>(),
    viewer: context.read<OnboardingBloc>().state.myUserId ?? '',
  );
  if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(body: SafeArea(child: body)),
      ),
    );
  }
  return showAppMaterialDialog<void>(
    context: context,
    maxWidth: 480,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
        // The page behind has snackbars of its own; these belong here.
        child: ScaffoldMessenger(child: Scaffold(body: body)),
      ),
    ),
  );
}

class _AddPeople extends StatefulWidget {
  const _AddPeople({
    required this.listId,
    required this.onList,
    required this.onAdded,
    required this.lists,
    required this.people,
    required this.viewer,
  });

  final String listId;
  final Set<String> onList;
  final ValueChanged<graph.UserListItem> onAdded;
  final ListsRepository lists;
  final GraphRepository people;
  final String viewer;

  @override
  State<_AddPeople> createState() => _AddPeopleState();
}

class _AddPeopleState extends State<_AddPeople> {
  late final UserListCubit _cubit = UserListCubit(fetchPage: _fetch)
    ..loadFirstPage();
  late final Set<String> _onList = {...widget.onList};
  final _busy = <String>{};
  final _keys = <String, String>{};
  String _query = '';
  Timer? _wait;
  String? _error;

  Future<GraphPage> _fetch({
    required int pageSize,
    required String pageToken,
  }) => _query.isEmpty
      ? widget.people.listFollowing(
          userId: widget.viewer,
          pageSize: pageSize,
          pageToken: pageToken,
        )
      : widget.people.searchFollowing(_query);

  @override
  void dispose() {
    _wait?.cancel();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _search(String text) {
    _wait?.cancel();
    _wait = Timer(_typing, () {
      if (text.trim() == _query) return;
      setState(() => _query = text.trim());
      unawaited(_cubit.loadFirstPage());
    });
  }

  Future<void> _add(graph.UserListItem item) async {
    final id = item.user.userId;
    setState(() {
      _busy.add(id);
      _error = null;
    });
    AppException? failed;
    try {
      await widget.lists.addMember(
        // The same key for another try of the same person.
        idempotencyKey: _keys[id] ??= ListsRepository.newIdempotencyKey(),
        listId: widget.listId,
        userId: id,
      );
      widget.onAdded(item);
    } on AppException catch (error) {
      failed = error;
    }
    if (!mounted) return;
    setState(() {
      _busy.remove(id);
      if (failed == null) {
        _onList.add(id);
      } else {
        _error = listsErrorMessage(failed);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFormHeader(
          title: 'Add people',
          cancelLabel: 'Done',
          onCancel: () => Navigator.of(context).pop(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: AppSearchBox(
            hint: 'Search people you follow',
            onChanged: _search,
          ),
        ),
        if (_error case final error?)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(
                error,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
        Expanded(
          child: PagedUserList(
            cubit: _cubit,
            emptyMessage: _query.isEmpty
                ? 'Follow people first, or add someone from their profile'
                : 'No one you follow matches',
            rowBuilder: (context, item) {
              final id = item.user.userId;
              return UserListRow(
                key: ValueKey(id),
                item: item,
                showDivider: false,
                trailing: _onList.contains(id)
                    ? const AppPillButton(
                        label: 'On this List',
                        variant: AppButtonVariant.outline,
                        compact: true,
                        onPressed: null,
                      )
                    : AddSuggestionButton(
                        handle: item.user.handle,
                        busy: _busy.contains(id),
                        onPressed: () => unawaited(_add(item)),
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}
