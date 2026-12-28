import 'package:dzeroth/features/stories/domain/full_story_action.dart';
import 'package:dzeroth/features/stories/presentation/widgets/full_story_action_button.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/post/card/post_action_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/rigs/theme_harness.dart';
import 'fake_stories_repository.dart';

void main() {
  FullStoryAction action(FullStoryActionState state, [VoidCallback? onTap]) =>
      FullStoryAction(state: state, onPressed: onTap ?? () {});

  test('the state follows the story and whether the viewer can rate', () {
    FullStoryActionState? of(story, {bool canRate = true}) =>
        fullStoryActionState(story, canRate: canRate);
    expect(of(null), FullStoryActionState.none);
    expect(of(storySummary(published: 0)), FullStoryActionState.none);
    expect(
      of(storySummary(published: 0, pending: 2)),
      FullStoryActionState.pending,
    );
    expect(
      of(storySummary(published: 0, pending: 2), canRate: false),
      FullStoryActionState.none,
    );
    // Something to read comes before something to rate.
    expect(of(storySummary(pending: 2)), FullStoryActionState.approved);
    expect(
      of(storySummary(status: StoryStatus.STORY_STATUS_DISPUTED)),
      FullStoryActionState.disputed,
    );
    expect(
      of(storySummary(status: StoryStatus.STORY_STATUS_SCAM_WARNING)),
      isNull,
    );
  });

  Future<void> pumpBar(
    WidgetTester tester, {
    required double width,
    FullStoryActionState state = FullStoryActionState.approved,
    int counts = 0,
    int? views,
    Brightness brightness = Brightness.light,
  }) => pumpThemed(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        child: PostActionBar(
          fullStory: action(state),
          replyCount: counts,
          repostCount: counts,
          likeCount: counts,
          viewCount: views,
          actions: PostActions(
            onReply: () {},
            onRepost: () {},
            onLike: () {},
            onBookmark: () {},
            onShare: () {},
          ),
        ),
      ),
    ),
    size: const Size(900, 400),
    brightness: brightness,
  );

  testWidgets('the label shortens to what fits on one line, and the views go '
      'before the row wraps', (tester) async {
    await pumpBar(tester, width: 500);
    expect(find.text('Full Story'), findsOneWidget);
    // The bar of a 360 dp phone (the test font is wider than Inter).
    await pumpBar(tester, width: 328);
    expect(find.text('Story'), findsOneWidget);
    await pumpBar(tester, width: 328, counts: 1);
    expect(find.text('Story'), findsNothing);
    expect(find.text('Full Story'), findsNothing);
    expect(tester.getSize(find.byType(PostActionBar)).height, 44);
    // Whatever is drawn, it is announced in full.
    expect(find.bySemanticsLabel('Read Full Story'), findsOneWidget);
    await pumpBar(tester, width: 328, counts: 1, views: 4200);
    expect(find.text('4.2K'), findsNothing);
    expect(tester.getSize(find.byType(PostActionBar)).height, 44);
    await pumpBar(tester, width: 600, counts: 12, views: 4200);
    expect(find.text('4.2K'), findsOneWidget);
  });

  testWidgets('it stands before Save', (tester) async {
    await pumpBar(tester, width: 500);
    final story = tester.getRect(find.byType(FullStoryActionButton));
    expect(
      story.right,
      lessThanOrEqualTo(tester.getRect(find.bySemanticsLabel('Save')).left + 4),
    );
    expect(
      story.left,
      greaterThan(tester.getRect(find.bySemanticsLabel('Like')).right),
    );
  });

  for (final brightness in Brightness.values) {
    for (final state in FullStoryActionState.values) {
      testWidgets('${state.name} (${brightness.name}): 48 dp target, a label '
          'and readable text', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpBar(tester, width: 500, state: state, brightness: brightness);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        expect(findStoryTooltip(state.tooltip), findsOneWidget);
        semantics.dispose();
      });
    }
  }

  testWidgets('the keyboard reaches it and presses it', (tester) async {
    for (final state in [
      FullStoryActionState.none,
      FullStoryActionState.approved,
    ]) {
      var taps = 0;
      await pumpThemed(
        tester,
        Center(
          child: FullStoryActionButton(action: action(state, () => taps++)),
        ),
        size: const Size(400, 400),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1, reason: state.name);
    }
  });
}
