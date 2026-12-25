import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/share/share_links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_side_column.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_page_cover.dart';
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
import '../domain/list_look.dart';
import '../domain/lists_feature_flag.dart';
import 'bloc/list_detail_cubit.dart';
import 'bloc/list_detail_state.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'lists_error_messages.dart';
import 'widgets/add_people_dialog.dart';
import 'widgets/list_detail_header.dart';
import 'widgets/list_editor_sheet.dart';
import 'widgets/list_side_boxes.dart';
import 'widgets/list_unavailable_view.dart';
import '../../../core/session/user_ids.dart';
import '../../../shared/widgets/primitives/buttons/app_more_button.dart';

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
/// - With `list_follows` the header shows the follower count and, on someone
///   else's public List, Follow / Following (one FollowList / UnfollowList).
/// - Edit is the owner's; Pin / Unpin is saved with one `SetHomeTabs`.
/// - The faces are up to four of the newest people (one `ListListMembers`,
///   silent on failure). A List with nobody on it offers its owner Add people.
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

  final _side = ShellSideColumnLease();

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
    _side.dispose();
    _timeline.close();
    _detail.close();
    super.dispose();
  }

  Future<void> _openMembers() async {
    await context.push(AppRouter.listMembersPath(widget.listId));
    if (mounted) unawaited(_detail.loadRecentMembers());
  }

  Future<void> _addPeople() async {
    var added = false;
    await showAddPeople(
      context,
      listId: widget.listId,
      onList: {for (final p in _detail.state.recentMembers) p.user.userId},
      onAdded: (_) => added = true,
    );
    if (added && mounted) _peopleChanged();
  }

  /// Someone was added: their face and their posts.
  void _peopleChanged() {
    unawaited(_detail.loadRecentMembers());
    unawaited(_timeline.refresh());
  }

  /// "Share List": the link `<origin>/lists/<id>` and nothing else.
  void _share(BuildContext anchor) {
    final links = ShareLinksScope.maybeOf(context);
    if (links == null) return;
    unawaited(
      showPostShareMenu(
        context,
        url: links.listUrl(widget.listId),
        nativeShare: links.nativeShare,
        anchor: targetRectOf(anchor),
        title: 'Share list',
      ),
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.listsPath);
    }
  }

  Future<void> _togglePin() async {
    final error = await _detail.togglePin();
    if (error != null && mounted) {
      showAppSnack(context, listsErrorMessage(error));
    }
  }

  Future<void> _toggleFollow() async {
    final error = await _detail.toggleFollow();
    if (error != null && mounted) {
      showAppSnack(context, listsErrorMessage(error));
    }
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
      subject: 'this list',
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
    final suggestionsOn = isFeatureEnabled(context, kFeatureListSuggestions);
    _side.set(
      context,
      active: true,
      builder: (_) => BlocBuilder<ListDetailCubit, ListDetailState>(
        bloc: _detail,
        buildWhen: (a, b) => a.header?.owner.userId != b.header?.owner.userId,
        builder: (_, state) => ListSideBoxes(
          detail: _detail,
          suggestions:
              suggestionsOn &&
              viewerUserId != null &&
              state.header?.owner.userId == viewerUserId,
          onAdded: (_) => _peopleChanged(),
        ),
      ),
    );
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
          // The drawing runs behind the status bar.
          body: SafeArea(
            top: false,
            bottom: false,
            child: BlocBuilder<ListDetailCubit, ListDetailState>(
              builder: (context, state) {
                if (state.status == ListDetailStatus.unavailable) {
                  return SafeArea(
                    bottom: false,
                    child: AppMainColumn(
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
                final menu = showReport
                    ? AppMoreButton(
                        onCover: true,
                        tooltip: 'More options',
                        onSelected: (_) => unawaited(_report()),
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'report',
                            child: AppMenuItemRow(
                              icon: DzIcons.flag,
                              label: 'Report list',
                            ),
                          ),
                        ],
                      )
                    : null;
                final scene = header == null
                    ? sceneOf(widget.listId)
                    : listScene(header);
                final nobody = header != null && header.memberCount == 0;
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: sceneIsDark(scene)
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark,
                  child: TimelineFeedView(
                    viewerUserId: viewerUserId,
                    emptyTitle: nobody
                        ? 'No one is on this list yet'
                        : 'No posts yet',
                    emptySubtitle: nobody
                        ? isOwner
                              ? 'Add people and their posts show up here.'
                              : 'Posts show up here once someone is added.'
                        : 'Posts from people on this list will show up here.',
                    emptyAction: nobody && isOwner
                        ? AppPillButton(
                            label: 'Add people',
                            icon: DzIcons.personAdd,
                            onPressed: () => unawaited(_addPeople()),
                          )
                        : null,
                    fillViewport: true,
                    showPending: false,
                    // Below the buttons on the drawing.
                    newPostsPillTop:
                        AppPageCover.buttonsEnd(context) + AppSpacing.sm,
                    headerSlivers: [
                      SliverToBoxAdapter(
                        child: ListDetailHeader(
                          listId: widget.listId,
                          state: state,
                          isOwner: isOwner,
                          onBack: _back,
                          onShare: _share,
                          onMembers: () => unawaited(_openMembers()),
                          onOwner: () => context.push(
                            AppRouter.profilePath(header!.owner.handle),
                          ),
                          onTogglePin: _togglePin,
                          onEdit: _edit,
                          onRetry: _detail.ensureHeader,
                          menu: menu,
                          showFollows: followsOn,
                          canFollow: canFollow,
                          onToggleFollow: _toggleFollow,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
