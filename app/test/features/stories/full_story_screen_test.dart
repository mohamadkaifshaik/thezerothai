import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/full_story_screen.dart';
import 'package:dzeroth/features/stories/presentation/widgets/story_note_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../support/rigs/shells_harness.dart';
import 'fake_stories_repository.dart';

// The Full Story page on the real router: how people find it, and how the
// notes there get the ratings that put them under their posts.

void main() {
  late FakeStoriesRepository repo;

  setUp(() {
    repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: const [],
        pending: const [],
      ),
    );
  });

  pb.NoteToRate note(
    String id, {
    String text = 'Free phones!',
    int media = 0,
  }) => pb.NoteToRate(
    node: storyNode(id, summary: 'Note $id says it is a scam.'),
    storyId: 's$id',
    postId: '000000000000000000$id',
    postAuthor: common.AuthorSnapshot(
      userId: 'u9',
      handle: 'bob',
      displayName: 'Bob',
    ),
    postText: text,
    postMediaCount: media,
  );

  Future<ShellsApp> pump(
    WidgetTester tester, {
    String location = AppRouter.fullStoryPath,
    Set<String> flags = const {'full_story'},
    Duration accountAge = const Duration(days: 30),
    Size size = const Size(390, 844),
  }) => pumpShellsApp(
    tester,
    location: location,
    flags: flags,
    size: size,
    profile: identity.Profile(
      userId: 'uid-1',
      handle: 'alice',
      createdAt: Timestamp.fromDateTime(DateTime.now().subtract(accountAge)),
    ),
    wrap: (app) =>
        RepositoryProvider<StoriesRepository>.value(value: repo, child: app),
  );

  Finder helpful(String id) =>
      find.byKey(ValueKey('vote-STORY_VOTE_HELPFUL-$id'));

  testWidgets('the drawer leads to it, with the feature on', (tester) async {
    repo.toRatePages[''] = pb.ListNotesToRateResponse(notes: [note('1')]);
    final app = await pump(tester, location: AppRouter.homePath);
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shell-fullStory')));
    await tester.pumpAndSettle();
    expect(app.path, AppRouter.fullStoryPath);
    expect(find.text('Note 1 says it is a scam.'), findsOneWidget);
    // With only this feature there are no other pages behind the same menu.
    expect(find.byType(CreatorStudioScreen), findsNothing);
  });

  testWidgets(
    'with the feature off there is no entry, and its link goes home',
    (tester) async {
      final app = await pump(tester, flags: const {});
      expect(app.path, AppRouter.homePath);
      tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shell-fullStory')), findsNothing);
    },
  );

  testWidgets('each note stands under its post; a rating stays in place, and '
      'the one that publishes it says so', (tester) async {
    repo
      ..toRatePages[''] = pb.ListNotesToRateResponse(
        notes: [
          note('1', media: 2),
          note('2', text: '', media: 1),
        ],
      )
      ..voteAnswer = (node) => pb.VoteStoryNodeResponse(
        node: node.deepCopy()
          ..status = StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
      );
    await pump(tester);
    expect(find.text('Free phones!'), findsOneWidget);
    expect(find.text('With 2 photos or videos'), findsOneWidget);
    expect(find.text('1 photo or video'), findsOneWidget);
    expect(find.text('Community member'), findsNWidgets(2));
    await tester.tap(helpful('1'));
    await tester.pumpAndSettle();
    expect(repo.votes, [('1', StoryVote.STORY_VOTE_HELPFUL)]);
    expect(repo.postIds.last, '0000000000000000001');
    expect(
      find.text('Enough people found it helpful. It now shows under the post.'),
      findsOneWidget,
    );
    expect(find.byType(StoryNoteRow), findsNWidgets(2));
    expect(find.text('Helpful 1'), findsOneWidget);
  });

  testWidgets('a refused rating is taken back and explained', (tester) async {
    repo
      ..toRatePages[''] = pb.ListNotesToRateResponse(notes: [note('1')])
      ..voteError = const StateConflictException('node_closed');
    await pump(tester);
    await tester.tap(helpful('1'));
    await tester.pumpAndSettle();
    expect(find.text('Helpful 1'), findsNothing);
    expect(find.text('This note is closed.'), findsOneWidget);
  });

  testWidgets('a reported note stays, marked, and the reader learns what '
      'reports do', (tester) async {
    repo.toRatePages[''] = pb.ListNotesToRateResponse(notes: [note('1')]);
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('story-more-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('story-report-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-note-confirm')));
    await tester.pumpAndSettle();
    expect(repo.reports, ['1']);
    expect(find.text('Reported'), findsOneWidget);
    expect(
      find.text('Thanks. Notes that several people report come down.'),
      findsOneWidget,
    );
  });

  testWidgets('pages follow as the reader scrolls, past empty ones', (
    tester,
  ) async {
    repo
      ..toRatePages[''] = pb.ListNotesToRateResponse(nextPageToken: 'a')
      ..toRatePages['a'] = pb.ListNotesToRateResponse(
        notes: [for (var i = 1; i < 7; i++) note('$i')],
        nextPageToken: 'b',
      )
      ..toRatePages['b'] = pb.ListNotesToRateResponse(notes: [note('7')]);
    await pump(tester);
    expect(find.text('Note 1 says it is a scam.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Note 7 says it is a scam.'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(FullStoryScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Note 7 says it is a scam.'), findsOneWidget);
  });

  testWidgets('nothing to rate, an account too new, and a failed load each say '
      'so', (tester) async {
    await pump(tester);
    expect(find.text('Nothing to rate right now'), findsOneWidget);
    repo.toRatePages[''] = pb.ListNotesToRateResponse(notes: [note('1')]);
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(find.text('Note 1 says it is a scam.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    repo.toRatePages.clear();
    await pump(tester, accountAge: const Duration(days: 2));
    expect(find.text('You can rate notes soon'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    repo.toRateError = const NetworkException('offline');
    await pump(tester);
    expect(find.text("Couldn't load the notes."), findsOneWidget);
    repo.toRateError = null;
    repo.toRatePages[''] = pb.ListNotesToRateResponse(notes: [note('1')]);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Note 1 says it is a scam.'), findsOneWidget);
  });

  testWidgets('your own notes are the second tab, with contributor '
      'recognition on', (tester) async {
    repo.myPages[''] = pb.ListMyStoryNodesResponse(
      nodes: [
        pb.MyStoryNode(
          node: storyNode('m1', summary: 'What I wrote.', mine: true),
          postId: '0000000000000000009',
        ),
      ],
    );
    await pump(tester);
    expect(find.byType(AppTabBar), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, flags: const {'full_story', 'story_rewards'});
    await tester.tap(find.text('Your notes'));
    await tester.pumpAndSettle();
    expect(find.text('What I wrote.'), findsOneWidget);
    expect(find.textContaining('Waiting for ratings'), findsOneWidget);
  });

  for (final width in const [320.0, 600.0, 900.0, 1280.0]) {
    testWidgets('nothing overflows at $width', (tester) async {
      repo.toRatePages[''] = pb.ListNotesToRateResponse(
        notes: [note('1', media: 2), note('2')],
      );
      await pump(tester, size: Size(width, 800));
      expect(tester.takeException(), isNull);
      expect(find.text('Note 1 says it is a scam.'), findsOneWidget);
    });
  }
}
