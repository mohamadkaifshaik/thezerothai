import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/session/user_ids.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../graph/presentation/widgets/user_list_row.dart';
import '../bloc/community_detail_cubit.dart';
import '../bloc/community_detail_state.dart';
import 'community_about.dart';

/// The desktop Community mock's side boxes: Rules and Moderators, built from
/// the one `GetCommunity` the page already made (no call of its own). Lent
/// to the shell's side column by `CommunityScreen`, so it takes the page's
/// [detail] cubit by closure.
class CommunitySideBoxes extends StatelessWidget {
  const CommunitySideBoxes({super.key, required this.detail});

  final CommunityDetailCubit detail;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CommunityDetailCubit, CommunityDetailState>(
      bloc: detail,
      builder: (context, state) {
        if (state.status != CommunityDetailStatus.ready ||
            state.community == null) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CommunityRulesBox(rules: state.rules),
            CommunityStaffBox(owner: state.owner, moderators: state.moderators),
          ],
        );
      },
    );
  }
}

/// The rules of a community, beside a page about it.
class CommunityRulesBox extends StatelessWidget {
  const CommunityRulesBox({super.key, required this.rules});

  final List<pb.CommunityRule> rules;

  @override
  Widget build(BuildContext context) => ContextPaneCard(
    title: 'Rules',
    rows: CommunityRuleRow.gap,
    child: rules.isEmpty
        ? const CommunityNoRules()
        : Column(
            children: [
              for (final (i, rule) in rules.indexed)
                CommunityRuleRow(
                  key: ValueKey('side-rule-$i'),
                  number: i + 1,
                  title: rule.title,
                  text: rule.text,
                ),
            ],
          ),
  );
}

/// Who runs a community, beside a page about it: the owner, then the
/// moderators. Nothing when nobody is known.
class CommunityStaffBox extends StatelessWidget {
  const CommunityStaffBox({
    super.key,
    required this.owner,
    required this.moderators,
  });

  final graph.UserListItem? owner;
  final List<graph.UserListItem> moderators;

  @override
  Widget build(BuildContext context) {
    final people = communityStaff(owner, moderators);
    if (people.isEmpty) return const SizedBox.shrink();
    return ContextPaneCard(
      rows: 0,
      title: 'Moderators',
      child: Column(
        children: [
          for (final (i, person) in people.indexed)
            UserListRow(
              key: userRowKey(person.user.userId, i, prefix: 'side-mod-'),
              item: person,
              showDivider: false,
              beside: true,
              trailing: CommunityStaffBadge(
                userId: person.user.userId,
                owner: person.user.userId == owner?.user.userId,
              ),
            ),
        ],
      ),
    );
  }
}
