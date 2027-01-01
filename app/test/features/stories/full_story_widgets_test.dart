import '../../support/helpers/app_fonts.dart';
import '../../support/helpers/dz_finders.dart';

import 'dart:async';

import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/widgets/quick_full_story_sheet.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_pill.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_sheet.dart';
import 'package:dzeroth/features/stories/presentation/widgets/story_guards.dart';
import 'package:dzeroth/features/stories/presentation/widgets/story_rating_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_text_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import 'fake_stories_repository.dart';

FakeStoriesRepository _repo({StoryType type = StoryType.STORY_TYPE_EVENT}) =>
    FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(type: type),
        published: [
          storyNode(
            'p1',
            status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
            summary: 'Filmed in 2019, not this week.',
            helpful: 6,
          ),
          storyNode(
            'p2',
            phase: StoryPhase.STORY_PHASE_AFTER,
            status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
            summary: 'The city repaired it in 2020.',
          ),
        ],
        pending: [storyNode('n1', summary: 'Another angle of the clip.')],
      ),
    );

/// A button that runs [onTap] with a context under the app's messenger.
Widget _host(void Function(BuildContext) onTap) => MaterialApp(
  theme: appLightTheme,
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => onTap(context),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  // Whether the rating words fit depends on their real widths.
  setUpAll(loadAppFonts);

  testWidgets('pill colours and words follow the status', (tester) async {
    var taps = 0;
    Future<void> pump(pb.StorySummary s) => tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: FullStoryPill(summary: s, onTap: () => taps++),
        ),
      ),
    );

    await pump(storySummary(status: StoryStatus.STORY_STATUS_VERIFIED));
    expect(find.text('Full Story · Outcome added'), findsOneWidget);
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    final verified = tester.widget<Material>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('full-story-pill')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(verified.color, AppPalette.tealSurfaceLight);

    await pump(storySummary());
    expect(find.text('Full Story · Developing'), findsOneWidget);
    expect(findDz(DzIcons.clock), findsOneWidget);

    await pump(storySummary(status: StoryStatus.STORY_STATUS_DISPUTED));
    expect(find.text('Full Story · Disputed'), findsOneWidget);
    expect(findDz(DzIcons.mail), findsOneWidget);
    final disputed = tester.widget<Material>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('full-story-pill')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(disputed.color, AppPalette.disputedSurfaceLight);

    await pump(storySummary(status: StoryStatus.STORY_STATUS_SCAM_WARNING));
    expect(
      find.text('⚠ Scam / Fake Promo · Read Before Clicking'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('full-story-pill')));
    expect(taps, 1);

    expect(FullStoryPill.visibleFor(storySummary(published: 0)), isFalse);
    expect(
      FullStoryPill.visibleFor(
        storySummary(
          published: 0,
          status: StoryStatus.STORY_STATUS_SCAM_WARNING,
        ),
      ),
      isTrue,
    );
  });

  testWidgets('the pill takes taps across a 48 dp target', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: Center(
            child: FullStoryPill(summary: storySummary(), onTap: () => taps++),
          ),
        ),
      ),
    );
    final target = tester.getRect(
      find.byKey(const ValueKey('full-story-pill-target')),
    );
    final pill = tester.getRect(find.byKey(const ValueKey('full-story-pill')));
    expect(target.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
    expect(pill.height, AppSpacing.minTapTarget - 2 * FullStoryPill.hitSlop);
    // Just above the drawn pill still opens it.
    await tester.tapAt(Offset(pill.center.dx, pill.top - 3));
    expect(taps, 1);
  });

  testWidgets('the sheet shows note shapes while it loads', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo()..loadGate = Completer<void>();
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('story-loading')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    repo.loadGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-loading')), findsNothing);
    expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
  });

  testWidgets('offline: the sheet says so, then a retry loads and a vote '
      'counts', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo()
      ..loadError = const NetworkException('Check your connection.');
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load the full story."), findsOneWidget);

    repo.loadError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Filmed in 2019, not this week.'), findsOneWidget);
    expect(repo.gets, 2);

    final helpful = find.byKey(
      ValueKey('vote-${StoryVote.STORY_VOTE_HELPFUL.name}-n1'),
    );
    await tester.ensureVisible(helpful);
    await tester.pumpAndSettle();
    await tester.tap(helpful);
    await tester.pumpAndSettle();
    expect(repo.votes, [('n1', StoryVote.STORY_VOTE_HELPFUL)]);
    expect(repo.postIds, everyElement('post1'));
  });

  testWidgets('a long title and a long host fit a 320 dp screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 2, 640 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final long = storySummary(title: 'A very long story title ' * 7);
    final repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: long,
        published: [
          storyNode('p1', status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED)
            ..sourceDomain =
                'a-really-long-subdomain-name.of-a-news-site.example.org',
        ],
        pending: const [],
      ),
    );
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: long,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final heading = tester.widget<Text>(
      find.byKey(const ValueKey('story-heading')),
    );
    expect(heading.maxLines, 3);
    expect(
      tester.getRect(find.byKey(const ValueKey('story-source-p1'))).right,
      lessThanOrEqualTo(320),
    );
  });

  testWidgets('one list: published notes, then the ones to rate; a vote and '
      'a new note', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo();
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final tops = [
      for (final text in [
        'Context',
        'Filmed in 2019, not this week.',
        'The city repaired it in 2020.',
        'Waiting for ratings',
        'Another angle of the clip.',
      ])
        tester.getTopLeft(find.text(text)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(find.byType(TabBarView), findsNothing);
    for (final gone in ['BEFORE', 'AFTER', 'Timeline']) {
      expect(find.textContaining(gone), findsNothing, reason: gone);
    }
    expect(find.text('example.org'), findsNWidgets(3));
    // No zero counts, as in the feed.
    final n1 = find.byKey(const ValueKey('story-node-n1'));
    Finder inN1(String text) =>
        find.descendant(of: n1, matching: find.text(text));
    expect(inN1('Helpful'), findsOneWidget);
    expect(inN1('Not helpful'), findsOneWidget);
    expect(inN1('Not needed'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('story-node-p1')),
        matching: find.text('Not needed'),
      ),
      findsNothing,
      reason: 'people already found a published note needed',
    );

    await tester.ensureVisible(inN1('Helpful'));
    await tester.pumpAndSettle();
    await tester.tap(inN1('Helpful'));
    await tester.pumpAndSettle();
    expect(inN1('Helpful 1'), findsOneWidget);
    expect(repo.votes.single.$2, StoryVote.STORY_VOTE_HELPFUL);

    await tester.tap(find.byKey(const ValueKey('full-story-add')));
    await tester.pumpAndSettle();
    expect(find.byType(QuickFullStorySheet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-story-reason-oldClip')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-summary')),
      'The city repaired it the next year.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-url')),
      'https://example.org/repair',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pumpAndSettle();
    expect(find.byType(QuickFullStorySheet), findsNothing);
    expect(repo.adds.single['phase'], StoryPhase.STORY_PHASE_BEFORE);
    expect(repo.adds.single['storyId'], 's1');
    final own = find.text('Others rate your note.');
    expect(own.hitTestable(), findsOneWidget, reason: 'scrolled into view');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('story-node-new')),
        matching: find.text('Helpful'),
      ),
      findsNothing,
      reason: 'nobody rates their own note',
    );
  });

  testWidgets('a note says why it was added, who wrote it and when', (
    tester,
  ) async {
    final now = DateTime.now();
    final repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: [
          storyNode('p1', status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED)
            ..reason = StoryReason.STORY_REASON_OLD_CLIP
            ..author = common.AuthorSnapshot(
              userId: 'u7',
              handle: 'asha',
              displayName: 'Asha',
            )
            ..createdAt = Timestamp.fromDateTime(
              now.subtract(const Duration(days: 2)),
            ),
        ],
        pending: [
          storyNode('n1', summary: 'Nobody was on the bridge.')
            ..reason = StoryReason.STORY_REASON_MISLEADING
            ..clearSourceUrl()
            ..clearSourceDomain()
            ..createdAt = Timestamp.fromDateTime(
              now.subtract(const Duration(hours: 11)),
            ),
        ],
      ),
    );
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
          now: now,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final text in [
      'Asha',
      '@asha',
      '2d',
      'Old clip',
      'Community member',
      '11h',
      'Misleading',
      'No link attached',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  for (final (width, scale, label) in const [
    (390.0, 1.0, 'one line with words'),
    (320.0, 1.0, 'one line of glyphs and counts'),
    (390.0, 2.0, 'large text keeps its words'),
  ]) {
    testWidgets('rating at $width dp, text x$scale: $label', (tester) async {
      final node = storyNode('n1', helpful: 12)
        ..unhelpfulCount = 11
        ..noContextNeededCount = 2;
      final rated = <StoryVote>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 800),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: StoryRatingRow(node: node, onRate: rated.add),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final words = width > 320;
      expect(find.text('Helpful 12'), words ? findsOneWidget : findsNothing);
      expect(find.text('12'), words ? findsNothing : findsOneWidget);
      // Spoken in full whatever is drawn.
      expect(find.bySemanticsLabel('Rate Helpful, 12 votes'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Rate No context needed, 2 votes'),
        findsOneWidget,
      );
      final tops = {
        for (final v in StoryVote.values.skip(1))
          tester.getTopLeft(find.byKey(ValueKey('vote-${v.name}-n1'))).dy,
      };
      expect(tops.length, scale > 1 ? greaterThan(1) : 1);
      await tester.tap(
        find.byKey(
          ValueKey('vote-${StoryVote.STORY_VOTE_NO_CONTEXT_NEEDED.name}-n1'),
        ),
      );
      expect(rated, [StoryVote.STORY_VOTE_NO_CONTEXT_NEEDED]);
    });
  }

  testWidgets('reporting a note asks first and buttons are full size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo();
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    Future<void> report() async {
      await tester.tap(find.byKey(const ValueKey('story-more-p1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('story-report-p1')));
      await tester.pumpAndSettle();
    }

    await report();
    expect(find.text('Report this note?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report-note-cancel')));
    await tester.pumpAndSettle();
    expect(repo.reports, isEmpty);

    await report();
    await tester.tap(find.byKey(const ValueKey('report-note-confirm')));
    await tester.pumpAndSettle();
    expect(repo.reports, ['p1']);
    expect(repo.postIds.last, 'post1');

    expect(find.text('Reported'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-more-p1')), findsNothing);
    final vote = find.byKey(
      ValueKey('vote-${StoryVote.STORY_VOTE_HELPFUL.name}-n1'),
    );
    expect(
      tester.getSemantics(vote).rect.height,
      greaterThanOrEqualTo(AppSpacing.minTapTarget),
    );
    expect(
      tester.getSemantics(vote),
      isSemantics(label: 'Rate Helpful, 0 votes', isButton: true),
    );
  });

  testWidgets('a pending note\'s source asks first: nobody reviewed it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo();
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('story-source-n1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('story-source-n1')));
    await tester.pumpAndSettle();
    expect(find.text('This source has not been reviewed yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unreviewed-source-back')));
    await tester.pumpAndSettle();
    expect(find.text('This source has not been reviewed yet'), findsNothing);
  });

  testWidgets('a look-alike source is flagged and asks first, even published', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: [
          storyNode(
              'p1',
              status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
              summary: 'Filmed in 2019, not this week.',
              helpful: 6,
            )
            ..sourceUrl = 'https://xn--e1awd7f.com/report'
            ..sourceDomain = 'xn--e1awd7f.com',
        ],
        pending: const [],
      ),
    );
    await tester.pumpWidget(
      _host(
        (c) => showFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          summary: repo.detail.summary,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('story-source-lookalike-p1')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('story-source-p1')));
    await tester.pumpAndSettle();
    expect(find.text('This address can imitate another site'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lookalike-source-back')));
    await tester.pumpAndSettle();
    expect(find.text('This address can imitate another site'), findsNothing);
  });

  testWidgets('the form checks the link and shows the server message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo()
      ..addError = const ValidationException(
        'Link shorteners are not accepted. Paste the full link.',
      );
    pb.AddStoryNodeResponse? result;
    await tester.pumpWidget(
      _host((c) async {
        result = await showQuickFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
        );
      }),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('quick-story-reason-scamOrFake')),
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-summary')),
      'x' * 300,
    );
    await tester.pump();
    expect(find.text('280 / 280'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('quick-story-url')),
      'not a link',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pump();
    expect(
      find.text('Paste a full link starting with https:// or http://'),
      findsOneWidget,
    );
    expect(repo.adds, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('quick-story-url')),
      'https://bit.ly/abc',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('Link shorteners are not accepted. Paste the full link.'),
      findsOneWidget,
    );
    expect(result, isNull);
  });

  testWidgets('a retry reuses the key and a refused field shows under it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo()
      ..addError = const NetworkException('Check your connection.');
    await tester.pumpWidget(
      _host(
        (c) => showQuickFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          story: storySummary(),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-story-reason-oldClip')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-summary')),
      'The clip is from 2019.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-url')),
      'https://news.example.com/bridge',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Check your connection.'), findsOneWidget);

    repo.addError = const ValidationException(
      "We couldn't open this link.",
      field: 'source_url',
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pumpAndSettle();
    expect(repo.adds, hasLength(2));
    expect(repo.adds[0]['idempotencyKey'], isNotNull);
    expect(repo.adds[1]['idempotencyKey'], repo.adds[0]['idempotencyKey']);
    final url = tester.widget<AppTextField>(
      find.byKey(const ValueKey('quick-story-url')),
    );
    expect(url.error, "We couldn't open this link.");
  });

  testWidgets('an edited note is sent with a fresh key', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = _repo()
      ..addError = const NetworkException('Check your connection.');
    await tester.pumpWidget(
      _host(
        (c) => showQuickFullStorySheet(
          c,
          repository: repo,
          postId: 'post1',
          story: storySummary(),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-story-reason-oldClip')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-summary')),
      'The clip is from 2019.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-url')),
      'https://news.example.com/bridge',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-summary')),
      'The clip is from March 2019.',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-submit')));
    await tester.pumpAndSettle();
    expect(repo.adds, hasLength(2));
    expect(
      repo.adds[1]['idempotencyKey'],
      isNot(repo.adds[0]['idempotencyKey']),
    );
  });

  testWidgets('a scam link asks first and shows only the team\'s words', (
    tester,
  ) async {
    final repo = _repo();
    bool? open;
    await tester.pumpWidget(
      _host((c) async {
        open = await confirmScamLink(
          c,
          repository: repo,
          postId: 'post1',
          summary: storySummary(status: StoryStatus.STORY_STATUS_SCAM_WARNING),
          uri: Uri.parse('https://free-prize.example.net/claim'),
        );
      }),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Read before you open this link'), findsOneWidget);
    expect(find.textContaining('free-prize.example.net'), findsOneWidget);
    // Full Story audit P1-2: the warning shows the approved title, never a
    // community note (which could argue the scam is legitimate).
    expect(find.byKey(const ValueKey('scam-dialog-title')), findsOneWidget);
    expect(find.text('The city repaired it in 2020.'), findsNothing);
    expect(find.text('Filmed in 2019, not this week.'), findsNothing);
    expect(repo.postIds, isEmpty);
    await tester.tap(find.byKey(const ValueKey('scam-dialog-back')));
    await tester.pumpAndSettle();
    expect(open, isFalse);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scam-dialog-open')));
    await tester.pumpAndSettle();
    expect(open, isTrue);
  });

  testWidgets('sharing a developing story offers to read it first', (
    tester,
  ) async {
    var reads = 0;
    await tester.pumpWidget(
      _host(
        (c) => offerFullStoryBeforeShare(
          c,
          summary: storySummary(),
          onRead: () => reads++,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    expect(find.text(kStoryStillDevelopingPrompt), findsOneWidget);
    expect(
      kStoryStillDevelopingPrompt,
      'Context is still developing. Read Full Story first?',
    );
    await tester.tap(find.text('Read'));
    expect(reads, 1);

    expect(
      FullStoryShareGuard.applies(
        storySummary(status: StoryStatus.STORY_STATUS_VERIFIED),
      ),
      isFalse,
    );
    expect(FullStoryShareGuard.applies(storySummary(published: 0)), isFalse);
  });
}
