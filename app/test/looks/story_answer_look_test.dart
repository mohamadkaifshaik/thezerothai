import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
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
import 'package:dzeroth/features/stories/presentation/full_story_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as st;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/dzeroth_link_card.dart'
    show forgetInternalLinkPreviews;
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../features/stories/fake_stories_repository.dart';
import '../support/fakes/drawn_pictures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// Answering a post with a post of one's own: writing it, rating it, and how it
// stands under the post it answers.

class _Posts extends Mock implements PostsRepository {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Graph extends Mock implements GraphRepository {}

const _original = '1000000000000000001';
const _answer = '1000000000000000002';

final _now = DateTime.utc(2026, 12, 28, 12);

final _alice = common.AuthorSnapshot(
  userId: 'u1',
  handle: 'alice',
  displayName: 'Alice Rao',
);
final _asha = common.AuthorSnapshot(
  userId: 'u2',
  handle: 'asha',
  displayName: 'Asha',
);

const _claim =
    'The old market bridge collapsed this morning. Share before they delete '
    'it!';
const _words =
    'Here is the full 2019 video. You can see the repair crew and the date on '
    'the board at 0:14.';

void main() {
  setUpAll(loadScreenFonts);
  setUpAll(useDrawnPictures);

  Timestamp ago(Duration d) => Timestamp.fromDateTime(_now.subtract(d));

  final photo = common.MediaRef(
    mediaId: 'm1',
    url: 'https://media.example.com/1.jpg',
    thumbUrl: 'https://media.example.com/1.jpg',
    width: 1600,
    height: 900,
    contentType: 'image/jpeg',
  );

  pb.Post original({st.StorySummary? story}) => pb.Post(
    postId: _original,
    kind: PostKind.POST_KIND_POST,
    text: _claim,
    author: _alice,
    createdAt: ago(const Duration(hours: 3)),
    story: story,
  );

  pb.Post answer({st.StorySummary? story}) => pb.Post(
    postId: _answer,
    kind: PostKind.POST_KIND_QUOTE,
    text: _words,
    author: _asha,
    // Years old, so its age is always printed as the same date.
    createdAt: Timestamp.fromDateTime(DateTime(2020, 3, 14, 9)),
    media: [photo],
    embedded: pb.EmbeddedPost(
      postId: _original,
      text: _claim,
      author: _alice,
      story: story,
    ),
  );

  Future<void> show(
    WidgetTester tester,
    ScreenLook look,
    Widget child, {
    StoriesRepository? stories,
  }) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = look.textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    forgetInternalLinkPreviews();
    final posts = _Posts();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.getPost(_answer))
        .thenAnswer((_) async => pb.PostView(post: answer()));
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
        enabledFeatures: const {'posts', 'engagement', 'quotes', 'full_story'},
        profile: identity.Profile(
          userId: 'u2',
          handle: 'asha',
          displayName: 'Asha',
          createdAt: ago(const Duration(days: 400)),
        ),
      ),
    );
    final pending = PendingPostsCubit();
    addTearDown(pending.close);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<GraphRepository>.value(value: _Graph()),
          RepositoryProvider<StoriesRepository>.value(
            value:
                stories ??
                FakeStoriesRepository(
                  detail: StoryDetail(
                    summary: storySummary(),
                    published: const [],
                    pending: const [],
                  ),
                ),
          ),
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
          child: MaterialApp(
            theme: look.brightness == Brightness.dark
                ? appDarkTheme
                : appLightTheme,
            home: child,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  pictureScreen('story_answer_compose', (tester, look) async {
    await show(
      tester,
      look,
      ComposerScreen(
        quoteOfPostId: _original,
        answer: (reason: null),
        quotePreview: pb.EmbeddedPost(
          postId: _original,
          text: _claim,
          author: _alice,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('composer-story-reason-oldClip')),
    );
    await tester.enterText(find.byType(TextField), _words);
    // No caret: it blinks.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);

  pictureScreen('story_answer_cards', (tester, look) async {
    final story = storySummary(leadPost: _answer);
    PostCard card(pb.Post post) => PostCard(
      view: pb.PostView(post: post),
      now: _now,
      viewerUserId: 'u2',
      actions: PostActions(
        onReply: () {},
        onRepost: () {},
        onLike: () {},
        onBookmark: () {},
        onShare: () {},
      ),
    );
    await show(
      tester,
      look,
      Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: look.width > 600 ? 600 : look.width,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    card(original(story: story)),
                    card(answer(story: story)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await loadDrawnPictures(tester, rounds: 10);
  }, looks: [...kScreenLooks, kPhoneLargeText]);

  pictureScreen('story_answer_rate', (tester, look) async {
    final stories = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: const [],
        pending: const [],
      ),
    );
    stories.toRatePages[''] = st.ListNotesToRateResponse(
      notes: [
        st.NoteToRate(
          node: storyNode('a1', summary: '', helpful: 2)
            ..answerPostId = _answer
            ..reason = StoryReason.STORY_REASON_OLD_CLIP
            ..createdAt = ago(const Duration(hours: 1))
            ..clearSourceUrl()
            ..clearSourceDomain(),
          storyId: 's1',
          postId: _original,
          postAuthor: _alice,
          postText: _claim,
        ),
      ],
    );
    await show(tester, look, FullStoryScreen(now: _now), stories: stories);
    await tester.pump();
    await loadDrawnPictures(tester, rounds: 10);
  }, looks: const [kPhoneLight, kPhoneDark]);
}
