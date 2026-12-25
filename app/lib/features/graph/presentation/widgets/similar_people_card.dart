import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/telemetry/analytics_event.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../data/graph_repository.dart';
import '../../domain/graph_feature_flag.dart';
import 'user_list_row.dart';
import 'who_to_follow_card.dart';

/// Beside a profile: the people its followers also follow. Where there are
/// none to name, the viewer's own suggestions, as on other pages.
class SimilarPeopleCard extends StatefulWidget {
  const SimilarPeopleCard({super.key, required this.userId});

  final String userId;

  @override
  State<SimilarPeopleCard> createState() => _SimilarPeopleCardState();
}

class _SimilarPeopleCardState extends State<SimilarPeopleCard> {
  /// Null while they are read: the card then draws nothing.
  List<graph.UserListItem>? _people;
  bool _all = false;

  @override
  void initState() {
    super.initState();
    if (featureEnabledSnapshot(context, kFeatureGraph) &&
        featureEnabledSnapshot(context, kFeatureFollowSuggestions)) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    List<graph.UserListItem> people;
    try {
      people = await context.read<GraphRepository>().listSimilar(widget.userId);
    } on AppException {
      people = const [];
    }
    if (mounted) setState(() => _people = people);
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    if (people == null) return const SizedBox.shrink();
    if (people.isEmpty) return const WhoToFollowCard();
    // Beside a page of 600 there is room for two, on a tablet for one.
    final few = MediaQuery.sizeOf(context).width < AppBreakpoints.desktop
        ? 1
        : 2;
    final more = !_all && people.length > few;
    return ContextPaneCard(
      rows: 0,
      title: 'Similar people',
      actionLabel: more ? 'Show more' : null,
      onAction: more ? () => setState(() => _all = true) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          for (final person
              in more ? people.take(few) : people)
            UserListRow(
              key: ValueKey(person.user.userId),
              item: person,
              followSource: FollowSource.suggestions,
              beside: true,
              showDivider: false,
              onGone: () =>
                  setState(() => _people = [...people]..remove(person)),
              onProfileTap: () =>
                  context.push(AppRouter.profileByIdPath(person.user.userId)),
            ),
        ],
      ),
    );
  }
}
