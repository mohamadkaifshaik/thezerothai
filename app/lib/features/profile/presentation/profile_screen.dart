import 'dart:async';

import '../../timeline/presentation/widgets/new_posts_pill.dart';
import '../../../shared/widgets/post/card/post_list_skeleton.dart';
import 'widgets/profile_skeleton.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/profile_url_sync.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/widgets/shell/context_pane_slots.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/presentation/bloc/past_plans_cubit.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'widgets/profile_plans.dart';
import '../../graph/presentation/widgets/similar_people_card.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../../shared/format/error_message_mapper.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../core/router/compose_gate.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/widgets/post/menus/post_pin_control.dart';
import '../../graph/data/graph_repository.dart';
import '../../lists/domain/lists_feature_flag.dart';
import '../../messages/domain/messaging_feature_flag.dart';
import '../../messages/presentation/open_conversation.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../onboarding/presentation/bloc/onboarding_state.dart';
import '../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../posts/data/posts_repository.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../timeline/data/timeline_repository.dart';
import '../../timeline/domain/feed_key.dart';
import '../../timeline/domain/profile_tabs_feature_flag.dart';
import '../../timeline/presentation/bloc/timeline_cubit.dart';
import '../../timeline/presentation/bloc/timeline_state.dart';
import '../../timeline/presentation/timeline_feed_view.dart';
import '../../moderation/domain/reports_feature_flag.dart';
import '../domain/profile_edit_feature_flag.dart';
import 'bloc/pinned_post_cubit.dart';
import 'bloc/pinned_post_state.dart';
import 'bloc/post_pin_cubit.dart';
import 'bloc/profile_cubit.dart';
import 'bloc/profile_state.dart';
import 'bloc/user_summary_cubit.dart';
import 'widgets/pinned_post_section.dart';
import 'widgets/profile_header.dart';
import 'widgets/profile_media_grid.dart';
import 'widgets/profile_media_strip.dart';
import '../../../shared/widgets/post/gates/protected_posts_view.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../core/session/user_ids.dart';
import '../../timeline/presentation/widgets/feed_end_marker.dart';

part 'profile_scroll_scaffold.dart';
part 'profile_tabs_body.dart';

/// `GetProfile(handle | user_id)` + (when the graph flag is on) the viewer's
/// relationship, rendered as [ProfileHeader], then (posts flag on) the Posts
/// tab (the posts plan owns the body below the header).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    this.handle,
    this.userId,
    this.tab,
    this.urlSync = const ProfileUrlSync(),
  }) : assert(
         (handle == null) != (userId == null),
         'ProfileScreen takes exactly one of handle or userId',
       );

  /// Swaps the uid in the web address bar for the handle (injectable).
  final ProfileUrlSync urlSync;

  /// Opens the profile by `@handle` (typed links, own profile tab).
  final String? handle;

  /// Opens the profile by id (post cards, mentions): immune to handle
  /// changes, since ChangeHandle releases old handles (to others after a
  /// 14-day hold).
  final String? userId;

  /// The tab to open on ([kProfileRepostsTab]); null for the first.
  final String? tab;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ProfileCubit>(
      key: ValueKey('profile-cubit-${userId ?? handle}'),
      create: (context) {
        final summaries = maybeReadUserSummaryCubit(context);
        return ProfileCubit(
          identityRepository: context.read<IdentityRepository>(),
          graphRepository: context.read<GraphRepository>(),
          beaconsRepository: featureEnabledSnapshot(context, kFeatureBeacons)
              ? context.read<BeaconsRepository>()
              : null,
          handle: handle,
          userId: userId,
          graphEnabled: graphEnabledSnapshot(context),
          ownUserId: context.read<OnboardingBloc>().state.myUserId,
          onProfileLoaded: summaries?.putProfile,
        )..load();
      },
      child: _ProfileView(
        requestedUserId: userId,
        tab: tab,
        urlSync: urlSync,
        location: handle != null
            ? AppRouter.profilePath(handle!)
            : AppRouter.profileByIdPath(userId!),
      ),
    );
  }
}

class _ProfileView extends StatefulWidget {
  const _ProfileView({
    required this.location,
    required this.urlSync,
    this.requestedUserId,
    this.tab,
  });

  final String? requestedUserId;
  final String? tab;
  final ProfileUrlSync urlSync;

  /// This page's route: the context pane's sections are lent under it.
  final String location;

  @override
  State<_ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<_ProfileView> {
  /// The one scroll position of the header (the outer view of the nested
  /// scroll, or the plain column): the app-bar name fades from it.
  final ScrollController _outer = ScrollController();
  final GlobalKey _bodyKey = GlobalKey();
  final GlobalKey _nameKey = GlobalKey();

  /// 0 while the header's own name is on screen, 1 once it has scrolled under
  /// the app bar. Scroll-linked (never timed), so it moves with the finger.
  final ValueNotifier<double> _nameFade = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _outer.addListener(_onScroll);
  }

  /// The desktop media strip until the posts below take over (T8c): its
  /// placeholder while the profile loads, nothing once it cannot show
  /// (failed, not found). The posts lend the strip itself (a later lease of
  /// the same location wins), over the page's own Media tab feed.
  final _paneLease = ContextPaneLease();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = context.read<ProfileCubit>();
    _paneLease.attach(
      context,
      widget.location,
      (context) => BlocBuilder<ProfileCubit, ProfileState>(
        bloc: profile,
        buildWhen: (a, b) => a.status != b.status,
        builder: (context, state) => switch (state.status) {
          ProfileStatus.loading ||
          ProfileStatus.ready => const ProfileMediaStripPlaceholder(),
          ProfileStatus.notFound ||
          ProfileStatus.error => const SizedBox.shrink(),
        },
      ),
    );
  }

  @override
  void dispose() {
    _paneLease.dispose();
    _outer
      ..removeListener(_onScroll)
      ..dispose();
    _nameFade.dispose();
    super.dispose();
  }

  bool _fadeScheduled = false;

  /// Where the app bar ends, from the top of the screen (set by `build`).
  double _barBottom = kToolbarHeight;

  /// The scroll position moves before the header is laid out again, so the
  /// name's place is read after the frame, once the geometry is current.
  void _onScroll() {
    if (_fadeScheduled) return;
    _fadeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fadeScheduled = false;
      if (mounted) _nameFade.value = _fadeProgress();
    });
  }

  /// How much of the app-bar name to show: 0 until the header's name starts
  /// to slip under the app bar, 1 once it is under it, linear over
  /// [kProfileNameFadeDistance] in between.
  double _fadeProgress() {
    if (!_outer.hasClients) return 0;
    final name = _nameKey.currentContext?.findRenderObject();
    final body = _bodyKey.currentContext?.findRenderObject();
    if (name is RenderBox &&
        body is RenderBox &&
        name.attached &&
        body.attached &&
        name.hasSize &&
        body.hasSize) {
      final nameBottom = name.localToGlobal(Offset(0, name.size.height)).dy;
      // The body starts at the top of the screen, behind the app bar: the
      // bar's bottom edge is the status bar plus the toolbar below it.
      final barBottom = body.localToGlobal(Offset.zero).dy + _barBottom;
      return profileNameFade(distanceUnderBar: barBottom - nameBottom);
    }
    // The name is not built (no header yet): fall back to the scroll extent.
    final position = _outer.position;
    if (position.maxScrollExtent <= 0) return 0;
    return (position.pixels / position.maxScrollExtent).clamp(0.0, 1.0);
  }

  /// The app bar over the hero: the hero starts at the very top of the screen
  /// (the mocks), so while the header's own name is on screen the bar is
  /// clear with pearl icons over the navy; as the name slips under it the bar
  /// fills with the page surface and the name fades in (one scroll-linked
  /// value). A pushed profile has its Back in the hero's top row until then.
  PreferredSizeWidget _appBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(kToolbarHeight),
      child: _appBarContent(context),
    );
  }

  Widget _appBarContent(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      buildWhen: (a, b) =>
          a.status != b.status ||
          a.profile?.handle != b.profile?.handle ||
          a.profile?.displayName != b.profile?.displayName ||
          a.profile?.postsCount != b.profile?.postsCount ||
          a.profile?.verified != b.profile?.verified ||
          a.profile?.subscriptionVerified != b.profile?.subscriptionVerified,
      builder: (context, state) {
        final heroShown = state.status == ProfileStatus.ready;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final profile = state.profile;
        final Widget title;
        if (profile == null || profile.displayName.isEmpty) {
          final handle =
              profile?.handle ?? context.read<ProfileCubit>().requestedHandle;
          title = Text(handle == null || handle.isEmpty ? '' : '@$handle');
        } else {
          final showCount = isFeatureEnabled(context, kFeaturePosts);
          final count = profile.postsCount.toInt();
          final tick = verifiedKindOf(
            brand: profile.verified,
            subscriber: profile.subscriptionVerified,
          );
          title = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The tick follows the name and fades with it. It is only
              // seen once the bar has filled with the page surface, so it
              // is never on the navy band (no `onDark`). The name
              // ellipsizes, the tick stays.
              Row(
                children: [
                  Flexible(
                    child: Text(
                      profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: AppTypeTokens.weightDisplay,
                      ),
                    ),
                  ),
                  if (tick != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    VerifiedBadge(
                      kind: tick,
                      nameStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: AppTypeTokens.weightDisplay,
                      ),
                    ),
                  ],
                ],
              ),
              if (showCount)
                Text(
                  count == 1 ? '1 post' : '$count posts',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          );
        }
        return ValueListenableBuilder<double>(
          valueListenable: _nameFade,
          builder: (context, fade, _) {
            // Reduced motion: no fade, the bar switches on at the halfway
            // point.
            final value = MediaQuery.disableAnimationsOf(context)
                ? (fade >= 0.5 ? 1.0 : 0.0)
                : fade;
            // The name is the one widget whose semantics never change with
            // the scroll: it stays the screen's title for assistive
            // technology (the route name) at any opacity, and there is no
            // second copy to read.
            final named = profile == null || profile.displayName.isEmpty
                ? title
                : Opacity(
                    key: const ValueKey('profile-appbar-name'),
                    opacity: value,
                    alwaysIncludeSemantics: true,
                    child: title,
                  );
            final bar = AppBar(
              backgroundColor: heroShown
                  ? scheme.surface.withValues(alpha: value)
                  : Colors.transparent,
              foregroundColor: scheme.onSurface,
              elevation: 0,
              // Its edge line comes with its surface, not over the drawing.
              shape: heroShown && value < 1 ? const Border() : null,
              scrolledUnderElevation: 0,
              surfaceTintColor: Colors.transparent,
              // The status-bar icons stand on the drawing while it shows.
              systemOverlayStyle: heroShown && value < 0.5
                  ? sceneIsDark(sceneOf(profile!.userId))
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark
                  : null,
              // So does Back.
              automaticallyImplyLeading: !heroShown || value > 0,
              title: named,
            );
            // Over the hero the bar has nothing to tap: let the hero's own
            // buttons take the touches.
            return IgnorePointer(ignoring: heroShown && value == 0, child: bar);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    _barBottom = topInset + kToolbarHeight;
    return MultiBlocListener(
      listeners: [
        BlocListener<ProfileCubit, ProfileState>(
          listenWhen: (a, b) => a.profile?.handle != b.profile?.handle,
          listener: _syncUrl,
        ),
        BlocListener<OnboardingBloc, OnboardingState>(
          listenWhen: (a, b) => b.profile != null && a.profile != b.profile,
          listener: (context, onboarding) {
            final updated = onboarding.profile;
            if (updated == null) return;
            final cubit = context.read<ProfileCubit>();
            if (!cubit.isClosed) cubit.profileUpdated(updated);
          },
        ),
      ],
      child: _ProfileChrome(
        topInset: topInset,
        barBottom: _barBottom,
        child: Scaffold(
          extendBodyBehindAppBar: true,
          appBar: _appBar(context),
          body: SafeArea(
            top: false,
            // The floating bar overlays the page: the scroll view runs behind it
            // and ends with the bar's inset (ShellBottomInsetSliver).
            bottom: false,
            child: SizedBox.expand(
              key: _bodyKey,
              child: BlocBuilder<ProfileCubit, ProfileState>(
                builder: (context, state) {
                  // The states without a hero start under the app bar.
                  Widget belowBar(Widget child) => Padding(
                    padding: EdgeInsets.only(top: _barBottom),
                    child: child,
                  );
                  return switch (state.status) {
                    ProfileStatus.loading => belowBar(const ProfileSkeleton()),
                    ProfileStatus.notFound => belowBar(
                      const AppErrorView(
                        error: NotFoundException("This account doesn't exist."),
                      ),
                    ),
                    ProfileStatus.error => belowBar(
                      AppErrorView(
                        error: state.error!,
                        onRetry: () => context.read<ProfileCubit>().load(),
                      ),
                    ),
                    ProfileStatus.ready => _ReadyProfile(
                      state: state,
                      outer: _outer,
                      nameKey: _nameKey,
                      location: widget.location,
                      tab: widget.tab,
                    ),
                  };
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Web: once the profile opened by id has loaded, shows its handle in the
  /// address bar (replace, no history entry). Only the top route acts.
  void _syncUrl(BuildContext context, ProfileState state) {
    final requested = widget.requestedUserId;
    final profile = state.profile;
    if (requested == null || profile == null) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    widget.urlSync.showHandle(
      requestedUserId: requested,
      loadedUserId: profile.userId,
      handle: profile.handle,
    );
  }
}

/// What the profile's chrome gives the body: the status-bar inset the hero
/// draws under and where the app bar ends (the pinned tabs stop there).
class _ProfileChrome extends InheritedWidget {
  const _ProfileChrome({
    required this.topInset,
    required this.barBottom,
    required super.child,
  });

  final double topInset;
  final double barBottom;

  static _ProfileChrome of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ProfileChrome>()!;

  @override
  bool updateShouldNotify(_ProfileChrome old) =>
      topInset != old.topInset || barBottom != old.barBottom;
}

/// Distance (dp) over which the app-bar name fades in once the header's name
/// starts to slip under the app bar.
const double kProfileNameFadeDistance = AppSpacing.lg;

/// The app-bar name's opacity from how far the header's name has moved under
/// the app bar: [distanceUnderBar] is the bar's bottom edge minus the name's
/// bottom edge (at most -[kProfileNameFadeDistance] while the name is still
/// clear of the bar, 0 when its bottom touches the bar, positive once it is
/// gone). 0 at the top of the page, 1 once the name is under the bar.
double profileNameFade({required double distanceUnderBar}) =>
    (distanceUnderBar / kProfileNameFadeDistance + 1).clamp(0.0, 1.0);

class _ReadyProfile extends StatelessWidget {
  const _ReadyProfile({
    required this.state,
    required this.outer,
    required this.nameKey,
    required this.location,
    required this.tab,
  });

  final ProfileState state;
  final ScrollController outer;
  final Key nameKey;
  final String location;
  final String? tab;

  @override
  Widget build(BuildContext context) {
    if (isFeatureEnabled(context, kFeaturePosts)) {
      return _ProfilePosts(
        state: state,
        outer: outer,
        nameKey: nameKey,
        location: location,
        tab: tab,
      );
    }
    // Posts flag off: the Phase 0 body.
    return _ScrollColumn(
      controller: outer,
      children: [
        _header(context, state, nameKey: nameKey),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(
            "This profile's posts are coming soon.",
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// Opens Edit profile; a saved edit pops with the server's profile, which the
/// header shows directly (no GetProfile re-read).
Future<void> _editProfile(BuildContext context) async {
  final cubit = context.read<ProfileCubit>();
  final saved = await context.push<identity.Profile>(AppRouter.editProfilePath);
  if (saved != null && !cubit.isClosed) cubit.profileUpdated(saved);
}

/// The header, with the non-blocking notice banner under it while there is
/// one ([ProfileState.notice]): a saved copy shown offline, a failed refresh,
/// or a relationship that did not load. Its Retry refreshes the profile.
Widget _header(
  BuildContext context,
  ProfileState state, {
  required Key nameKey,
  VoidCallback? onPlansHosted,
  VoidCallback? onReposts,
}) {
  final header = _profileHeader(
    context,
    state,
    nameKey: nameKey,
    onPlansHosted: onPlansHosted,
    onReposts: onReposts,
  );
  final notice = state.notice;
  final error = state.error;
  if (notice == null || error == null) return header;
  final cubit = context.read<ProfileCubit>();
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      header,
      AppNoticeBanner(
        key: const ValueKey('profile-notice'),
        message: profileNoticeMessage(notice, error),
        retrying: state.refreshing,
        onRetry: noticeCanRetry(error)
            ? () => unawaited(cubit.refresh())
            : null,
      ),
    ],
  );
}

/// The banner copy for [notice] caused by [error].
String profileNoticeMessage(ProfileNotice notice, AppException error) =>
    switch (notice) {
      ProfileNotice.relationshipUnavailable =>
        "Couldn't load Follow and other actions for this profile.",
      ProfileNotice.showingSaved ||
      ProfileNotice.refreshFailed => cachedFeedNoticeMessage(
        error,
        noun: 'profile',
        featureDisabledMessage: "Couldn't refresh. Showing saved profile.",
      ),
    };

ProfileHeader _profileHeader(
  BuildContext context,
  ProfileState state, {
  required Key nameKey,
  required VoidCallback? onPlansHosted,
  required VoidCallback? onReposts,
}) {
  return ProfileHeader(
    profile: state.profile!,
    isOwnProfile: state.isOwnProfile,
    graphEnabled: state.graphEnabled,
    relationship: state.relationship,
    followedBy: state.followedBy,
    plansHosted: state.hosted?.hosted,
    onPlansHosted: onPlansHosted,
    onReposts: onReposts,
    commonGround: state.commonGround,
    nameKey: nameKey,
    // From the top of the screen, under the status bar and the clear bar.
    topInset: _ProfileChrome.of(context).topInset,
    onBack: _backAction(context),
    reportsEnabled: isFeatureEnabled(context, kFeatureReports),
    // The Lists rows of the overflow menu.
    listsEnabled: isFeatureEnabled(context, kFeatureLists),
    // The envelope button, only with `messaging` on for the caller.
    onMessage:
        !state.isOwnProfile && isFeatureEnabled(context, kFeatureMessaging)
        ? () => unawaited(
            openConversationWith(context, _messageRecipient(state.profile!)),
          )
        : null,
    onRelationshipChanged: (relationship) =>
        context.read<ProfileCubit>().relationshipChanged(relationship),
    onEditProfile:
        state.isOwnProfile && isFeatureEnabled(context, kFeatureProfileSnapshot)
        ? () => _editProfile(context)
        : null,
  );
}

/// Back for a pushed profile, or null at the root of a navigator (the shell's
/// own page has nothing to go back to). Works without a router (a profile
/// shown by itself in a test).
VoidCallback? _backAction(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router != null) return router.canPop() ? router.pop : null;
  return Navigator.canPop(context) ? () => Navigator.of(context).pop() : null;
}

/// The person a Message button on [profile] writes to.
common.AuthorSnapshot _messageRecipient(identity.Profile profile) =>
    common.AuthorSnapshot(
      userId: profile.userId,
      handle: profile.handle,
      displayName: profile.displayName,
      avatarUrl: profile.avatarThumbUrl.isNotEmpty
          ? profile.avatarThumbUrl
          : profile.avatarUrl,
      verified: profile.verified,
      subscriptionVerified: profile.subscriptionVerified,
      isPrivate: profile.isPrivate,
    );

/// A column that is centered and capped to the mobile width on wide screens,
/// so the header never stretches edge to edge on tablet/desktop
/// (LayoutBuilder breakpoints).
class _ScrollColumn extends StatelessWidget {
  const _ScrollColumn({required this.children, required this.controller});

  final List<Widget> children;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide =
            MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
        return SingleChildScrollView(
          controller: controller,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isWide ? AppBreakpoints.mobile : double.infinity,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        );
      },
    );
  }
}
