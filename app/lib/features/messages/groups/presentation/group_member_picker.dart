import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/people_source.dart';
import '../../presentation/message_dialog.dart';
import '../domain/groups_feature_flag.dart';
import 'group_people_list.dart';

/// The most people in a group this person makes or grows, themself included.
int groupMembersLimit(BuildContext context) =>
    context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kFeatureGroupsLarge,
        ) ??
        false
    ? kMaxLargeGroupMembers
    : kMaxGroupMembers;

/// Opens a people picker; answers the picked user ids (null when cancelled).
typedef PickPeople = Future<List<String>?> Function(
  BuildContext context, {
  Set<String> exclude,
  int max,
});

/// A [PickPeople] over [source] (the people the caller follows).
PickPeople peoplePickerOver(PeopleSource source) =>
    (context, {exclude = const {}, max = kMaxGroupMembers - 1}) =>
        Navigator.of(context, rootNavigator: true).push<List<String>>(
          messageDialogRoute(
            context,
            builder: (_) =>
                GroupMemberPicker(source: source, exclude: exclude, max: max),
          ),
        );

/// Picks up to [max] people from [source] for a group that exists, leaving out
/// [exclude].
class GroupMemberPicker extends StatefulWidget {
  const GroupMemberPicker({
    super.key,
    required this.source,
    this.exclude = const {},
    required this.max,
  });

  final PeopleSource source;
  final Set<String> exclude;
  final int max;

  @override
  State<GroupMemberPicker> createState() => _GroupMemberPickerState();
}

class _GroupMemberPickerState extends State<GroupMemberPicker> {
  final Map<String, graph.UserListItem> _picked = {};

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppPageBar.close(
      title: 'Add people',
      onBack: () => Navigator.pop(context),
      actions: [
        AppPillButton(
          label: _picked.isEmpty ? 'Add' : 'Add (${_picked.length})',
          compact: true,
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.pop(context, _picked.keys.toList()),
        ),
      ],
    ),
    body: GroupPeopleList(
      source: widget.source,
      exclude: widget.exclude,
      picked: _picked,
      max: widget.max,
      onToggle: (p) => setState(() => togglePick(_picked, p)),
    ),
  );
}

/// Puts [person] in [picked], or takes them out.
void togglePick(
  Map<String, graph.UserListItem> picked,
  graph.UserListItem person,
) {
  final id = person.user.userId;
  if (picked.remove(id) == null) picked[id] = person;
}
