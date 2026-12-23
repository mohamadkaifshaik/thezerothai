import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/people_source.dart';
import '../groups_feature_flag.dart';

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

/// A [PickPeople] over [source] (the people the caller follows): a full-screen
/// list with a filter and checkboxes.
PickPeople peoplePickerOver(PeopleSource source) =>
    (context, {exclude = const {}, max = 31}) =>
        Navigator.of(context).push<List<String>>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) =>
                GroupMemberPicker(source: source, exclude: exclude, max: max),
          ),
        );

/// Picks up to [max] people from [source], leaving out [exclude].
class GroupMemberPicker extends StatefulWidget {
  const GroupMemberPicker({
    super.key,
    required this.source,
    this.exclude = const {},
    required this.max,
    this.title = 'Add people',
    this.doneLabel = 'Add',
  });

  final PeopleSource source;
  final Set<String> exclude;
  final int max;
  final String title;
  final String doneLabel;

  @override
  State<GroupMemberPicker> createState() => _GroupMemberPickerState();
}

class _GroupMemberPickerState extends State<GroupMemberPicker> {
  final List<graph.UserListItem> _people = [];
  final Map<String, graph.UserListItem> _picked = {};
  String _filter = '';
  String _token = '';
  bool _loading = true;
  bool _more = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    if (!_more) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.source.page(pageSize: 50, pageToken: _token);
      if (!mounted) return;
      setState(() {
        _people.addAll(
          page.items.where((p) => !widget.exclude.contains(p.user.userId)),
        );
        _token = page.nextPageToken;
        _more = page.hasMore;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Couldn\'t load people. Try again.';
      });
    }
  }

  bool _matches(graph.UserListItem p) {
    if (_filter.isEmpty) return true;
    final f = _filter.toLowerCase();
    return p.user.displayName.toLowerCase().contains(f) ||
        p.user.handle.toLowerCase().contains(f);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _people.where(_matches).toList();
    return Scaffold(
      appBar: AppPageBar.close(
        title: widget.title,
        onBack: () => Navigator.pop(context),
        actions: [
          AppPillButton(
            label:
                '${widget.doneLabel}${_picked.isEmpty ? '' : ' (${_picked.length})'}',
            variant: AppButtonVariant.text,
            onPressed: _picked.isEmpty
                ? null
                : () => Navigator.pop(context, _picked.keys.toList()),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: AppSearchBox(
              hint: 'Search people you follow',
              onChanged: (v) => setState(() => _filter = v.trim()),
            ),
          ),
          if (_picked.length >= widget.max)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'A group can have up to ${widget.max + 1} people.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  const SizedBox(height: 8),
                  AppPillButton(
                    label: 'Try again',
                    variant: AppButtonVariant.text,
                    onPressed: _loading ? null : () => unawaited(_loadMore()),
                  ),
                ],
              ),
            ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 300 && !_loading && _more) {
                  unawaited(_loadMore());
                }
                return false;
              },
              child: ListView.builder(
                itemCount: shown.length + (_loading ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i >= shown.length) {
                    return const AppLoadMoreFooter.loading();
                  }
                  final p = shown[i];
                  final id = p.user.userId;
                  final picked = _picked.containsKey(id);
                  return CheckboxListTile(
                    key: ValueKey(id),
                    value: picked,
                    onChanged: !picked && _picked.length >= widget.max
                        ? null
                        : (v) => setState(
                            () => v == true
                                ? _picked[id] = p
                                : _picked.remove(id),
                          ),
                    secondary: AppAvatar(
                      url: p.user.avatarUrl,
                      name: p.user.displayName.isEmpty
                          ? p.user.handle
                          : p.user.displayName,
                      radius: 20,
                    ),
                    title: Text(
                      p.user.displayName.isEmpty
                          ? '@${p.user.handle}'
                          : p.user.displayName,
                    ),
                    subtitle: p.user.handle.isEmpty
                        ? null
                        : Text('@${p.user.handle}'),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
