import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/widgets/quick_full_story_sheet.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_sheet.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as st;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../features/stories/fake_stories_repository.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockGraphRepository extends Mock implements GraphRepository {}

void main() {
  pb.PostView view({
    st.StorySummary? story,
    String text = 'Bridge down this morning',
    PostKind kind = PostKind.POST_KIND_POST,
  }) => pb.PostView(
    post: pb.Post(
      postId: '0000000000000000001',
      kind: kind,
      text: text,
      author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
      story: story,
    ),
  );

  late FakeStoriesRepository repo;
  final opened = <Uri>[];

  setUp(() {
    opened.clear();
    repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: [
          storyNode(
            'p1',
            status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
            summary: 'Filmed in 2019, not this week.',
          ),
        ],
        pending: const [],
      ),
    );
  });

  Future<void> pumpCard(
    WidgetTester tester,
    pb.PostView v, {
    Set<String> flags = const {'posts', 'full_story'},
    Duration accountAge = const Duration(days: 90),
    PostActions? actions,
    bool inConversation = false,
    double width = 415,
    double textScale = 1,
  }) async {
    final onboarding = _MockOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: flags,
        // Old enough for its ratings to count.
        profile: identity.Profile(
          userId: 'me',
          createdAt: Timestamp.fromDateTime(
            DateTime.now().subtract(accountAge),
          ),
        ),
      ),
    );
    tester.view.physicalSize = Size(width * 2, 920 * 2);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(
            value: _MockGraphRepository(),
          ),
          RepositoryProvider<StoriesRepository>.value(value: repo),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: appLightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: PostCard(
                  view: v,
                  now: DateTime.now(),
                  viewerUserId: 'me',
                  onOpenLink: opened.add,
                  actions: actions,
                  inConversation: inConversation,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the pill opens the full story', (tester) async {
    await pumpCard(tester, view(story: storySummary()));
    expect(find.text('Full Story · Developing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('full-story-pill')));
    await tester.pumpAndSettle();
    expect(find.byType(FullStorySheet), findsOneWidget);
    expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
  });

  testWidgets('no pill before anything is published', (tester) async {
    await pumpCard(tester, view(story: storySummary(published: 0)));
    expect(find.byKey(const ValueKey('full-story-pill')), findsNothing);
  });

  testWidgets('flag off: no pill and no menu row', (tester) async {
    await pumpCard(tester, view(story: storySummary()), flags: const {'posts'});
    expect(find.byKey(const ValueKey('full-story-pill')), findsNothing);
    if (find.byTooltip('More options').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Add Full Story'), findsNothing);
  });

  testWidgets('without an action row the menu offers Add Full Story', (
    tester,
  ) async {
    await pumpCard(tester, view());
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Full Story'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickFullStorySheet), findsOneWidget);
  });

  testWidgets('context all in review opens from the menu, to be rated', (
    tester,
  ) async {
    repo.detail = StoryDetail(
      summary: storySummary(published: 0, title: ''),
      published: const [],
      pending: [storyNode('n1', summary: 'Filmed in 2019.')],
    );
    await pumpCard(
      tester,
      view(story: storySummary(published: 0, pending: 1, title: '')),
    );
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rate Full Story context'));
    await tester.pumpAndSettle();
    // Straight to what waits, not to an empty timeline.
    expect(find.text('Filmed in 2019.'), findsOneWidget);
  });

  testWidgets('nothing to rate from the menu without a story, or once the '
      'pill shows', (tester) async {
    for (final story in [null, storySummary()]) {
      await pumpCard(tester, view(story: story));
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Add Full Story'), findsOneWidget);
      expect(find.text('Rate Full Story context'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a scam warning takes no context', (tester) async {
    final scam = storySummary(status: StoryStatus.STORY_STATUS_SCAM_WARNING);
    repo.detail = StoryDetail(
      summary: scam,
      published: const [],
      pending: const [],
    );
    await pumpCard(tester, view(story: scam));
    if (find.byTooltip('More options').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Add Full Story'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('full-story-pill')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('full-story-add')), findsNothing);
  });

  testWidgets('a repost row shows its original\'s story, read through it', (
    tester,
  ) async {
    pb.PostView repost({st.StorySummary? original}) => pb.PostView(
      post: pb.Post(
        postId: '0000000000000000002',
        kind: PostKind.POST_KIND_REPOST,
        author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
        embedded: pb.EmbeddedPost(
          postId: '0000000000000000001',
          text: 'original',
          author: common.AuthorSnapshot(userId: 'u2', handle: 'bob'),
          story: original,
        ),
      ),
    );
    // The repost's own story field is never shown: only the original's.
    await pumpCard(tester, repost());
    expect(find.byKey(const ValueKey('full-story-pill')), findsNothing);

    await pumpCard(tester, repost(original: storySummary()));
    expect(find.text('Full Story · Developing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('full-story-pill')));
    await tester.pumpAndSettle();
    expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
    expect(repo.postIds.toSet(), {'0000000000000000001'});
  });

  testWidgets('a scam post warns before its link opens', (tester) async {
    await pumpCard(
      tester,
      view(
        text: 'Free phone https://free-prize.example.net/claim',
        story: storySummary(
          status: StoryStatus.STORY_STATUS_SCAM_WARNING,
          published: 1,
        ),
      ),
    );
    expect(
      find.text('⚠ Scam / Fake Promo · Read Before Clicking'),
      findsOneWidget,
    );
    await tester.tap(find.byType(PostLinkPreview));
    await tester.pumpAndSettle();
    expect(find.text('Read before you open this link'), findsOneWidget);
    // The clean root domain in bold, the full host under it.
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('scam-dialog-root-domain')))
          .data,
      'example.net',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('scam-dialog-full-host')))
          .data,
      'free-prize.example.net',
    );
    await tester.tap(find.byKey(const ValueKey('scam-dialog-back')));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(find.byType(PostLinkPreview));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scam-dialog-open')));
    await tester.pumpAndSettle();
    expect(opened.single.host, 'free-prize.example.net');
  });

  testWidgets('a quote of a scam post shows its pill and warns on its link', (
    tester,
  ) async {
    final scam = storySummary(
      status: StoryStatus.STORY_STATUS_SCAM_WARNING,
      published: 1,
    );
    final quote = pb.PostView(
      post: pb.Post(
        postId: '0000000000000000003',
        kind: PostKind.POST_KIND_QUOTE,
        text: 'lol look at this',
        author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
        embedded: pb.EmbeddedPost(
          postId: '0000000000000000001',
          text: 'Free phone https://free-prize.example.net/claim',
          author: common.AuthorSnapshot(userId: 'u2', handle: 'bob'),
          story: scam,
        ),
      ),
    );
    await pumpCard(tester, quote);
    // The quoted post's red pill rides on the embed.
    expect(find.byKey(const ValueKey('embed-full-story-pill')), findsOneWidget);
    expect(
      find.text('⚠ Scam / Fake Promo · Read Before Clicking'),
      findsOneWidget,
    );
    // Its link preview is intercepted by the warning, read through the
    // quoted post.
    await tester.tap(find.byType(PostLinkPreview));
    await tester.pumpAndSettle();
    expect(find.text('Read before you open this link'), findsOneWidget);
    // The warning shows its own words and reads no community notes.
    expect(repo.postIds, isEmpty);
    await tester.tap(find.byKey(const ValueKey('scam-dialog-back')));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(find.byType(PostLinkPreview));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scam-dialog-open')));
    await tester.pumpAndSettle();
    expect(opened.single.host, 'free-prize.example.net');
  });

  testWidgets('a quote of a plain post adds no story widgets', (tester) async {
    await pumpCard(
      tester,
      pb.PostView(
        post: pb.Post(
          postId: '0000000000000000003',
          kind: PostKind.POST_KIND_QUOTE,
          text: 'quoting',
          author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
          embedded: pb.EmbeddedPost(
            postId: '0000000000000000001',
            text: 'see https://news.example.com/a',
            author: common.AuthorSnapshot(userId: 'u2', handle: 'bob'),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('embed-full-story-pill')), findsNothing);
    await tester.tap(find.byType(PostLinkPreview));
    await tester.pumpAndSettle();
    expect(find.text('Read before you open this link'), findsNothing);
    expect(opened.single.host, 'news.example.com');
  });

  group('the action row button', () {
    PostActions row() => PostActions(
      onReply: () {},
      onRepost: () {},
      onLike: () {},
      onBookmark: () {},
      onShare: () {},
    );
    final button = find.byKey(const ValueKey('full-story-action'));

    testWidgets('no story: a quiet book that opens the quick form, and no '
        'second entry in the menu', (tester) async {
      await pumpCard(tester, view(), actions: row());
      expect(findStoryTooltip('Add Full Story'), findsOneWidget);
      expect(find.byKey(const ValueKey('full-story-dot')), findsNothing);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Add Full Story'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(QuickFullStorySheet), findsOneWidget);
    });

    testWidgets('notes in review: a dot, and a tap goes straight to rating', (
      tester,
    ) async {
      repo.detail = StoryDetail(
        summary: storySummary(published: 0, pending: 1, title: ''),
        published: const [],
        pending: [storyNode('n1', summary: 'Filmed in 2019.')],
      );
      final v = view(story: storySummary(published: 0, pending: 1, title: ''));
      await pumpCard(tester, v, actions: row());
      expect(findStoryTooltip('Review Full Story'), findsOneWidget);
      final dot = find.byKey(const ValueKey('full-story-dot'));
      expect(tester.getSize(dot), const Size.square(7));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Filmed in 2019.'), findsOneWidget);
    });

    testWidgets('an account too new to rate is asked to add, not to review', (
      tester,
    ) async {
      final v = view(story: storySummary(published: 0, pending: 1, title: ''));
      await pumpCard(
        tester,
        v,
        actions: row(),
        accountAge: const Duration(days: 8),
      );
      expect(findStoryTooltip('Add Full Story'), findsOneWidget);
      expect(find.byKey(const ValueKey('full-story-dot')), findsNothing);
    });

    testWidgets('published context: one pill, in the row, that opens the '
        'timeline', (tester) async {
      await pumpCard(tester, view(story: storySummary()), actions: row());
      expect(findStoryTooltip('Read Full Story'), findsOneWidget);
      expect(find.byKey(const ValueKey('full-story-pill')), findsNothing);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
    });

    testWidgets('a scam warning keeps its red pill and has no button', (
      tester,
    ) async {
      final scam = storySummary(status: StoryStatus.STORY_STATUS_SCAM_WARNING);
      await pumpCard(tester, view(story: scam), actions: row());
      expect(button, findsNothing);
      expect(find.byKey(const ValueKey('full-story-pill')), findsOneWidget);
    });

    testWidgets('a repost adds and reads through its original', (tester) async {
      final repost = pb.PostView(
        post: pb.Post(
          postId: '0000000000000000002',
          kind: PostKind.POST_KIND_REPOST,
          author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
          embedded: pb.EmbeddedPost(
            postId: '0000000000000000001',
            text: 'original',
            author: common.AuthorSnapshot(userId: 'u2', handle: 'bob'),
          ),
        ),
      );
      await pumpCard(tester, repost, actions: row());
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('quick-story-reason-oldClip')),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('quick-story-summary')),
        'Filmed in 2019, not now.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
      await tester.pumpAndSettle();
      expect(repo.adds.single['postId'], '0000000000000000001');
    });

    testWidgets('replies stay calm: a button only where there is context, the '
        'menu elsewhere', (tester) async {
      await pumpCard(tester, view(), actions: row(), inConversation: true);
      expect(button, findsNothing);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Add Full Story'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpCard(
        tester,
        view(story: storySummary()),
        actions: row(),
        inConversation: true,
      );
      expect(button, findsOneWidget);
    });

    testWidgets('flag off: no button', (tester) async {
      await pumpCard(tester, view(), actions: row(), flags: const {'posts'});
      expect(button, findsNothing);
    });

    for (final inConversation in [false, true]) {
      for (final width in const [320.0, 360.0, 390.0, 600.0, 1280.0]) {
        testWidgets('${inConversation ? 'a reply' : 'a feed row'} at $width: '
            'nothing overflows, and the row stays on one line from 360', (
          tester,
        ) async {
          await pumpCard(
            tester,
            view(story: storySummary()),
            actions: row(),
            width: width,
            inConversation: inConversation,
          );
          expect(tester.takeException(), isNull);
          final bar = tester.getRect(find.byType(PostActionBar));
          final pill = tester.getRect(button);
          expect(pill.right, lessThanOrEqualTo(width));
          if (width >= 360) expect(bar.height, lessThanOrEqualTo(48));
        });
      }
    }

    testWidgets('large text on a phone: nothing overflows', (tester) async {
      await pumpCard(
        tester,
        view(story: storySummary()),
        actions: row(),
        width: 360,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(button, findsOneWidget);
    });
  });
}
