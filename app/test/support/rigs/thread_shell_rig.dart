import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/rankings/domain/rankings_feature_flag.dart';
import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/domain/bookmarks_feature_flag.dart';
import 'package:dzeroth/features/engagement/domain/engagement_feature_flag.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/messages/presentation/bloc/messages_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/posts/presentation/thread/post_detail_screen.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart'
    show FollowState, Relationship;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../fixtures/posts_fixtures.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class MockThreadGraph extends Mock implements GraphRepository {}

class _MockEngagement extends Mock implements EngagementRepository {}

class _MockBookmarks extends Mock implements BookmarksRepository {}

class MockThreadPosts extends Mock implements PostsRepository {}

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// Posts, replies and engagement on the tablet and desktop shell.
const kThreadShellFlags = <String>{
  kFeaturePosts,
  kPostsSubFeatureReplies,
  kFeatureEngagement,
};

/// The author of [selfThread]: the mocks' "Mohamad".
final kThreadAuthor = common.AuthorSnapshot(
  userId: 'u-mk',
  handle: 'mohamad.k',
  displayName: 'Mohamad',
);

const kSelfThreadTexts = [
  'Why we built DZEROTH, a short thread. 1/4',
  'Feeds made us scroll more and meet less. We wanted the opposite. 2/4',
  'So every plan starts with a simple question: what do you want to do, '
      'nearby? 3/4',
  'Share it. Someone nearby wants that too. 4/4',
];

/// The PostThread mock's thread: post 1 is the root, each of 2-4 answers
/// the one before, all by [kThreadAuthor], two hours ago.
List<pb.PostView> selfThread() {
  final at = DateTime.now().subtract(const Duration(hours: 2));
  return [
    for (var i = 0; i < kSelfThreadTexts.length; i++)
      pb.PostView(
        post: pb.Post(
          postId: postId(i + 1),
          text: kSelfThreadTexts[i],
          author: kThreadAuthor,
          conversationId: postId(1),
          replyToPostId: i == 0 ? '' : postId(i),
          replyToHandle: i == 0 ? '' : kThreadAuthor.handle,
          createdAt: ts.Timestamp.fromDateTime(at),
          replyCount: Int64(i == 3 ? 12 : 1),
          repostCount: Int64(i == 3 ? 8 : 0),
          likeCount: Int64(i == 3 ? 96 : 6),
        ),
      ),
  ];
}

/// [kThreadShellFlags] with what an opened post with a plan shows.
const kPlanPostFlags = <String>{
  ...kThreadShellFlags,
  'beacons',
  'post_beacon_embed',
  'beacon_quick_join',
  'bookmarks',
  'graph',
};

/// The PostDetail board's conversation: post 1 by Ananya shares a plan, Dev
/// answers it (2), Ananya answers Dev (3), Tara answers the post (4). Years
/// old, so its age is always printed as the same full date.
List<pb.PostView> planPostThread() {
  final at = ts.Timestamp.fromDateTime(DateTime(2020, 3, 14, 9, 30));
  common.AuthorSnapshot who(String handle, String name) =>
      common.AuthorSnapshot(userId: handle, handle: handle, displayName: name);
  final ananya = who('ananya', 'Ananya Rao');
  final dev = who('devshah', 'Dev Shah');
  pb.PostView view(
    int n,
    common.AuthorSnapshot author,
    String text, {
    common.AuthorSnapshot? to,
    int answers = 0,
    int replies = 0,
    int reposts = 0,
    int likes = 0,
  }) => pb.PostView(
    post: pb.Post(
      postId: postId(n),
      text: text,
      author: author,
      conversationId: postId(1),
      replyToPostId: answers == 0 ? '' : postId(answers),
      replyToHandle: to?.handle ?? '',
      createdAt: at,
      replyCount: Int64(replies),
      repostCount: Int64(reposts),
      likeCount: Int64(likes),
    ),
  );
  final open = view(
    1,
    ananya,
    'Anyone up for a sunrise walk this Sunday? Easy pace, coffee after.',
    replies: 3,
    reposts: 3,
    likes: 42,
  );
  open.post.beacon = pb.BeaconPreview(
    beaconId: '1234567890123456789',
    title: 'Sunrise walk',
    activity: BeaconActivity.BEACON_ACTIVITY_WALK,
    startAt: ts.Timestamp.fromDateTime(DateTime(2099, 3, 15, 6, 15)),
  );
  return [
    open,
    view(
      2,
      dev,
      'In. Bringing the flask.',
      to: ananya,
      answers: 1,
      replies: 1,
      likes: 5,
    ),
    view(
      3,
      ananya,
      'You just became the most popular person on the walk.',
      to: dev,
      answers: 2,
      likes: 9,
    ),
    view(
      4,
      who('tara', 'Tara Iyer'),
      'Is the east gate open that early?',
      to: ananya,
      answers: 1,
      likes: 1,
    ),
  ];
}

/// The real `MainShell` in a real `ShellRoute` with Home and `/post/:id`
/// (the app's [PostDetailScreen]). Only the server is faked: `GetThread`
/// answers the post at [open] from [posts] (its context and the same
/// author's chain under it).
class ThreadShellRig {
  ThreadShellRig({List<pb.PostView>? thread})
    : thread = thread ?? selfThread() {
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((call) async {
      final id = call.positionalArguments.first as String;
      return _answer(id);
    });
  }

  final List<pb.PostView> thread;
  final posts = MockThreadPosts();
  final graph = MockThreadGraph();
  late GoRouter router;

  /// When set, the reply route shows a "Send reply" button that pops with it
  /// (what the real composer returns after a send).
  pb.PostView? replyResult;

  pb.GetThreadResponse _answer(String id) {
    final at = thread.indexWhere((v) => v.post.postId == id);
    final focal = thread[at];
    pb.PostView? byId(String postId) {
      for (final v in thread) {
        if (v.post.postId == postId) return v;
      }
      return null;
    }

    final parent = focal.post.replyToPostId.isEmpty
        ? null
        : byId(focal.post.replyToPostId);
    final root = focal.post.replyToPostId.isEmpty
        ? null
        : byId(focal.post.conversationId);
    final shown = {focal.post.postId, ?parent?.post.postId, ?root?.post.postId};
    return pb.GetThreadResponse(
      focal: focal,
      parent: parent,
      root: root,
      replies: [
        for (final v in thread.skip(at + 1))
          if (!shown.contains(v.post.postId)) v,
      ],
    );
  }

  /// Opens Home, then pushes `/post/<open>` and settles.
  Future<void> pump(
    WidgetTester tester, {
    required String open,
    Size size = const Size(390, 844),
    Set<String> flags = kThreadShellFlags,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    String viewerUserId = 'uid-1',
    ShareLinks? shareLinks,
    // The plans beside the post.
    PlansSession? plans,
  }) async {
    final onboarding = _MockOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {...flags, kFeatureRankings},
        profile: identity.Profile(userId: viewerUserId, handle: 'me'),
      ),
    );
    final auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'uid-1',
          email: 'me@example.com',
          emailVerified: true,
          isPasswordProvider: true,
        ),
      ),
    );
    final unread = UnreadBadgeCubit(0);
    addTearDown(unread.close);
    final messages = MessagesBadgeCubit();
    addTearDown(messages.close);
    final pending = PendingPostsCubit();
    addTearDown(pending.close);
    when(() => graph.followRequestsUnavailable).thenReturn(false);
    when(() => graph.cached(any())).thenReturn(null);
    when(() => graph.relationshipsFor(any())).thenAnswer(
      (call) async => {
        for (final id in call.positionalArguments.first as List<String>)
          id: Relationship(
            userId: id,
            followState: FollowState.FOLLOW_STATE_NONE,
          ),
      },
    );
    when(() => graph.relationshipFor(any())).thenAnswer(
      (call) async => Relationship(
        userId: call.positionalArguments.first as String,
        followState: FollowState.FOLLOW_STATE_NONE,
      ),
    );
    final engagement = EngagementCubit(repository: _MockEngagement());
    addTearDown(engagement.close);
    final bookmarks = _MockBookmarks();
    when(() => bookmarks.events).thenAnswer((_) => const Stream.empty());

    router = GoRouter(
      initialLocation: AppRouter.homePath,
      routes: [
        ShellRoute(
          builder: (context, state, child) => MainShell(
            location: state.matchedLocation,
            uri: state.uri,
            child: child,
          ),
          routes: [
            GoRoute(
              path: AppRouter.homePath,
              builder: (context, state) =>
                  const Scaffold(body: Text('home body')),
            ),
            GoRoute(
              path: '/post/:id',
              builder: (context, state) =>
                  PostDetailScreen(postId: state.pathParameters['id']!),
            ),
            GoRoute(
              path: '/compose/reply/:id',
              builder: (context, state) => Scaffold(
                body: Column(
                  children: [
                    Text('Reply target ${state.pathParameters['id']}'),
                    if (state.extra case final String text) Text('With: $text'),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => context.pop(),
                      icon: const DzIcon(DzIcons.close),
                    ),
                    if (replyResult case final result?)
                      TextButton(
                        onPressed: () => context.pop(result),
                        child: const Text('Send reply'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<GraphRepository>.value(value: graph),
          if (plans != null)
            RepositoryProvider<PlansSession>.value(value: plans),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<UnreadBadgeCubit>.value(value: unread),
            BlocProvider<MessagesBadgeCubit>.value(value: messages),
            BlocProvider<PendingPostsCubit>.value(value: pending),
            BlocProvider<EngagementCubit>.value(value: engagement),
            if (flags.contains(kFeatureBookmarks))
              BlocProvider<BookmarksCubit>(
                create: (_) => BookmarksCubit(repository: bookmarks),
              ),
            BlocProvider<ThemeModeCubit>(
              create: (_) => ThemeModeCubit(_MemoryThemeStore()),
            ),
          ],
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(brightness: brightness),
            routerConfig: router,
            builder: (context, child) => ShareLinksScope(
              links: shareLinks,
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(router.push(AppRouter.postPath(open)));
    await tester.pumpAndSettle();
  }
}
