import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/bloc/full_story_cubit.dart';
import 'package:dzeroth/features/stories/presentation/widgets/contributor_badge.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_impact_card.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_sheet.dart';
import 'package:dzeroth/features/stories/presentation/widgets/my_story_notes_sheet.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_stories_repository.dart';

pb.ContributorStats _stats({
  int helpful = 4,
  int rated = 6,
  int? accuracy = 66,
  bool paused = false,
}) => pb.ContributorStats(
  helpfulCount: helpful,
  ratedCount: rated,
  accuracyPercent: accuracy,
  contextPoints: Int64(1250),
  peopleHelped: Int64(12480),
  tier: ContributorTier.CONTRIBUTOR_TIER_CONTRIBUTOR,
  nextTier: ContributorTier.CONTRIBUTOR_TIER_CONTEXT_BUILDER,
  nextTierHelpfulCount: 15,
  nextTierAccuracyPercent: 80,
  tierPaused: paused,
  hasNotes: true,
);

void main() {
  late FakeStoriesRepository repo;
  setUp(
    () => repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: const [],
        pending: const [],
      ),
    ),
  );

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      RepositoryProvider<StoriesRepository>.value(
        value: repo,
        child: MaterialApp(
          theme: appLightTheme,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the impact card', () {
    final card = find.byKey(const ValueKey('full-story-impact'));

    testWidgets('own profile: everything, and the way to the next tier', (
      tester,
    ) async {
      repo.stats[''] = _stats();
      await pump(tester, const FullStoryImpact(userId: 'me', own: true));
      expect(card, findsOneWidget);
      expect(find.text('12,480'), findsOneWidget);
      expect(find.text('people helped'), findsOneWidget);
      expect(find.text('66%'), findsOneWidget);
      expect(
        find.text('4 of 15 helpful notes · Accuracy 66%, needs 80%'),
        findsOneWidget,
      );
      expect(find.text('View stories >'), findsOneWidget);
    });

    testWidgets('another profile: no tier progress and no list', (
      tester,
    ) async {
      repo.stats['other'] = _stats();
      await pump(tester, const FullStoryImpact(userId: 'other', own: false));
      expect(card, findsOneWidget);
      expect(find.textContaining('Next:'), findsNothing);
      expect(find.text('View stories >'), findsNothing);
    });

    testWidgets('accuracy waits for five rated notes', (tester) async {
      repo.stats[''] = _stats(helpful: 1, rated: 1, accuracy: null);
      await pump(tester, const FullStoryImpact(userId: 'me', own: true));
      expect(find.text('–'), findsOneWidget);
      expect(
        find.text('1 of 15 helpful notes · Needs 80% accuracy'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Accuracy, shown after 5 rated notes'),
        findsOneWidget,
      );
    });

    testWidgets('a tier on hold says so', (tester) async {
      repo.stats[''] = _stats(paused: true);
      await pump(tester, const FullStoryImpact(userId: 'me', own: true));
      expect(find.textContaining('on hold'), findsOneWidget);
    });

    testWidgets('no notes: an invitation on the own profile, nothing on '
        "another's", (tester) async {
      await pump(tester, const FullStoryImpact(userId: 'me', own: true));
      expect(
        find.byKey(const ValueKey('full-story-invitation')),
        findsOneWidget,
      );
      await pump(tester, const FullStoryImpact(userId: 'other', own: false));
      expect(card, findsNothing);
      expect(find.byKey(const ValueKey('full-story-invitation')), findsNothing);
    });

    testWidgets('a failed read leaves the profile alone', (tester) async {
      repo.statsError = const NetworkException('offline');
      await pump(tester, const FullStoryImpact(userId: 'me', own: true));
      expect(tester.takeException(), isNull);
      expect(card, findsNothing);
      expect(find.byKey(const ValueKey('full-story-invitation')), findsNothing);
    });
  });

  testWidgets('no tier is called verified or wears a check mark', (
    tester,
  ) async {
    for (final tier in ContributorTier.values) {
      expect(
        contributorTierLabel(tier).toLowerCase(),
        isNot(contains('verif')),
      );
      await pump(tester, ContributorBadge(tier: tier));
      expect(find.byIcon(Icons.verified_rounded), findsNothing);
    }
    expect(
      contributorTierLabel(
        ContributorTier.CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR,
      ),
      'Trusted Contributor',
    );
  });

  pb.StoryNode live(String id, {bool named = false, bool linked = true}) {
    final n = storyNode(
      id,
      status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
    );
    if (!linked) {
      n
        ..clearSourceUrl()
        ..clearSourceDomain();
    }
    if (named) {
      n
        ..author = common.AuthorSnapshot(userId: 'u7', handle: 'asha')
        ..authorTier = ContributorTier.CONTRIBUTOR_TIER_CONTEXT_BUILDER;
    }
    return n;
  }

  testWidgets('a note says who it is from and whether it cites something', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    repo.detail = StoryDetail(
      summary: storySummary(),
      published: [live('p1', named: true), live('p2', linked: false)],
      pending: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: BlocProvider(
            create: (_) =>
                FullStoryCubit(repository: repo, postId: 'post1', storyId: 's1')
                  ..load(),
            child: FullStorySheet(repository: repo, postId: 'post1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Context by @asha'), findsOneWidget);
    expect(find.text('Context Builder'), findsOneWidget);
    expect(find.text('Context by a community member'), findsOneWidget);
    expect(find.text('Source linked'), findsOneWidget);
    expect(find.text('No link attached'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-source-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('story-source-p2')), findsNothing);
  });

  test('an open of a published timeline is told once, and only when asked '
      'to', () async {
    FullStoryCubit cubit({bool record = true}) => FullStoryCubit(
      repository: repo,
      postId: 'post1',
      storyId: 's1',
      recordReads: record,
    );
    await cubit().load();
    expect(repo.reads, isEmpty, reason: 'nothing published');
    repo.detail = StoryDetail(
      summary: storySummary(),
      published: [live('p1')],
      pending: const [],
    );
    await cubit(record: false).load();
    expect(repo.reads, isEmpty);
    final c = cubit();
    await c.load();
    await c.load();
    expect(repo.reads, [('post1', 's1')]);
  });

  group('my notes', () {
    pb.MyStoryNode mine(String id, StoryNodeStatus status, {int points = 0}) =>
        pb.MyStoryNode(
          node: storyNode(id, status: status, summary: 'Note $id'),
          postId: 'post-$id',
          contextPoints: points,
        );

    testWidgets('each says where it stands; the next page follows; a tap '
        'opens the post', (tester) async {
      repo.myPages[''] = pb.ListMyStoryNodesResponse(
        nodes: [
          mine('1', StoryNodeStatus.STORY_NODE_STATUS_PENDING),
          mine('2', StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED, points: 15),
        ],
        nextPageToken: '2',
      );
      repo.myPages['2'] = pb.ListMyStoryNodesResponse(
        nodes: [mine('3', StoryNodeStatus.STORY_NODE_STATUS_REJECTED)],
      );
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: MyStoryNotes(repository: repo, onOpenPost: opened.add),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('In review'), findsOneWidget);
      expect(find.textContaining('Live · +15 points'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not published'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('my-note-2')));
      expect(opened, ['post-2']);
    });

    testWidgets('a failure offers a retry', (tester) async {
      repo.myNodesError = const NetworkException('offline');
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: MyStoryNotes(repository: repo, onOpenPost: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      repo.myNodesError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text("You haven't added any context yet."), findsOneWidget);
    });
  });
}
