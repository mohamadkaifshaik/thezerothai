import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/widgets/quick_full_story_sheet.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_text_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_stories_repository.dart';

void main() {
  late FakeStoriesRepository repo;
  setUp(
    () => repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(published: 0),
        published: const [],
        pending: const [],
      ),
    ),
  );

  Future<void> pump(
    WidgetTester tester, {
    pb.StorySummary? story,
    bool showPoints = false,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: QuickFullStorySheet(
            repository: repo,
            postId: 'post1',
            story: story,
            showPoints: showPoints,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  final summary = find.byKey(const ValueKey('quick-story-summary'));
  final submit = find.byKey(const ValueKey('quick-story-submit'));
  bool enabled(WidgetTester tester) =>
      tester.widget<AppPillButton>(submit).onPressed != null;

  Future<void> send(WidgetTester tester) async {
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
  }

  testWidgets('a reason and 15 characters are enough', (tester) async {
    await pump(tester);
    expect(
      tester.widget<EditableText>(find.byType(EditableText).first).focusNode,
      isA<FocusNode>().having((n) => n.hasFocus, 'has focus', isTrue),
      reason: 'the explanation is focused from the start',
    );
    expect(enabled(tester), isFalse);
    await tester.enterText(summary, '  ${'a' * 14}  ');
    await tester.pump();
    expect(enabled(tester), isFalse);
    await tester.enterText(summary, 'a' * 15);
    await tester.pump();
    expect(enabled(tester), isTrue);
    await send(tester);
    expect(repo.adds.single, containsPair('title', ''));
    expect(repo.adds.single, containsPair('sourceUrl', ''));
    expect(repo.adds.single, containsPair('showAuthor', false));
    expect(
      repo.adds.single,
      containsPair('reason', StoryReason.STORY_REASON_MISSING_CONTEXT),
    );
  });

  const mapping = {
    'missingContext': (
      StoryType.STORY_TYPE_EVENT,
      StoryPhase.STORY_PHASE_AFTER,
    ),
    'oldClip': (StoryType.STORY_TYPE_EVENT, StoryPhase.STORY_PHASE_BEFORE),
    'misleading': (StoryType.STORY_TYPE_CLAIM, StoryPhase.STORY_PHASE_BEFORE),
    'editedOrAi': (StoryType.STORY_TYPE_CLAIM, StoryPhase.STORY_PHASE_BEFORE),
    'scamOrFake': (StoryType.STORY_TYPE_CLAIM, StoryPhase.STORY_PHASE_AFTER),
    'laterUpdate': (StoryType.STORY_TYPE_EVENT, StoryPhase.STORY_PHASE_AFTER),
  };
  for (final MapEntry(key: name, value: (type, phase)) in mapping.entries) {
    testWidgets('$name settles the type and the place', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(ValueKey('quick-story-reason-$name')));
      await tester.enterText(summary, 'The clip is from 2019.');
      await tester.pump();
      await send(tester);
      expect(repo.adds.single, containsPair('type', type));
      expect(repo.adds.single, containsPair('phase', phase));
    });
  }

  testWidgets('the options change the title, type and place', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('quick-story-title')), findsNothing);
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-options')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-options')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quick-story-title')),
      'Bridge clip',
    );
    await tester.enterText(summary, 'The clip is from 2019.');
    await tester.pump();
    await tester.ensureVisible(find.text('Claim'));
    await tester.tap(find.text('Claim'));
    await tester.pump();
    await tester.ensureVisible(find.text('Original source'));
    await tester.tap(find.text('Original source'));
    await tester.pump();
    await send(tester);
    expect(repo.adds.single, containsPair('title', 'Bridge clip'));
    expect(repo.adds.single, containsPair('type', StoryType.STORY_TYPE_CLAIM));
    expect(
      repo.adds.single,
      containsPair('phase', StoryPhase.STORY_PHASE_BEFORE),
    );
  });

  testWidgets('a post with a story keeps its title and type', (tester) async {
    await pump(tester, story: storySummary());
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-story-options')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-story-options')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-story-title')), findsNothing);
    expect(find.byKey(const ValueKey('quick-story-type')), findsNothing);
    expect(find.byKey(const ValueKey('quick-story-phase')), findsOneWidget);
  });

  testWidgets('Paste fills the link, or says why not', (tester) async {
    String? clipboard = 'https://news.example.com/2019 ';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': ?clipboard} : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pump(tester);
    final url = find.byKey(const ValueKey('quick-story-url'));
    Future<AppTextField> paste() async {
      await tester.tap(find.byKey(const ValueKey('quick-story-paste')));
      await tester.pumpAndSettle();
      return tester.widget<AppTextField>(url);
    }

    var field = await paste();
    expect(field.controller!.text, 'https://news.example.com/2019');
    expect(field.error, isNull);
    clipboard = 'just words';
    field = await paste();
    expect(field.error, 'Paste a full link starting with https:// or http://');
    clipboard = '';
    field = await paste();
    expect(field.error, 'There is no link to paste.');
  });

  testWidgets('the name is off until it is asked for', (tester) async {
    await pump(tester);
    expect(
      find.text('Shown as "Context by a community member".'),
      findsOneWidget,
    );
    await tester.enterText(summary, 'The clip is from 2019.');
    final name = find.byKey(const ValueKey('quick-story-show-name'));
    await tester.ensureVisible(name);
    await tester.tap(name);
    await tester.pump();
    expect(find.text('Your name shows once the note is live.'), findsOneWidget);
    await send(tester);
    expect(repo.adds.single, containsPair('showAuthor', true));
  });

  testWidgets('points are promised only with rewards on', (tester) async {
    const promise =
        'Earns +10 Context Points (+15 with source link) if rated helpful.';
    await pump(tester);
    expect(find.text(promise), findsNothing);
    await pump(tester, showPoints: true);
    expect(find.text(promise), findsOneWidget);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 740), 2.0),
    (Size(1280, 800), 1.0),
  ]) {
    testWidgets('fits ${size.width} dp at text scale $scale', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, size: size, textScale: scale, showPoints: true);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(const ValueKey('quick-story-options')),
      );
      await tester.tap(find.byKey(const ValueKey('quick-story-options')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }
}
