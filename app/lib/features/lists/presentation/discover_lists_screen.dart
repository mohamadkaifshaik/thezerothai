import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/lists/v1/lists.pb.dart' show ListTopic;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../search/domain/search_feature_flags.dart';
import '../../search/domain/search_query.dart';
import '../../search/presentation/widgets/search/search_directory_tabs.dart';
import '../data/lists_repository.dart';
import '../domain/list_follow_rules.dart';
import '../domain/list_look.dart';
import '../domain/lists_feature_flag.dart';
import 'bloc/list_feed_cubit.dart';
import 'bloc/list_feed_state.dart';
import 'lists_error_messages.dart';
import 'widgets/list_follow_button.dart';
import 'widgets/list_row.dart';
import 'widgets/list_row_skeleton.dart';
import 'widgets/lists_page_chrome.dart';

const _debounce = Duration(milliseconds: 300);

/// `/lists/discover`: public Lists to follow, the most followed first, of
/// every topic ("Popular") or of one. With `search_lists` a search box finds a
/// List by its name.
class DiscoverListsScreen extends StatefulWidget {
  const DiscoverListsScreen({super.key});

  @override
  State<DiscoverListsScreen> createState() => _DiscoverListsScreenState();
}

class _DiscoverListsScreenState extends State<DiscoverListsScreen> {
  late final ListsRepository _repository = context.read<ListsRepository>();
  late final ListFeedCubit _cubit = ListFeedCubit(
    repository: _repository,
    fetch: (token) => _repository.discoverLists(
      topic: _topic,
      pageSize: kListFollowsPageSize,
      pageToken: token,
    ),
  )..load();
  ListTopic _topic = ListTopic.LIST_TOPIC_UNSPECIFIED;

  /// What is searched for; empty shows the topics.
  String _query = '';
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _onQuery(String text) {
    _typing?.cancel();
    final query = text.trim();
    if (query.isEmpty) {
      setState(() => _query = '');
    } else {
      _typing = Timer(_debounce, () => setState(() => _query = query));
    }
  }

  void _choose(ListTopic topic) {
    if (topic == _topic) return;
    setState(() => _topic = topic);
    unawaited(_cubit.load());
  }

  void _back() =>
      context.canPop() ? context.pop() : context.go(AppRouter.listsPath);

  Future<void> _toggle(String listId) async {
    final error = await _cubit.toggleFollow(listId);
    if (error != null && mounted) {
      showAppSnack(context, listsErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    final searchable = isFeatureEnabled(context, kFeatureSearchLists);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(
                title: 'Discover Lists',
                onBack: _back,
                showBack: isListsPhone(context),
              ),
              if (searchable)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    0,
                  ),
                  child: AppSearchBox(
                    key: const ValueKey('discover-lists-search'),
                    hint: 'Search Lists',
                    onChanged: _onQuery,
                  ),
                ),
              if (_query.isEmpty) ...[
                _Topics(chosen: _topic, onChosen: _choose),
                Expanded(
                  child: BlocBuilder<ListFeedCubit, ListFeedState>(
                    bloc: _cubit,
                    builder: (context, state) => _body(state, viewerUserId),
                  ),
                ),
              ] else
                Expanded(
                  child: SearchListsBody(
                    key: ValueKey(_query),
                    query: SearchQuery.parse(_query).directoryQuery,
                    followsEnabled: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(ListFeedState state, String? viewer) {
    switch (state.status) {
      case ListFeedStatus.loading:
        return const ListRowSkeleton();
      case ListFeedStatus.error:
        final error = state.error;
        return Center(
          child: SingleChildScrollView(
            child: error is FeatureDisabledException
                ? const AppEmptyView(
                    icon: Icons.explore_outlined,
                    title: "Discover isn't available right now",
                    subtitle: 'Please try again in a little while.',
                  )
                : AppErrorView(
                    error: error ?? const UnknownApiException('Failed to load'),
                    onRetry: _cubit.load,
                  ),
          ),
        );
      case ListFeedStatus.ready:
        final lists = state.lists;
        final more = state.hasMore || state.loadMoreFailed;
        if (lists.isEmpty && !more) {
          final all = _topic == ListTopic.LIST_TOPIC_UNSPECIFIED;
          return Center(
            child: SingleChildScrollView(
              child: AppEmptyView(
                icon: Icons.explore_outlined,
                title: all
                    ? 'No Lists to discover yet'
                    : 'No Lists about ${listTopicLabel(_topic)} yet',
                subtitle: all
                    ? 'Public Lists that people follow will show up here.'
                    : 'Make one of your own public and give it this topic.',
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _cubit.load,
          child: ScrollPrefetchListener(
            enabled:
                state.hasMore && !state.loadingMore && !state.loadMoreFailed,
            onPrefetch: _cubit.loadMore,
            child: CustomScrollView(
              slivers: [
                SliverList.builder(
                  itemCount: lists.length + (more ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i >= lists.length) return _tail(state);
                    final list = lists[i];
                    return ListRow(
                      key: ValueKey(list.listId),
                      list: list,
                      among: ListRowAmong.everyones,
                      followers: true,
                      onTap: () =>
                          context.push(AppRouter.listPath(list.listId)),
                      action: canFollowList(list, viewer)
                          ? ListFollowButton(
                              listName: list.name,
                              following: list.followedByViewer,
                              busy: state.busyIds.contains(list.listId),
                              onToggle: () => _toggle(list.listId),
                            )
                          : null,
                    );
                  },
                ),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        );
    }
  }

  /// The end of the page: a spinner that asks for the next page when it is
  /// built, or Retry after a failed one.
  Widget _tail(ListFeedState state) {
    if (state.loadMoreFailed) {
      return Center(
        child: AppPillButton(
          label: "Couldn't load more. Retry",
          variant: AppButtonVariant.text,
          onPressed: _cubit.loadMore,
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.loadMore();
    });
    return const AppLoadMoreFooter.loading();
  }
}

/// "Popular" and the topics, one of them chosen, in a row that scrolls.
class _Topics extends StatelessWidget {
  const _Topics({required this.chosen, required this.onChosen});

  final ListTopic chosen;
  final ValueChanged<ListTopic> onChosen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        for (final topic in [ListTopic.LIST_TOPIC_UNSPECIFIED, ...kListTopics])
          ChoiceChip(
            label: Text(
              topic == ListTopic.LIST_TOPIC_UNSPECIFIED
                  ? 'Popular'
                  : listTopicLabel(topic),
            ),
            selected: topic == chosen,
            onSelected: (_) => onChosen(topic),
          ),
      ],
    ),
  );
}
