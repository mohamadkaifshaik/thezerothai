import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/feature_flags/ui_shell_feature_flag.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../messages/presentation/report_conversation.dart'
    show thankForReport;
import '../../moderation/domain/reports_feature_flag.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../graph/data/graph_repository.dart'
    show GraphRepository, relationshipChangesOf;
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/data/posts_repository.dart';
import '../../timeline/data/timeline_repository.dart';
import '../../timeline/domain/feed_key.dart';
import '../../timeline/presentation/bloc/timeline_cubit.dart';
import '../../timeline/presentation/bloc/timeline_state.dart';
import '../../timeline/presentation/timeline_feed_view.dart';
import '../data/home_tabs_repository.dart';
import '../data/lists_repository.dart';
import '../domain/list_follow_rules.dart';
import '../domain/lists_feature_flag.dart';
import 'bloc/list_detail_cubit.dart';
import 'bloc/list_detail_state.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'lists_error_messages.dart';
import 'widgets/list_detail_header.dart';
import 'widgets/list_editor_sheet.dart';
import 'widgets/list_unavailable_view.dart';
import 'widgets/lists_page_chrome.dart';
import '../../../core/session/user_ids.dart';

/// `/lists/:id`: the List's header and its timeline.
///
/// - The timeline is the shared [TimelineFeedView] over a
///   `TimelineCubit(FeedKey.list(id))`: cache first, `since_token` refreshes,
///   the "new posts" pill, gaps, `removed_ids`. Short pages that still carry a
///   token are followed (`fillViewport`). Refreshes are throttled to one per
///   minute by the cubit; there is no polling.
/// - The header comes from the timeline's answer (it carries the List's
///   header), with one `GetList` only when none is known.
/// - NOT_FOUND from either RPC replaces the screen with "This List is
///   unavailable" (and Unpin when pinned); one text for every cause.
/// - With `list_follows` the hero shows the follower count and, on someone
///   else's public List, Follow / Following (one FollowList / UnfollowList).
/// - Edit is the owner's; Pin / Unpin is saved with one `SetHomeTabs`.
/// - The navy header scrolls with the feed: on phones it is the feed's first
///   sliver (Back and the menu ride on it); wide layouts put their top bar
///   and the header card there.
/// - The header's facepile shows up to three of the most recently added
///   members (one `ListListMembers` page of three, silent on failure).
class ListDetailScreen extends StatefulWidget {
  const ListDetailScreen({super.key, required this.listId});

  final String listId;

  @override
  State<ListDetailScreen> createState() => _ListDetailScreenState();
}

class _ListDetailScreenState extends State<ListDetailScreen> {
  late final ListsRepository _lists = context.read<ListsRepository>();
  late final ListDetailCubit _detail = ListDetailCubit(
    listId: widget.listId,
    lists: _lists,
    tabs: context.read<HomeTabsRepository>(),
  );
  late final TimelineCubit _timeline = _createTimeline();

  TimelineCubit _createTimeline() {
    GraphRepository? graph;
    try {
      graph = context.read<GraphRepository>();
    } on ProviderNotFoundException {
      graph = null;
    }
    EngagementCubit? engagement;
    try {
      engagement = context.read<EngagementCubit>();
    } on ProviderNotFoundException {
      engagement = null;
    }
    return TimelineCubit(
      feed: FeedKey.list(widget.listId),
      timeline: context.read<TimelineRepository>(),
      posts: context.read<PostsRepository>(),
      viewerUserId: context.read<OnboardingBloc>().state.myUserId,
      engagement: engagement,
      relationshipChanges: graph == null ? null : relationshipChangesOf(graph),
    );
  }

  @override
  void initState() {
    super.initState();
    // `load` returns after its refresh, which brings the header; only when it
    // did not, make the one `GetList`.
    _timeline
        .load()
        .then((_) => _detail.ensureHeader())
        .then((_) => _detail.loadRecentMembers());
  }

  @override
  void dispose() {
    _timeline.close();
    _detail.close();
    super.dispose();
  }

  void _openMembers() => context.push(AppRouter.listMembersPath(widget.listId));

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.listsPath);
    }
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _togglePin() async {
    final error = await _detail.togglePin();
    if (error != null && mounted) _say(listsErrorMessage(error));
  }

  Future<void> _toggleFollow() async {
    final error = await _detail.toggleFollow();
    if (error != null && mounted) _say(listsErrorMessage(error));
  }

  Future<void> _edit() async {
    final header = _detail.state.header;
    if (header == null) return;
    final outcome = await showListEditor(
      context,
      repository: _lists,
      existing: header,
    );
    if (outcome?.deletedId != null && mounted) _back();
  }

  /// The shared report sheet with the List target. NOT_FOUND (a List
  /// the viewer cannot see), the reports quota and VALIDATION `target_id`
  /// (own List) are mapped inside the sheet (`reportErrorMessage`).
  Future<void> _report() async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await showReportSheet(
      context,
      targetType: ReportTargetType.REPORT_TARGET_TYPE_LIST,
      targetId: widget.listId,
      subject: 'this List',
    );
    thankForReport(messenger, outcome);
  }

  @override
  Widget build(BuildContext context) {
    final canReport =
        isFeatureEnabled(context, kFeatureReports) &&
        isFeatureEnabled(context, kFeatureLists);
    final followsOn = isFeatureEnabled(context, kFeatureListFollows);
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    _timeline.viewerUserId = viewerUserId;
    return MultiBlocProvider(
      providers: [
        BlocProvider<TimelineCubit>.value(value: _timeline),
        BlocProvider<ListDetailCubit>.value(value: _detail),
      ],
      child: MultiBlocListener(
        listeners: [
          BlocListener<TimelineCubit, TimelineState>(
            listenWhen: (before, after) =>
                after.unavailable && !before.unavailable,
            listener: (context, _) => _detail.markUnavailable(),
          ),
        ],
        child: Scaffold(
          backgroundColor:
              isListsPhone(context) &&
                  Theme.of(context).brightness == Brightness.light
              ? AppPalette.pearl
              : null,
          body: SafeArea(
            bottom: false,
            child: BlocBuilder<ListDetailCubit, ListDetailState>(
              builder: (context, state) {
                if (state.status == ListDetailStatus.unavailable) {
                  return AppMainColumn(
                    child: Column(
                      children: [
                        AppBackHeader(title: 'List', onBack: _back),
                        Expanded(
                          child: Center(
                            child: SingleChildScrollView(
                              child: ListUnavailableView(
                                onUnpin: state.pinned ? _togglePin : null,
                                busy: state.pinBusy,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                final header = state.header;
                final isOwner =
                    header != null &&
                    viewerUserId != null &&
                    header.owner.userId == viewerUserId;
                // Not the owner's own List (the server answers VALIDATION);
                // without a known viewer the entry stays hidden.
                final showReport =
                    canReport &&
                    header != null &&
                    viewerUserId != null &&
                    !isOwner;
                final canFollow =
                    followsOn &&
                    header != null &&
                    canFollowList(header, viewerUserId);
                final phone = isListsPhone(context);
                final menu = showReport || (phone && header != null)
                    ? PopupMenuButton<VoidCallback>(
                        tooltip: 'More options',
                        icon: phone
                            ? const DzIcon(
                                DzIcons.more,
                                size: 20,
                                color: AppPalette.white,
                              )
                            : const Icon(Icons.more_horiz),
                        style: phone ? kListHeroIconStyle : null,
                        onSelected: (action) => action(),
                        itemBuilder: (context) => [
                          if (isOwner)
                            PopupMenuItem(
                              value: _edit,
                              child: const AppMenuItemRow(
                                icon: Icons.edit_outlined,
                                label: 'Edit List',
                              ),
                            ),
                          if (showReport)
                            PopupMenuItem(
                              value: _report,
                              child: const AppMenuItemRow(
                                icon: Icons.flag_outlined,
                                label: 'Report List',
                              ),
                            ),
                          if (phone)
                            PopupMenuItem(
                              value: _togglePin,
                              enabled:
                                  !state.pinBusy &&
                                  (state.pinned ||
                                      (!state.pinFull &&
                                          !state.pinWriteUnavailable)),
                              child: AppMenuItemRow(
                                icon: state.pinned
                                    ? Icons.push_pin
                                    : Icons.push_pin_outlined,
                                label: state.pinned
                                    ? 'Unpin from Home'
                                    : 'Pin to Home',
                              ),
                            ),
                        ],
                      )
                    : null;
                final hero = ListDetailHeader(
                  state: state,
                  isOwner: isOwner,
                  onMembers: _openMembers,
                  onOwner: () =>
                      context.push(AppRouter.profilePath(header!.owner.handle)),
                  onTogglePin: _togglePin,
                  onEdit: _edit,
                  onRetry: _detail.ensureHeader,
                  onBack: phone ? _back : null,
                  menu: phone ? menu : null,
                  showFollows: followsOn,
                  canFollow: canFollow,
                  onToggleFollow: _toggleFollow,
                );
                return TimelineFeedView(
                  viewerUserId: viewerUserId,
                  emptyTitle: 'No posts yet',
                  emptySubtitle:
                      'Posts from people on this List will show up here.',
                  fillViewport: true,
                  showPending: false,
                  homeReferenceStyle: isFeatureEnabled(
                    context,
                    kFeatureUiShell,
                  ),
                  // Below the top row (Back and the menu on the phone hero,
                  // the bar on wide layouts).
                  newPostsPillTop: AppSize.headerRow + AppSpacing.sm,
                  headerSlivers: [
                    if (!phone)
                      SliverToBoxAdapter(
                        child: AppBackHeader(
                          title: 'List',
                          titleContent: const ListsHeaderTitle(title: 'List'),
                          onBack: _back,
                          actions: [?menu],
                        ),
                      ),
                    SliverToBoxAdapter(child: hero),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
