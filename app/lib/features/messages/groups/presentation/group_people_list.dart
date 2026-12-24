import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/user/person_row.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../domain/people_source.dart';
import '../../presentation/widgets/pick_check.dart';

/// What a person is called in a picker.
String pickName(graph.UserListItem person) => person.user.displayName.isEmpty
    ? '@${person.user.handle}'
    : person.user.displayName;

/// The people of [source] with a check each, under [header] and a search:
/// the members of a new group, and the people added to one later.
class GroupPeopleList extends StatefulWidget {
  const GroupPeopleList({
    super.key,
    required this.source,
    required this.picked,
    required this.onToggle,
    required this.max,
    this.exclude = const {},
    this.header = const [],
    this.searchDebounce = const Duration(milliseconds: 300),
  });

  final PeopleSource source;

  /// The chosen people by user id.
  final Map<String, graph.UserListItem> picked;
  final ValueChanged<graph.UserListItem> onToggle;

  /// How many can be chosen.
  final int max;

  /// People who are not offered (they are in the group).
  final Set<String> exclude;
  final List<Widget> header;
  final Duration searchDebounce;

  @override
  State<GroupPeopleList> createState() => _GroupPeopleListState();
}

class _GroupPeopleListState extends State<GroupPeopleList> {
  final List<graph.UserListItem> _people = [];

  /// Who the server found for [_query]; null while the loaded rows are
  /// filtered instead.
  List<graph.UserListItem>? _found;
  Timer? _timer;
  String _query = '';
  String _token = '';
  bool _loading = true;
  bool _more = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMore());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadMore() async {
    if (!_more) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.source.page(pageSize: 50, pageToken: _token);
      if (!mounted) return;
      setState(() {
        _people.addAll(page.items);
        _token = page.nextPageToken;
        _more = page.hasMore;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _search(String text) {
    _timer?.cancel();
    final query = text.trim();
    setState(() {
      _query = query;
      _found = null;
    });
    // Everyone is loaded, or the text is too short to ask for.
    if (!_more || query.length < 2 || !widget.source.searchesRemotely) return;
    _timer = Timer(widget.searchDebounce, () async {
      try {
        final found = await widget.source.search(query);
        if (mounted && _query == query) setState(() => _found = found);
      } on Object {
        // The loaded rows, filtered, stay.
      }
    });
  }

  bool _matches(graph.UserListItem person) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase().replaceFirst(RegExp('^@'), '');
    return person.user.displayName.toLowerCase().contains(q) ||
        person.user.handle.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final p in _found ?? _people.where(_matches))
        if (!widget.exclude.contains(p.user.userId)) p,
    ];
    final full = widget.picked.length >= widget.max;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300 && !_loading && !_failed) {
          unawaited(_loadMore());
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          SliverList.list(
            children: [
              ...widget.header,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: AppSearchBox(
                  hint: 'Search people you follow',
                  onChanged: _search,
                ),
              ),
              if (full)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Text(
                    'A group can have up to ${widget.max + 1} people.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (shown.isNotEmpty) const PickHeading('People you follow'),
            ],
          ),
          SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (context, i) => _row(shown[i], full: full),
          ),
          SliverToBoxAdapter(child: _end(context, shown)),
        ],
      ),
    );
  }

  Widget _row(graph.UserListItem person, {required bool full}) {
    final user = person.user;
    final picked = widget.picked.containsKey(user.userId);
    final can = picked || !full;
    return MergeSemantics(
      key: ValueKey(user.userId),
      child: Semantics(
        checked: picked,
        enabled: can,
        child: Opacity(
          opacity: can ? 1 : 0.5,
          child: PersonRow(
            name: pickName(person),
            nameMaxLines: 2,
            avatarUrl: user.avatarUrl,
            detail: user.displayName.isEmpty ? null : '@${user.handle}',
            verified: verifiedKindOf(
              brand: user.verified,
              subscriber: user.subscriptionVerified,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            trailing: PickCheck(picked: picked),
            onTap: can ? () => widget.onToggle(person) : null,
          ),
        ),
      ),
    );
  }

  Widget _end(BuildContext context, List<graph.UserListItem> shown) {
    if (_failed) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            const Text("Couldn't load people. Try again."),
            const SizedBox(height: AppSpacing.sm),
            AppPillButton(
              label: 'Try again',
              variant: AppButtonVariant.text,
              onPressed: () => unawaited(_loadMore()),
            ),
          ],
        ),
      );
    }
    if (_loading) {
      return _people.isEmpty
          ? const UserListSkeleton(rows: 4)
          : const AppLoadMoreFooter.loading();
    }
    if (shown.isNotEmpty) return const SizedBox(height: AppSpacing.md);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Text(
        _query.isEmpty
            ? 'You can add people you follow.'
            : 'No one you follow matches',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}
