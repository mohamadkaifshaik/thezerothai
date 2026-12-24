import 'dart:async';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../search/presentation/bloc/search_suggestions_cubit.dart'
    show kSuggestionsDebounce;

import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/user/user_list_skeleton.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../onboarding/data/identity_repository.dart';
import '../data/graph_repository.dart';
import '../domain/graph_list_extra.dart';
import 'bloc/user_list_cubit.dart';
import 'bloc/common_ground_cubit.dart';
import '../../../shared/format/view_count.dart';
import 'widgets/paged_user_list.dart';

/// More people followed than this, and your own Following can be searched.
const kSearchFollowingFrom = 50;

enum GraphListTab { followers, following, mutuals }

/// `/profile/:handle/followers` and `/profile/:handle/following`: one
/// screen, two tabs, and a third, "Followers you know" (their followers the
/// viewer follows), on someone else's lists. The target's uid is normally passed via route `extra`
/// ([GraphListExtra], the caller already has it, e.g. from `ProfileHeader`);
/// if not, this screen resolves it with one `GetProfile(handle)` call and
/// titles itself with the `@handle`.
class GraphListScreen extends StatefulWidget {
  const GraphListScreen({
    super.key,
    required this.handle,
    this.userId,
    this.displayName,
    this.initialTab = GraphListTab.followers,
    this.viewerUserId,
    this.verified = false,
    this.subscriptionVerified = false,
    this.followersCount,
    this.followingCount,
  });

  /// The screen for a route's [extra]: a [GraphListExtra] gives the uid,
  /// the display name and the tick bits; anything else (a deep link or a
  /// reload carries none) resolves the uid and titles the page `@handle`
  /// with no tick.
  factory GraphListScreen.forRoute({
    Key? key,
    required String handle,
    required Object? extra,
    GraphListTab initialTab = GraphListTab.followers,
    String? viewerUserId,
  }) {
    final known = extra is GraphListExtra ? extra : null;
    return GraphListScreen(
      key: key,
      handle: handle,
      userId: known?.userId,
      displayName: known?.displayName,
      verified: known?.verified ?? false,
      subscriptionVerified: known?.subscriptionVerified ?? false,
      followersCount: known?.followersCount,
      followingCount: known?.followingCount,
      initialTab: initialTab,
      viewerUserId: viewerUserId,
    );
  }

  final String handle;
  final String? userId;

  /// The person's display name: the title, with `@handle` under it. Null
  /// (or empty) titles the page `@handle` alone.
  final String? displayName;

  /// The person's tick bits (`Profile.verified`, a brand, and
  /// `subscription_verified`, a Plus subscriber): the tick after the title.
  /// Both false (a deep link) shows none.
  final bool verified;
  final bool subscriptionVerified;

  /// The sizes of the lists, on their tabs; unknown until resolved on a deep
  /// link.
  final int? followersCount;
  final int? followingCount;
  final GraphListTab initialTab;

  /// The signed-in user: on their own list everyone in Followers follows
  /// them, so a person they do not follow back reads "Follow back".
  final String? viewerUserId;

  @override
  State<GraphListScreen> createState() => _GraphListScreenState();
}

class _GraphListScreenState extends State<GraphListScreen> {
  String? _resolvedUserId;
  late int? _followers = widget.followersCount;
  late int? _following = widget.followingCount;
  AppException? _resolveError;
  bool _resolving = true;

  @override
  void initState() {
    super.initState();
    if (widget.userId != null) {
      _resolvedUserId = widget.userId;
      _resolving = false;
    } else {
      _resolveUserId();
    }
  }

  Future<void> _resolveUserId() async {
    setState(() {
      _resolving = true;
      _resolveError = null;
    });
    try {
      final profile = await context.read<IdentityRepository>().getProfile(
        handle: widget.handle,
      );
      if (!mounted) return;
      setState(() {
        _resolvedUserId = profile.userId;
        _followers = profile.followersCount.toInt();
        _following = profile.followingCount.toInt();
        _resolving = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _resolveError = e;
        _resolving = false;
      });
    }
  }

  /// Back to where the user came from; with no history (a deep link) to
  /// the profile whose people these are.
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.profilePath(widget.handle));
    }
  }

  /// The page frame: main-column width, the back header and [body].
  Widget _frame({required Widget body, Widget? tabs}) {
    final name = widget.displayName;
    final named = name != null && name.isNotEmpty;
    final tick = verifiedKindOf(
      brand: widget.verified,
      subscriber: widget.subscriptionVerified,
    );
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind
        // it and ends with the bar's inset.
        bottom: false,
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(
                title: named ? name : '@${widget.handle}',
                subtitle: named ? '@${widget.handle}' : null,
                titleTrailing: tick == null
                    ? null
                    // Sized from the title's style (the header provides it).
                    : VerifiedBadge(kind: tick, nameStyle: const TextStyle()),
                onBack: _back,
              ),
              ?tabs,
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_resolving) {
      return _frame(body: const UserListSkeleton());
    }
    final error = _resolveError;
    if (error != null) {
      return _frame(
        body: AppErrorView(error: error, onRetry: _resolveUserId),
      );
    }

    final userId = _resolvedUserId!;
    final graphRepository = context.read<GraphRepository>();
    final ownList = widget.viewerUserId == userId;
    // Someone else's lists, with a known viewer: their followers the viewer
    // follows. Never on the viewer's own (it would be everyone they follow
    // back).
    final showMutuals = !ownList && widget.viewerUserId != null;
    final tabs = [
      _GraphTab(
        key: ValueKey('followers-$userId'),
        emptyMessage: 'No followers yet.',
        followsViewer: ownList,
        protectedMessage:
            'Only approved followers can see who follows @${widget.handle}.',
        fetchPage: ({required pageSize, required pageToken}) =>
            graphRepository.listFollowers(
              userId: userId,
              pageSize: pageSize,
              pageToken: pageToken,
            ),
      ),
      _GraphTab(
        key: ValueKey('following-$userId'),
        hosting: ownList,
        search: ownList && (_following ?? 0) > kSearchFollowingFrom
            ? graphRepository.searchFollowing
            : null,
        emptyMessage: 'Not following anyone yet.',
        protectedMessage:
            'Only approved followers can see who @${widget.handle} follows.',
        fetchPage: ({required pageSize, required pageToken}) =>
            graphRepository.listFollowing(
              userId: userId,
              pageSize: pageSize,
              pageToken: pageToken,
            ),
      ),
      if (showMutuals)
        _GraphTab(
          key: ValueKey('mutuals-$userId'),
          emptyMessage: 'Nobody you follow follows @${widget.handle} yet.',
          protectedMessage:
              'Only approved followers can see who follows @${widget.handle}.',
          fetchPage: ({required pageSize, required pageToken}) =>
              graphRepository.listMutuals(
                userId: userId,
                pageSize: pageSize,
                pageToken: pageToken,
              ),
        ),
    ];
    final initialIndex = switch (widget.initialTab) {
      GraphListTab.followers => 0,
      GraphListTab.following => 1,
      GraphListTab.mutuals => showMutuals ? 2 : 0,
    };
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initialIndex,
      child: _frame(
        tabs: _GraphTabBar(
          showMutuals: showMutuals,
          // With a third tab the numbers would not fit beside the names.
          followers: showMutuals ? null : _followers,
          following: showMutuals ? null : _following,
        ),
        body: TabBarView(children: tabs),
      ),
    );
  }
}

/// The Followers / Following switch, using the unified [AppTabBar] teal
/// sliding indicator driven by the enclosing [DefaultTabController].
class _GraphTabBar extends StatelessWidget {
  const _GraphTabBar({
    required this.showMutuals,
    required this.followers,
    required this.following,
  });

  final bool showMutuals;
  final int? followers;
  final int? following;

  static AppTab _tab(String name, int? count) => AppTab(
    label: count == null ? name : '$name, ${formatCompactCount(count)}',
  );

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return AppTabBar(
      style: AppTabBarStyle.zNotifications,
      controller: controller,
      semanticLabel: showMutuals
          ? 'Followers, following and followers you know'
          : 'Followers and following',
      selectedIndex: controller.index,
      onChanged: (index) => controller.animateTo(
        index,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : null,
      ),
      tabs: [
        _tab('Followers', followers),
        _tab('Following', following),
        if (showMutuals) const AppTab(label: 'Followers you know'),
      ],
    );
  }
}

/// One tab's list. Owns its [UserListCubit] (created on first build, so the
/// off-screen tab costs no request until it is opened, and closed on
/// dispose). Tabs stay alive so loaded pages are never refetched in-session.
class _GraphTab extends StatefulWidget {
  const _GraphTab({
    super.key,
    required this.fetchPage,
    required this.emptyMessage,
    required this.protectedMessage,
    this.followsViewer = false,
    this.hosting = false,
    this.search,
  });

  /// Finds people in this list; null shows no search box.
  final Future<GraphPage> Function(String query)? search;

  /// The viewer's own Following: a row says what the person hosts next.
  final bool hosting;

  final FetchGraphPage fetchPage;

  /// Everyone here follows the viewer: their own Followers list.
  final bool followsViewer;
  final String emptyMessage;

  /// Shown when the account is protected and the viewer is not approved
  /// (`PROTECTED_ACCOUNT`).
  final String protectedMessage;

  @override
  State<_GraphTab> createState() => _GraphTabState();
}

class _GraphTabState extends State<_GraphTab>
    with AutomaticKeepAliveClientMixin {
  late final UserListCubit _cubit = UserListCubit(fetchPage: widget.fetchPage)
    ..loadFirstPage();
  late final CommonGroundCubit _common = CommonGroundCubit(
    context.read<GraphRepository>(),
    hosting: widget.hosting,
  );

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _rest?.cancel();
    _found?.close();
    _cubit.close();
    _common.close();
    super.dispose();
  }

  /// What is searched for, and the answer; the list itself stays underneath.
  String _query = '';
  UserListCubit? _found;
  Timer? _rest;

  void _typed(String text) {
    _rest?.cancel();
    _rest = Timer(
      text.trim().isEmpty ? Duration.zero : kSuggestionsDebounce,
      () => _searchFor(text.trim()),
    );
  }

  void _searchFor(String query) {
    final search = widget.search;
    if (!mounted || search == null || query == _query) return;
    unawaited(_found?.close());
    setState(() {
      _query = query;
      _found = query.isEmpty
          ? null
          : (UserListCubit(
              fetchPage: ({required pageSize, required pageToken}) =>
                  search(query),
            )..loadFirstPage());
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final list = PagedUserList(
      cubit: _cubit,
      emptyMessage: widget.emptyMessage,
      protectedMessage: widget.protectedMessage,
      followsViewer: widget.followsViewer,
      commonGround: _common,
    );
    if (widget.search == null) return list;
    final found = _found;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: AppSearchBox(
            hint: 'Search people you follow',
            onChanged: _typed,
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: found == null ? 0 : 1,
            children: [
              list,
              if (found != null)
                PagedUserList(
                  key: ValueKey(_query),
                  cubit: found,
                  emptyIcon: Icons.search_off,
                  emptyMessage: 'Nobody you follow matches "$_query".',
                  commonGround: _common,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
