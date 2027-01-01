import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_screen.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/domain/story_labels.dart';
import 'package:dzeroth/features/stories/domain/story_reason.dart';
import 'package:dzeroth/features/stories/presentation/widgets/post_context.dart';
import 'package:dzeroth/features/stories/presentation/widgets/story_rating_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as st;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/dzeroth_link_card.dart';
import 'package:dzeroth/shared/widgets/post/card/embedded_post_card.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Visibility;
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../support/fixtures/posts_fixtures.dart';
import 'fake_stories_repository.dart';

// Answering a post with a post of one's own: writing it, the ways there, and
// how it looks as the context of the post it answers.

class _Posts extends Mock implements PostsRepository {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Graph extends Mock implements GraphRepository {}

const _original = '0000000000000000001';
const _answer = '0000000000000000002';
const _allOn = {'posts', 'engagement', 'quotes', 'full_story'};

void main() {
  late _Posts posts;
  late FakeStoriesRepository stories;
  late PendingPostsCubit pending;

  /// The requests sent, as (key, text, quoted, reason).
  late List<(String, String, String, StoryReason)> sent;

  /// Where the app went, with the post it passed on.
  late List<(String, Object?)> went;

  setUpAll(() => registerFallbackValue(StoryReason.STORY_REASON_UNSPECIFIED));

  setUp(() {
    forgetInternalLinkPreviews();
    sent = [];
    went = [];
    posts = _Posts();
    pending = PendingPostsCubit();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    stories = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: const [],
        pending: const [],
      ),
    );
  });

  tearDown(() => pending.close());

  void createAnswers(Future<pb.PostView> Function() answer) =>
      when(
        () => posts.createPost(
          idempotencyKey: any(named: 'idempotencyKey'),
          text: any(named: 'text'),
          replyToPostId: any(named: 'replyToPostId'),
          quoteOfPostId: any(named: 'quoteOfPostId'),
          mediaIds: any(named: 'mediaIds'),
          mediaAltTexts: any(named: 'mediaAltTexts'),
          fullStoryReason: any(named: 'fullStoryReason'),
        ),
      ).thenAnswer((i) {
        sent.add((
          i.namedArguments[#idempotencyKey] as String,
          i.namedArguments[#text] as String,
          i.namedArguments[#quoteOfPostId] as String,
          i.namedArguments[#fullStoryReason] as StoryReason,
        ));
        return answer();
      });

  Future<void> pump(
    WidgetTester tester, {
    required Widget home,
    Set<String> flags = _allOn,
    bool private = false,
    double width = 400,
    double textScale = 1,
    ComposerScreen? composer,
  }) async {
    final auth = _Auth();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: flags,
        profile: identity.Profile(
          userId: 'me',
          handle: 'me',
          isPrivate: private,
          createdAt: Timestamp.fromDateTime(
            DateTime.now().subtract(const Duration(days: 90)),
          ),
        ),
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) =>
              Scaffold(body: SingleChildScrollView(child: home)),
        ),
        for (final path in ['/compose', '/post/:id'])
          GoRoute(
            path: path,
            builder: (context, state) {
              went.add((state.uri.toString(), state.extra));
              return path == '/compose' && composer != null
                  ? composer
                  : const Scaffold(body: Text('another page'));
            },
          ),
      ],
    );
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<StoriesRepository>.value(value: stories),
          RepositoryProvider<GraphRepository>.value(value: _Graph()),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, stack) {},
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<PendingPostsCubit>.value(value: pending),
          ],
          child: MaterialApp.router(theme: appLightTheme, routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (composer != null) {
      unawaited(router.push('/compose'));
      await tester.pumpAndSettle();
    }
  }

  group('the composer', () {
    Future<void> compose(
      WidgetTester tester, {
      StoryQuickReason? reason,
      Set<String> flags = _allOn,
      double width = 400,
      double textScale = 1,
    }) => pump(
      tester,
      home: const Text('home page'),
      flags: flags,
      width: width,
      textScale: textScale,
      composer: ComposerScreen(
        quoteOfPostId: _original,
        answer: (reason: reason),
        quotePreview: pb.EmbeddedPost(
          postId: _original,
          text: 'The bridge is down!',
          author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
        ),
      ),
    );

    bool canPost(WidgetTester tester) =>
        tester
            .widget<AppPillButton>(find.widgetWithText(AppPillButton, 'Post'))
            .onPressed !=
        null;

    testWidgets('asks why, then what, and sends both with the quote', (
      tester,
    ) async {
      createAnswers(() async => postView(9));
      await compose(tester);
      expect(find.text('Post the full story'), findsOneWidget);
      expect(find.text('Pick what is wrong with this post.'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('composer-story-reason-oldClip')),
      );
      await tester.pump();
      // The reason's own question stands in the field.
      expect(find.text('When and where is it really from?'), findsOneWidget);
      expect(find.text('Write at least 15 characters.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'From 2019.');
      await tester.pump();
      expect(canPost(tester), isFalse);
      await tester.enterText(
        find.byType(TextField),
        'Here is the full 2019 video.',
      );
      await tester.pump();
      expect(
        find.text('Joins the Full Story once readers find it helpful.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
      await tester.pumpAndSettle();
      expect(sent.single.$2, 'Here is the full 2019 video.');
      expect(sent.single.$3, _original);
      expect(sent.single.$4, StoryReason.STORY_REASON_OLD_CLIP);
      expect(find.text('home page'), findsOneWidget);
      expect(find.text(kStoryAnswerPosted), findsOneWidget);
    });

    testWidgets('a refusal says why and keeps the words; they can still go '
        'out as a quote, under a key of its own', (tester) async {
      createAnswers(
        () async => throw const StateConflictException('already_added'),
      );
      await compose(tester, reason: StoryQuickReason.misleading);
      await tester.enterText(
        find.byType(TextField),
        'This is not what happened.',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('You already posted your full story of this post.'),
        findsOneWidget,
      );
      expect(find.text('This is not what happened.'), findsOneWidget);

      createAnswers(() async => postView(9));
      await tester.tap(find.byKey(const ValueKey('composer-quote-only')));
      await tester.pump();
      expect(find.text('Quote'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('composer-story-reasons')),
        findsNothing,
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
      await tester.pumpAndSettle();
      expect(sent.map((s) => s.$4), [
        StoryReason.STORY_REASON_MISLEADING,
        StoryReason.STORY_REASON_UNSPECIFIED,
      ]);
      expect(sent.first.$1, isNot(sent.last.$1));
      expect(find.text(kStoryAnswerPosted), findsNothing);
    });

    testWidgets('Full Story going off on the way leaves a quote to send', (
      tester,
    ) async {
      createAnswers(
        () async =>
            throw const FeatureDisabledException('off', feature: 'full_story'),
      );
      await compose(tester, reason: StoryQuickReason.misleading);
      await tester.enterText(
        find.byType(TextField),
        'This is not what happened.',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(AppPillButton, 'Post'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('You can still post this as a quote.'),
        findsOneWidget,
      );
      expect(find.text('This is not what happened.'), findsOneWidget);
      expect(find.text('Quote'), findsOneWidget);
      expect(canPost(tester), isTrue);
    });

    testWidgets('with Full Story off its link is an ordinary quote', (
      tester,
    ) async {
      await compose(tester, flags: const {'posts', 'engagement', 'quotes'});
      expect(find.text('Quote'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('composer-story-reasons')),
        findsNothing,
      );
    });

    for (final (width, scale) in const [
      (320.0, 1.0),
      (360.0, 2.0),
      (800.0, 1.3),
      (1280.0, 1.0),
    ]) {
      testWidgets('fits at $width x$scale', (tester) async {
        await compose(tester, width: width, textScale: scale);
        expect(tester.takeException(), isNull);
      });
    }

    test('its path names the post and the reason', () {
      expect(
        AppRouter.composeFullStoryPath(_original, reason: 'oldClip'),
        '/compose?quote=$_original&story=oldClip',
      );
      expect(
        AppRouter.composeFullStoryPath(_original),
        '/compose?quote=$_original&story=',
      );
    });
  });

  pb.Post post({
    st.StorySummary? story,
    bool membersOnly = false,
    String author = 'u1',
    String id = _original,
  }) => pb.Post(
    postId: id,
    kind: PostKind.POST_KIND_POST,
    text: 'The bridge is down!',
    author: common.AuthorSnapshot(userId: author, handle: 'alice'),
    story: story,
    communityMembersOnly: membersOnly,
  );

  PostCard card(pb.Post post) => PostCard(
    view: pb.PostView(post: post),
    now: DateTime.now(),
    viewerUserId: 'me',
    actions: PostActions(onReply: () {}, onLike: () {}, onShare: () {}),
  );

  final book = find.byKey(const ValueKey('full-story-action'));
  final instead = find.byKey(const ValueKey('quick-story-post'));

  group('the ways there', () {
    testWidgets('the form offers a post instead, with the reason picked', (
      tester,
    ) async {
      await pump(tester, home: card(post()));
      await tester.tap(book);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('quick-story-reason-scamOrFake')),
      );
      await tester.pump();
      await tester.tap(instead);
      await tester.pumpAndSettle();
      expect(went.single.$1, '/compose?quote=$_original&story=scamOrFake');
      expect((went.single.$2! as pb.EmbeddedPost).text, 'The bridge is down!');
    });

    testWidgets('so does the full story, beside writing a note', (
      tester,
    ) async {
      await pump(tester, home: card(post(story: storySummary())));
      await tester.tap(find.byKey(const ValueKey('post-context')));
      await tester.pumpAndSettle();
      expect(find.text('Write a note'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('full-story-post')));
      await tester.pumpAndSettle();
      expect(went.single.$1, '/compose?quote=$_original&story=');
    });

    testWidgets('not where the server refuses the quote', (tester) async {
      for (final (why, flags, private, shown) in [
        (
          'quotes off',
          const {'posts', 'engagement', 'full_story'},
          false,
          post(),
        ),
        ('a protected viewer', _allOn, true, post()),
        ('a members-only post', _allOn, false, post(membersOnly: true)),
        (
          "someone else's protected post",
          _allOn,
          false,
          post()..visibility = Visibility.VISIBILITY_FOLLOWERS,
        ),
      ]) {
        await pump(tester, home: card(shown), flags: flags, private: private);
        await tester.tap(book);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('quick-story-submit')),
          findsOneWidget,
          reason: why,
        );
        expect(instead, findsNothing, reason: why);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the answer', () {
    void answerReads({bool gone = false}) =>
        when(() => posts.getPost(_answer)).thenAnswer((_) async {
          if (gone) throw const NotFoundException('gone');
          return pb.PostView(
            post: pb.Post(
              postId: _answer,
              kind: PostKind.POST_KIND_QUOTE,
              text: 'Here is the full 2019 video.',
              author: common.AuthorSnapshot(
                userId: 'u2',
                handle: 'asha',
                displayName: 'Asha',
              ),
            ),
          );
        });

    st.StoryNode node({bool mine = false}) =>
        storyNode('a1', summary: '', mine: mine)
          ..answerPostId = _answer
          ..clearSourceUrl()
          ..clearSourceDomain();

    testWidgets('stands under the post with its author and words', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      answerReads();
      await pump(
        tester,
        home: card(post(story: storySummary(leadPost: _answer))),
      );
      expect(find.text('Readers added context'), findsOneWidget);
      expect(find.text('Asha'), findsOneWidget);
      expect(find.text('Here is the full 2019 video.'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(
            'Readers added context. Old clip. Asha, Here is the full 2019 '
            'video.. Source: example.org. See full story',
          ),
        ),
        findsOneWidget,
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });

    testWidgets('one its reader may not see leaves the way to the full story', (
      tester,
    ) async {
      answerReads(gone: true);
      await pump(
        tester,
        home: card(post(story: storySummary(leadPost: _answer))),
      );
      expect(find.text('Readers added context'), findsOneWidget);
      expect(
        find.textContaining('See full story', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Asha'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is rated as the post it is, and opens on a tap', (
      tester,
    ) async {
      answerReads();
      stories.detail = StoryDetail(
        summary: storySummary(published: 0, pending: 1, title: ''),
        published: const [],
        pending: [node()],
      );
      await pump(tester, home: card(post(story: stories.detail.summary)));
      await tester.tap(find.byKey(const ValueKey('post-context-rate')));
      await tester.pumpAndSettle();
      expect(find.text("A reader's post"), findsOneWidget);
      expect(find.byType(EmbeddedPostCard), findsOneWidget);
      expect(find.byType(StoryRatingRow), findsOneWidget);
      expect(find.text('No link attached'), findsNothing);
      await tester.tap(find.text('Here is the full 2019 video.'));
      await tester.pumpAndSettle();
      expect(went.single.$1, '/post/$_answer');
    });

    testWidgets('its author is told that others rate it', (tester) async {
      answerReads();
      stories.detail = StoryDetail(
        summary: storySummary(published: 0, pending: 1, title: ''),
        published: const [],
        pending: [node(mine: true)],
      );
      await pump(tester, home: card(post(story: stories.detail.summary)));
      await tester.tap(find.byKey(const ValueKey('post-context-rate')));
      await tester.pumpAndSettle();
      expect(find.text('Your post'), findsOneWidget);
      expect(find.text('Others rate your post.'), findsOneWidget);
      expect(find.byType(StoryRatingRow), findsNothing);
    });

    testWidgets('on itself it says what it became, not itself again', (
      tester,
    ) async {
      pb.Post quoting(String lead) => pb.Post(
        postId: _answer,
        kind: PostKind.POST_KIND_QUOTE,
        text: 'Here is the full 2019 video.',
        author: common.AuthorSnapshot(userId: 'u2', handle: 'asha'),
        embedded: pb.EmbeddedPost(
          postId: _original,
          text: 'The bridge is down!',
          author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
          story: storySummary(leadPost: lead),
        ),
      );
      answerReads();
      await pump(tester, home: card(quoting(_answer)));
      expect(find.byType(StoryAnswerMark), findsOneWidget);
      expect(find.byKey(const ValueKey('post-context')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      // Another post's answer shows inside the quoted post, as ever.
      when(() => posts.getPost('0000000000000000003'))
          .thenAnswer((_) async => postView(3));
      await pump(tester, home: card(quoting('0000000000000000003')));
      expect(find.byType(StoryAnswerMark), findsNothing);
      expect(find.byKey(const ValueKey('post-context')), findsOneWidget);
    });
  });
}
