import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../graph/presentation/widgets/user_list_row.dart';
import '../bloc/list_detail_cubit.dart';
import '../bloc/list_detail_state.dart';
import 'list_suggested_members_card.dart';

/// How many people "People on this List" names.
const _rows = 3;

/// Beside a List: the newest people on it and, for its owner with
/// [suggestions], who else may fit.
class ListSideBoxes extends StatelessWidget {
  const ListSideBoxes({
    super.key,
    required this.detail,
    required this.suggestions,
    required this.onAdded,
  });

  final ListDetailCubit detail;
  final bool suggestions;
  final ValueChanged<graph.UserListItem> onAdded;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ListDetailCubit, ListDetailState>(
        bloc: detail,
        builder: (context, state) {
          final list = state.header;
          final people = state.recentMembers.take(_rows).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (list != null && people.isNotEmpty)
                ContextPaneCard(
                  rows: 0,
                  key: const ValueKey('list-people'),
                  title: 'People on this List',
                  actionLabel: 'See all ${list.memberCount}',
                  onAction: () =>
                      context.push(AppRouter.listMembersPath(detail.listId)),
                  child: Column(
                    children: [
                      for (final person in people)
                        UserListRow(
                          key: ValueKey(person.user.userId),
                          item: person,
                          showDivider: false,
                          beside: true,
                          onProfileTap: () => context.push(
                            AppRouter.profileByIdPath(person.user.userId),
                          ),
                        ),
                    ],
                  ),
                ),
              if (suggestions)
                ListSuggestedMembersCard(
                  listId: detail.listId,
                  onAdded: onAdded,
                ),
            ],
          );
        },
      );
}
