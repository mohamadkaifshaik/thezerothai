import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../graph/data/graph_repository.dart';
import '../../../graph/presentation/widgets/user_list_row.dart';
import 'thread_cubit.dart';

/// How many people the card shows before "Show more", and after it.
const kConversationPeopleRows = 3;
const kConversationPeopleMax = 10;

/// The people who take part in [state]'s conversation beside the author of
/// the open post, each once, in the order of their posts on the page: who it
/// answers first, then who answers it. Never the viewer or a deleted account.
List<common.AuthorSnapshot> conversationPeople(
  ThreadState state, {
  required String? viewerUserId,
}) {
  final focal = state.focal;
  if (focal == null) return const [];
  final seen = {focal.post.author.userId, ?viewerUserId, ''};
  return [
    for (final view in [
      ?state.root,
      ?state.parent,
      for (final reply in state.visibleReplies) ...[
        reply,
        ...state.visibleSubRepliesFor(reply.post.postId),
      ],
    ])
      if (!isUnavailableUserId(view.post.author.userId) &&
          seen.add(view.post.author.userId))
        view.post.author,
  ];
}

/// The desktop side column's "Also in this conversation" beside a post: its
/// people with Follow. The page lends it to the column over its own [cubit],
/// so the thread is not asked for twice; the follow states are one call for
/// the people shown. Draws nothing without anyone else, or when that call
/// fails (a secondary box has no error state).
class ConversationPeopleCard extends StatefulWidget {
  const ConversationPeopleCard({
    super.key,
    required this.cubit,
    required this.graphRepository,
    required this.viewerUserId,
  });

  final ThreadCubit cubit;
  final GraphRepository graphRepository;
  final String? viewerUserId;

  @override
  State<ConversationPeopleCard> createState() => _ConversationPeopleCardState();
}

class _ConversationPeopleCardState extends State<ConversationPeopleCard> {
  bool _expanded = false;

  /// What was asked for already, and the answers so far.
  final _asked = <String>{};
  final _relationships = <String, graph.Relationship>{};

  Future<void> _load(List<String> ids) async {
    try {
      final answer = await widget.graphRepository.relationshipsFor(ids);
      if (mounted) setState(() => _relationships.addAll(answer));
    } on Object {
      // Those rows stay out.
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<ThreadCubit, ThreadState>(
    bloc: widget.cubit,
    builder: (context, state) {
      final people = conversationPeople(
        state,
        viewerUserId: widget.viewerUserId,
      );
      final wanted = people
          .take(_expanded ? kConversationPeopleMax : kConversationPeopleRows)
          .toList();
      final missing = [
        for (final p in wanted)
          if (_asked.add(p.userId)) p.userId,
      ];
      if (missing.isNotEmpty) unawaited(_load(missing));
      final shown = [
        for (final p in wanted)
          if (_relationships.containsKey(p.userId)) p,
      ];
      if (shown.isEmpty) return const SizedBox.shrink();
      final more = !_expanded && people.length > kConversationPeopleRows;
      return ContextPaneCard(
        key: const ValueKey('conversation-people'),
        title: 'Also in this conversation',
        actionLabel: more ? 'Show more' : null,
        onAction: more ? () => setState(() => _expanded = true) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final person in shown)
              UserListRow(
                key: ValueKey('conversation-${person.userId}'),
                item: graph.UserListItem(
                  user: person,
                  relationship: _relationships[person.userId],
                ),
                homeSuggestion: true,
                showDivider: false,
                onProfileTap: () =>
                    context.push(AppRouter.profileByIdPath(person.userId)),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      );
    },
  );
}
