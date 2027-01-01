import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../theme/app_theme.dart';
import '../../../features/auth/presentation/widgets/auth_gate.dart';
import '../../../features/posts/domain/compose_photo_seed.dart';
import '../../../features/posts/domain/reply_start.dart';
import '../../../features/posts/presentation/composer/post_sender.dart'
    show PostEditSeed;
import '../../../features/posts/presentation/composer/composer_route.dart';
import '../../../features/posts/presentation/composer/composer_screen.dart';
import '../../../features/posts/presentation/drafts/drafts_screen.dart';
import '../../../features/posts/presentation/media_viewer/post_photo_screen.dart';
import '../../../features/posts/presentation/composer/reply_composer_screen.dart';
import '../../../features/search/presentation/explore_feed_viewer_screen.dart';
import '../../../features/stories/domain/story_reason.dart';
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../app_router.dart';
import '../shell_framed_page.dart';

/// `/compose/reply/:id`, the reply composer. Full screen on phones, a dialog
/// over the page it was opened from on wider windows; one editor across every
/// switch.
GoRoute buildComposeReplyRoute() => GoRoute(
  path: '/compose/reply/:id',
  pageBuilder: (context, state) => CustomTransitionPage<pb.PostView>(
    key: state.pageKey,
    opaque: false,
    barrierColor: context.appColors.scrim,
    transitionsBuilder: (context, animation, secondary, child) =>
        FadeTransition(opacity: animation, child: child),
    child: AuthGate(
      child: ComposerRouteFrame(
        pageKey: state.pageKey,
        reply: true,
        semanticLabel: 'Reply',
        // The page's barrier is the scrim.
        drawScrim: false,
        editor: ReplyComposerScreen(
          postId: state.pathParameters['id']!,
          start: ReplyStart.parse(state.uri.queryParameters['start']),
          text: switch (state.extra) {
            final String text => text,
            _ => '',
          },
        ),
      ),
    ),
  ),
);

/// A post's full-screen photo viewer.
GoRoute postPhotoRoute() => GoRoute(
  path: '/post/:id/photo/:index',
  builder: (context, state) => AuthGate(
    child: PostPhotoScreen(
      postId: state.pathParameters['id']!,
      index: int.tryParse(state.pathParameters['index'] ?? '') ?? 0,
      nearbyVideos: switch (state.extra) {
        final Map<Object?, Object?> locations => {
          for (final entry in locations.entries)
            if (entry.key is String && entry.value is List)
              entry.key as String: (entry.value as List)
                  .whereType<int>()
                  .toList(),
        },
        _ => const {},
      },
    ),
  ),
);

/// Explore's swipe-through viewer over the feed the grid hands over (its
/// cubit, shared, so going back finds the grid as it was). Full screen,
/// outside the shell, like a post's photo. Without that feed (a cold link or
/// a reload) it lands on Explore.
GoRoute exploreViewerRoute() => GoRoute(
  path: AppRouter.exploreViewerPath,
  redirect: (context, state) =>
      state.extra is ExploreFeedViewerArgs ? null : AppRouter.explorePath,
  builder: (context, state) => switch (state.extra) {
    final ExploreFeedViewerArgs args => AuthGate(
      child: ExploreFeedViewerScreen(args: args),
    ),
    // The redirect sends these to Explore first.
    _ => const SizedBox.shrink(),
  },
);

/// `/compose`, the post and quote composer. Outside the shell: no nav chrome
/// while writing. The page is never opaque and is the same type at every
/// width (`ComposerPage`).
GoRoute buildComposeRoute() => GoRoute(
  path: AppRouter.composePath,
  pageBuilder: (context, state) {
    final quote = state.uri.queryParameters['quote'] ?? '';
    final draft = state.uri.queryParameters['draft'] ?? '';
    final community = state.uri.queryParameters['community'] ?? '';
    final quoteId = _postIdPattern.hasMatch(quote) ? quote : '';
    // `&story=`, empty or the name of a reason: the full story of the quoted
    // post.
    final story = state.uri.queryParameters['story'];
    final answer = quoteId.isEmpty || story == null
        ? null
        : (reason: StoryQuickReason.values.asNameMap()[story]);
    // A failed background post being edited (the status row's Edit).
    final seed = state.extra is PostEditSeed
        ? state.extra as PostEditSeed
        : null;
    final plan = seed?.beaconId ?? state.uri.queryParameters['plan'] ?? '';
    // Only a well-formed plan id (19 digits) attaches a plan, and never to a
    // quote (the server refuses the pair).
    final planId = quoteId.isEmpty && _postIdPattern.hasMatch(plan) ? plan : '';
    // A photo to attach (the photo viewer's "Post Photo"): only to a new
    // root post, never to a quote or a plan.
    final photo = quoteId.isEmpty && planId.isEmpty
        ? switch (state.extra) {
            final ComposePhotoSeed photoSeed => photoSeed.bytes,
            _ => null,
          }
        : null;
    return ComposerPage<void>(
      // What go_router's default `MaterialPage` carried.
      key: state.pageKey,
      name: state.name ?? state.path,
      arguments: <String, String>{
        ...state.pathParameters,
        ...state.uri.queryParameters,
      },
      restorationId: state.pageKey.value,
      child: AuthGate(
        // A cold link on a wide screen reopens over Home as the dialog.
        child: ComposeLinkOverHome(
          uri: state.uri,
          homePath: AppRouter.homePath,
          child: ComposerRouteFrame(
            pageKey: state.pageKey,
            reply: false,
            semanticLabel: quoteId.isEmpty
                ? 'New post'
                : answer != null
                ? 'Post the full story'
                : 'Quote',
            editor: ComposerScreen(
              // Only a well-formed community id (19 digits) preselects
              // one.
              communityId: _postIdPattern.hasMatch(community) ? community : '',
              // Only a well-formed post id (19 digits) starts a quote.
              quoteOfPostId: quoteId,
              answer: answer,
              // Only a well-formed draft id (16 lower-case hex) opens a
              // draft; an unknown one starts a new post (it never adopts
              // the id).
              draftId: _draftIdPattern.hasMatch(draft) ? draft : '',
              quotePreview: state.extra is pb.EmbeddedPost
                  ? state.extra as pb.EmbeddedPost
                  : null,
              planId: planId,
              edit: seed,
              photo: photo,
              planPreview: planId.isNotEmpty && state.extra is pb.BeaconPreview
                  ? state.extra as pb.BeaconPreview
                  : null,
            ),
          ),
        ),
      ),
    );
  },
);

final _postIdPattern = RegExp(r'^\d{19}$');
final _draftIdPattern = RegExp(r'^[0-9a-f]{16}$');

/// Scheduled posts and drafts, full screen outside the shell so they can be
/// pushed over the composer.
List<RouteBase> draftRoutes() => [
  // Root routes, so they can be pushed over the composer; on wide screens
  // they draw the shell themselves when opened over a shell page
  // (`ShellFramedPage`).
  GoRoute(
    path: AppRouter.scheduledPostsPath,
    builder: (context, state) => AuthGate(
      child: ShellFramedPage(
        location: state.matchedLocation,
        pageKey: state.pageKey,
        // With `drafts` on the route redirects to the page's tab.
        child: const DraftsScreen(draftsOn: false),
      ),
    ),
  ),
  GoRoute(
    path: AppRouter.draftsPath,
    builder: (context, state) => AuthGate(
      child: ShellFramedPage(
        location: state.matchedLocation,
        pageKey: state.pageKey,
        // The composer's picker stays a full-screen page over it.
        framed: state.extra != true,
        child: DraftsScreen(
          scheduledTab: state.uri.queryParameters['tab'] == 'scheduled',
          pickMode: state.extra == true,
        ),
      ),
    ),
  ),
];
