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
import 'widgets/paged_user_list.dart';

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
  final GraphListTab initialTab;

  /// The signed-in user: on their own list everyone in Followers follows
  /// them, so a person they do not follow back reads "Follow back".
  final String? viewerUserId;

  @override
  State<GraphListScreen> createState() => _GraphListScreenState();
}

class _GraphListScreenState extends State<GraphListScreen> {
  String? _resolvedUserId;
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
        tabs: _GraphTabBar(showMutuals: showMutuals),
        body: TabBarView(children: tabs),
      ),
    );
  }
}

/// The Followers / Following switch, using the unified [AppTabBar] teal
/// sliding indicator driven by the enclosing [DefaultTabController].
class _GraphTabBar extends StatelessWidget {
  const _GraphTabBar({this.showMutuals = false});

  final bool showMutuals;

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
        const AppTab(label: 'Followers'),
        const AppTab(label: 'Following'),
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
  });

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

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PagedUserList(
      cubit: _cubit,
      emptyMessage: widget.emptyMessage,
      protectedMessage: widget.protectedMessage,
      followsViewer: widget.followsViewer,
    );
  }
}
