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
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' show Relationship;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as st;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/embedded_post_card.dart';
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
    bool focal = false,
    double width = 415,
    double textScale = 1,
  }) async {
    final graph = _MockGraphRepository();
    // The opened post offers to follow its author.
    when(() => graph.relationshipFor(any()))
        .thenAnswer((_) async => Relationship());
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
          RepositoryProvider<GraphRepository>.value(value: graph),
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
                  focal: focal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final context = find.byKey(const ValueKey('post-context'));
  final invitation = find.byKey(const ValueKey('post-context-rate'));

  testWidgets('the note most people found helpful stands under the post, and '
      'opens the full story', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCard(tester, view(story: storySummary()));
    expect(find.text('Readers added context'), findsOneWidget);
    expect(find.text('Old clip'), findsOneWidget);
    expect(find.text('This is from 2019, not from this week.'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Readers added context. Old clip. This is from 2019, not from this '
        'week.. Source: example.org. See full story',
      ),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(context);
    await tester.pumpAndSettle();
    expect(find.byType(FullStorySheet), findsOneWidget);
    expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a long note is cut in a list and whole on the opened post', (
    tester,
  ) async {
    final long = storySummary(lead: 'It was filmed somewhere else. ' * 9);
    await pumpCard(tester, view(story: long));
    final note = find.textContaining('It was filmed somewhere else.');
    expect(tester.widget<Text>(note).maxLines, 4);
    await pumpCard(tester, view(story: long), focal: true);
    expect(tester.widget<Text>(note).maxLines, isNull);
  });

  testWidgets('a disputed story says so, and one without a copy of its note '
      'still leads to it', (tester) async {
    await pumpCard(
      tester,
      view(story: storySummary(status: StoryStatus.STORY_STATUS_DISPUTED)),
    );
    expect(find.text('Disputed'), findsOneWidget);
    await pumpCard(tester, view(story: storySummary()..clearLeadNote()));
    expect(find.text('Readers added context'), findsOneWidget);
    await tester.tap(context);
    await tester.pumpAndSettle();
    expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
  });

  testWidgets('before a note is published: one line that asks to rate it, and '
      'never the note itself', (tester) async {
    final waiting = storySummary(published: 0, pending: 1, title: '');
    repo.detail = StoryDetail(
      summary: waiting,
      published: const [],
      pending: [storyNode('n1', summary: 'Filmed in 2019.')],
    );
    await pumpCard(tester, view(story: waiting));
    expect(context, findsNothing);
    expect(
      find.text('A reader added context. Rate it', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Filmed in 2019.'), findsNothing);
    await tester.tap(invitation);
    await tester.pumpAndSettle();
    expect(find.text('Filmed in 2019.'), findsOneWidget);
    // Rated: the line has nothing left to ask.
    await tester.tap(find.byKey(const ValueKey('vote-STORY_VOTE_HELPFUL-n1')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(FullStorySheet), findsNothing);
    expect(invitation, findsNothing);
  });

  testWidgets('the rating that publishes a note puts it under the post', (
    tester,
  ) async {
    final waiting = storySummary(published: 0, pending: 1, title: '');
    repo
      ..detail = StoryDetail(
        summary: waiting,
        published: const [],
        pending: [storyNode('n1', summary: 'Filmed in 2019.')],
      )
      ..voteAnswer = (node) {
        final live = node.deepCopy()
          ..status = StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED;
        repo.detail = StoryDetail(
          summary: storySummary(lead: 'Filmed in 2019.'),
          published: [live],
          pending: const [],
        );
        return st.VoteStoryNodeResponse(node: live, story: repo.detail.summary);
      };
    await pumpCard(tester, view(story: waiting));
    await tester.tap(invitation);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vote-STORY_VOTE_HELPFUL-n1')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(FullStorySheet), findsNothing);
    expect(context, findsOneWidget);
    expect(find.text('Filmed in 2019.'), findsOneWidget);
  });

  testWidgets('several notes waiting are one line, and an account too new to '
      'rate sees none', (tester) async {
    final waiting = storySummary(published: 0, pending: 3, title: '');
    await pumpCard(tester, view(story: waiting));
    expect(
      find.text('Readers added 3 notes. Rate them', findRichText: true),
      findsOneWidget,
    );
    await pumpCard(
      tester,
      view(story: waiting),
      accountAge: const Duration(days: 6),
    );
    expect(invitation, findsNothing);
    expect(context, findsNothing);
  });

  testWidgets('flag off: no context and no menu row', (tester) async {
    await pumpCard(tester, view(story: storySummary()), flags: const {'posts'});
    expect(context, findsNothing);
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
    expect(context, findsNothing);

    await pumpCard(tester, repost(original: storySummary()));
    expect(find.text('This is from 2019, not from this week.'), findsOneWidget);
    await tester.tap(context);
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

  testWidgets('a quote carries the context of the post it quotes, and asks for '
      'no rating', (tester) async {
    pb.PostView quoting(st.StorySummary story) => pb.PostView(
      post: pb.Post(
        postId: '0000000000000000003',
        kind: PostKind.POST_KIND_QUOTE,
        text: 'unbelievable',
        author: common.AuthorSnapshot(userId: 'u1', handle: 'alice'),
        embedded: pb.EmbeddedPost(
          postId: '0000000000000000001',
          text: 'Bridge down this morning',
          author: common.AuthorSnapshot(userId: 'u2', handle: 'bob'),
          story: story,
        ),
      ),
    );
    final semantics = tester.ensureSemantics();
    await pumpCard(tester, quoting(storySummary()));
    expect(
      find.descendant(of: find.byType(EmbeddedPostCard), matching: context),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        RegExp('Quoted post by.*Readers added context. Old clip. This is from'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
    await tester.tap(context);
    await tester.pumpAndSettle();
    expect(repo.postIds.toSet(), {'0000000000000000001'});
    await tester.pumpWidget(const SizedBox());
    await pumpCard(tester, quoting(storySummary(published: 0, pending: 2)));
    expect(context, findsNothing);
    expect(invitation, findsNothing);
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
    expect(context, findsNothing);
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
      expect(find.bySemanticsLabel('Add Full Story'), findsOneWidget);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Add Full Story'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(QuickFullStorySheet), findsOneWidget);
    });

    testWidgets('it adds context whatever the post already has: what there is '
        'to read or rate stands above it', (tester) async {
      for (final story in [
        storySummary(),
        storySummary(published: 0, pending: 1, title: ''),
      ]) {
        await pumpCard(tester, view(story: story), actions: row());
        expect(
          tester
              .getRect(story.publishedNodeCount > 0 ? context : invitation)
              .bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(PostActionBar)).top),
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byType(QuickFullStorySheet), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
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

    testWidgets('replies stay calm: no book, the menu offers it; context still '
        'shows', (tester) async {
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
      expect(button, findsNothing);
      expect(context, findsOneWidget);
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
          expect(bar.right, lessThanOrEqualTo(width));
          expect(tester.getRect(context).right, lessThanOrEqualTo(width));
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
