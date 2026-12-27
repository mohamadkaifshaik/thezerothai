import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_cubit.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';

class _Posts extends Mock implements PostsRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

pb.PostView _reply(int n, String text) => pb.PostView(
  post: pb.Post(
    postId: postId(n),
    text: text,
    author: common.AuthorSnapshot(userId: 'u-$n', handle: 'h$n'),
    conversationId: postId(1),
    replyToPostId: postId(1),
  ),
);

// The replies of a post as one sliver, for a page that shows the post
// itself (the article reader): "Replies", the reply prompt, the rows.
void main() {
  late _Posts posts;
  late String? pushed;

  setUpAll(() => registerFallbackValue(pb.ReplySort.REPLY_SORT_UNSPECIFIED));

  setUp(() {
    posts = _Posts();
    pushed = null;
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
  });

  void answer(pb.GetThreadResponse Function() response) {
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer((_) async => response());
  }

  Future<ThreadCubit> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: const {'posts', 'replies'},
      ),
    );
    final cubit = ThreadCubit(postsRepository: posts, postId: postId(1))
      ..load();
    addTearDown(cubit.close);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: const CustomScrollView(slivers: [PostRepliesSliver()]),
            ),
          ),
        ),
        GoRoute(
          path: '/compose/reply/:id',
          builder: (_, state) {
            pushed = state.uri.path;
            return const Scaffold(body: Text('reply composer'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      RepositoryProvider<PostsRepository>.value(
        value: posts,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp.router(routerConfig: router, theme: appLightTheme),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  // The post's author answering it: the server keeps those replies out of the
  // reply pages and returns them as the author thread (root first).
  pb.PostView authorPart(int n, String text, {required int answers}) =>
      pb.PostView(
        post: pb.Post(
          postId: postId(n),
          text: text,
          author: common.AuthorSnapshot(userId: 'u1', handle: 'hu1'),
          conversationId: postId(1),
          replyToPostId: postId(answers),
          isAuthorThread: true,
        ),
      );

  testWidgets("the author's own replies to the post come first", (
    tester,
  ) async {
    answer(
      () => pb.GetThreadResponse(
        focal: postView(1, text: 'The article'),
        authorThread: [
          postView(1, text: 'The article'),
          authorPart(21, 'Part two is out', answers: 1),
          authorPart(22, 'And part three', answers: 21),
        ],
        replies: [_reply(11, 'Great read')],
      ),
    );
    await pump(tester);
    expect(find.text('3 replies'), findsOneWidget);
    final two = tester.getTopLeft(find.text('Part two is out')).dy;
    final three = tester.getTopLeft(find.text('And part three')).dy;
    final other = tester.getTopLeft(find.text('Great read')).dy;
    expect(two, lessThan(three));
    expect(three, lessThan(other));
    expect(find.text('The article'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the author's new reply to the post shows at once", (
    tester,
  ) async {
    answer(() => pb.GetThreadResponse(focal: postView(1, text: 'The article')));
    final cubit = await pump(tester);
    cubit.replyPosted(authorPart(21, 'An update', answers: 1));
    await tester.pumpAndSettle();
    expect(find.text('An update'), findsOneWidget);
    expect(find.text('1 reply'), findsOneWidget);
    expect(find.text('No replies yet'), findsNothing);
  });

  testWidgets('lists the replies under the heading and the reply prompt', (
    tester,
  ) async {
    answer(
      () => pb.GetThreadResponse(
        focal: postView(1, text: 'The article'),
        replies: [_reply(11, 'Great read'), _reply(12, 'Thanks for this')],
      ),
    );
    await pump(tester);
    expect(find.text('2 replies'), findsOneWidget);
    expect(find.text('Post your reply'), findsOneWidget);
    expect(find.text('Great read'), findsOneWidget);
    expect(find.text('Thanks for this'), findsOneWidget);
    // The post itself is the page's: it is not repeated here.
    expect(find.text('The article'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no replies: says so and asks for the first one', (tester) async {
    answer(() => pb.GetThreadResponse(focal: postView(1)));
    await pump(tester);
    expect(find.text('Replies'), findsOneWidget);
    expect(find.text('No replies yet'), findsOneWidget);
    expect(find.text('Be the first to reply.'), findsOneWidget);
  });

  testWidgets('the prompt opens the reply page for the post', (tester) async {
    answer(() => pb.GetThreadResponse(focal: postView(1)));
    await pump(tester);
    await tester.tap(find.text('Post your reply'));
    await tester.pumpAndSettle();
    expect(find.text('reply composer'), findsOneWidget);
    expect(pushed, '/compose/reply/${postId(1)}');
  });

  testWidgets('a viewer who may not reply sees the hint and no prompt', (
    tester,
  ) async {
    answer(
      () => pb.GetThreadResponse(
        focal: postView(
          1,
        )..viewerReplyPermission = ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED,
      ),
    );
    await pump(tester);
    expect(find.text(kReplyNotAllowedHint), findsOneWidget);
    expect(find.text('Post your reply'), findsNothing);
    await tester.tap(find.text(kReplyNotAllowedHint));
    await tester.pumpAndSettle();
    expect(pushed, isNull);
  });

  testWidgets('a failed load offers Retry', (tester) async {
    var calls = 0;
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer((_) async {
      if (calls++ == 0) throw const NetworkException('offline');
      return pb.GetThreadResponse(
        focal: postView(1),
        replies: [_reply(11, 'Great read')],
      );
    });
    await pump(tester);
    expect(find.text("Couldn't load replies."), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Great read'), findsOneWidget);
  });

  testWidgets('replies under a reply that could not load say so, and a tap '
      'tries again', (tester) async {
    final top = postView(2, authorId: 'u2', text: 'Top reply')
      ..post.replyCount = Int64(1);
    top.post.replyToPostId = postId(1);
    answer(
      () => pb.GetThreadResponse(
        focal: postView(1, text: 'The post'),
        replies: [top],
      ),
    );
    var calls = 0;
    when(
      () => posts.listSubReplies(
        conversationId: any(named: 'conversationId'),
        topReplyId: any(named: 'topReplyId'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async {
      if (calls++ == 0) throw const NetworkException('offline');
      return pb.ListSubRepliesResponse(
        replies: [postView(3, authorId: 'u3', text: 'Nested reply')],
      );
    });
    await pump(tester);
    await tester.tap(find.text('Show 1 more reply'));
    await tester.pumpAndSettle();
    expect(find.text('Show 1 more reply'), findsNothing);
    await tester.tap(find.text("Couldn't load the replies. Try again"));
    await tester.pumpAndSettle();
    expect(find.text('Nested reply'), findsOneWidget);
    expect(calls, 2);
  });
}
