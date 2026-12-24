import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../graph/presentation/widgets/user_list_row.dart';
import '../../data/lists_repository.dart';
import '../bloc/list_suggestions_cubit.dart';
import '../lists_error_messages.dart';

/// How many people the card shows before "Show more".
const kListSuggestionsCollapsedRows = 3;

/// The "Suggested members" card of a List the viewer owns (the
/// `list_suggestions` flag and the owner check are the caller's): one
/// `ListSuggestedMembers` when it first appears, and an Add button per person.
/// Nothing while loading, when empty and when the call failed. [onAdded]
/// receives the person once they are on the List. Errors of Add show a
/// snackbar.
class ListSuggestedMembersCard extends StatefulWidget {
  const ListSuggestedMembersCard({
    super.key,
    required this.listId,
    required this.onAdded,
    this.margin = const EdgeInsets.only(bottom: AppSpacing.md),
  });

  final String listId;
  final ValueChanged<graph.UserListItem> onAdded;
  final EdgeInsetsGeometry margin;

  @override
  State<ListSuggestedMembersCard> createState() =>
      _ListSuggestedMembersCardState();
}

class _ListSuggestedMembersCardState extends State<ListSuggestedMembersCard> {
  late final ListSuggestionsCubit _cubit = ListSuggestionsCubit(
    repository: context.read<ListsRepository>(),
    listId: widget.listId,
  )..load();
  bool _expanded = false;

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _add(String userId) async {
    final result = await _cubit.add(userId);
    if (!mounted) return;
    final item = result.item;
    if (result.added && item != null) {
      widget.onAdded(item);
      return;
    }
    final error = result.error;
    if (error != null) {
      showAppSnack(context, listsErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ListSuggestionsCubit, ListSuggestionsState>(
      bloc: _cubit,
      builder: (context, state) {
        final items = state.items;
        if (state.status != ListSuggestionsStatus.ready || items.isEmpty) {
          return const SizedBox.shrink();
        }
        final collapsed =
            !_expanded && items.length > kListSuggestionsCollapsedRows;
        final shown = collapsed
            ? items.take(kListSuggestionsCollapsedRows).toList()
            : items;
        return ContextPaneCard(
          title: 'Suggested members',
          margin: widget.margin,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A stable key per person, so a removed row hands nothing to the
              // one that moved up.
              for (final person in shown)
                UserListRow(
                  key: ValueKey('suggested-${person.user.userId}'),
                  item: person,
                  showDivider: false,
                  trailing: AddSuggestionButton(
                    handle: person.user.handle,
                    busy: state.busyIds.contains(person.user.userId),
                    onPressed: () => _add(person.user.userId),
                  ),
                ),
              if (collapsed)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppPillButton(
                    label: 'Show more',
                    variant: AppButtonVariant.text,
                    onPressed: () => setState(() => _expanded = true),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The Add pill of a suggested person; disabled while its call is in flight.
class AddSuggestionButton extends StatelessWidget {
  const AddSuggestionButton({
    super.key,
    required this.handle,
    required this.busy,
    required this.onPressed,
  });

  final String handle;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: !busy,
      label: 'Add @$handle to this List',
      excludeSemantics: true,
      onTap: busy ? null : onPressed,
      child: AppPillButton(
        label: 'Add',
        compact: true,
        variant: AppButtonVariant.navy,
        onPressed: busy ? null : onPressed,
      ),
    );
  }
}
