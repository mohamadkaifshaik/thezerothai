import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/rigs/thread_shell_rig.dart';

// The PostDetail board's reply box: one box at every size. On a phone it
// floats over the page; wider it is a row under the opened post. A tap opens
// it in place, with its tools under the words.

const _phone = Size(390, 844);
const _tablet = Size(820, 1100);
const _desktop = Size(1440, 900);

final Finder _box = find.byKey(const ValueKey('reply-box'));
final Finder _field = find.descendant(
  of: _box,
  matching: find.byType(TextField),
);
final Finder _reply = find.descendant(
  of: _box,
  matching: find.widgetWithText(AppPillButton, 'Reply'),
);

Future<ThreadShellRig> _open(WidgetTester tester, Size size) async {
  final rig = ThreadShellRig(thread: planPostThread());
  await rig.pump(
    tester,
    open: postId(1),
    size: size,
    flags: {...kPlanPostFlags, kFeatureMedia},
  );
  return rig;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('phone, at rest: photo, prompt and Add photo, over the page', (
    tester,
  ) async {
    await _open(tester, _phone);
    final box = tester.getRect(_box);
    expect(box.height, 56);
    expect(box.left, 12);
    expect(box.right, 390 - 12);
    expect(_reply, findsNothing);
    expect(find.byTooltip('Add photo'), findsOneWidget);
    expect(find.byTooltip('Add emoji'), findsNothing);
    expect(find.byTooltip('Expand reply'), findsNothing);
    // The page runs on behind it.
    final page = tester.getRect(find.byType(CustomScrollView));
    expect(page.bottom, greaterThan(box.bottom));
  });

  testWidgets('phone: the last reply scrolls clear of the box', (tester) async {
    await _open(tester, const Size(390, 560));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final last = find.byWidgetPredicate(
      (w) => w is PostCard && w.view.post.postId == postId(3),
    );
    expect(
      tester.getRect(last).bottom,
      lessThanOrEqualTo(tester.getRect(_box).top),
    );
  });

  for (final size in [_tablet, _desktop]) {
    testWidgets('${size.width.toInt()}, at rest: a row under the post with '
        'Add photo and a grey Reply', (tester) async {
      await _open(tester, size);
      expect(
        tester.getSize(
          find.descendant(of: _box, matching: find.byType(AppAvatar)),
        ),
        const Size.square(40),
      );
      // No box of its own in the box.
      expect(tester.widget<TextField>(_field).decoration!.filled, isFalse);
      expect(tester.widget<AppPillButton>(_reply).onPressed, isNull);
      expect(find.byTooltip('Add photo'), findsOneWidget);
      final open = find.byWidgetPredicate((w) => w is PostCard && w.focal);
      expect(
        tester.getRect(_box).top,
        moreOrLessEquals(tester.getRect(open).bottom, epsilon: 1),
      );
    });
  }

  for (final size in [_phone, _tablet]) {
    testWidgets('${size.width.toInt()}: a tap opens it in place, the tools '
        'under the words', (tester) async {
      await _open(tester, size);
      final before = tester.getRect(_box);
      await tester.tap(_field);
      await tester.pumpAndSettle();
      final box = tester.getRect(_box);
      expect(box.height, greaterThan(before.height + 30));
      if (size == _phone) expect(box.bottom, before.bottom);
      final words = tester.getRect(_field);
      for (final tool in [
        find.byTooltip('Add photo'),
        find.byTooltip('Expand reply'),
        _reply,
      ]) {
        expect(
          tester.getRect(tool).top,
          greaterThanOrEqualTo(words.bottom - 1),
        );
      }
      // The emoji panel is a phone's.
      expect(
        find.byTooltip('Add emoji'),
        size == _phone ? findsOneWidget : findsNothing,
      );
      expect(tester.widget<AppPillButton>(_reply).onPressed, isNull);

      await tester.enterText(_field, 'Count me in');
      await tester.pump();
      expect(tester.widget<AppPillButton>(_reply).onPressed, isNotNull);
    });
  }

  testWidgets('the words move to the reply page and leave the box', (
    tester,
  ) async {
    await _open(tester, _phone);
    await tester.enterText(_field, 'Count me in');
    await tester.pump();
    await tester.tap(find.byTooltip('Expand reply'));
    await tester.pumpAndSettle();
    expect(find.text('With: Count me in'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    expect(tester.getRect(_box).height, 56);
  });

  testWidgets('a reply sent from the reply page is in the thread at once', (
    tester,
  ) async {
    final rig = await _open(tester, _phone);
    rig.replyResult = postView(9, authorId: 'me', text: 'Count me in')
      ..post.replyToPostId = postId(1)
      ..post.conversationId = postId(1);
    await tester.enterText(_field, 'Count me in');
    await tester.pump();
    await tester.tap(find.byTooltip('Expand reply'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send reply'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Count me in'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Count me in'), findsOneWidget);
  });

  // As the reply page does.
  for (final (label, back) in <(String, Future<void> Function(WidgetTester))>[
    ('the Back button', (tester) => tester.tap(find.byTooltip('Back'))),
    ('system Back', (tester) => tester.binding.handlePopRoute()),
  ]) {
    testWidgets('$label asks before a written reply is dropped', (
      tester,
    ) async {
      await _open(tester, _phone);
      await tester.enterText(_field, 'Count me in');
      await tester.pump();

      await back(tester);
      await tester.pumpAndSettle();
      expect(find.text('Discard reply?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_field).controller!.text, 'Count me in');

      await back(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(_box, findsNothing);
    });

    testWidgets('$label leaves at once with nothing written', (tester) async {
      await _open(tester, _phone);
      await back(tester);
      await tester.pumpAndSettle();
      expect(find.text('Discard reply?'), findsNothing);
      expect(_box, findsNothing);
    });
  }

  testWidgets('twice the text size: nothing overflows', (tester) async {
    for (final size in [const Size(320, 700), _tablet]) {
      await ThreadShellRig(thread: planPostThread()).pump(
        tester,
        open: postId(1),
        size: size,
        textScale: 2,
        flags: {...kPlanPostFlags, kFeatureMedia},
      );
      await tester.tap(_field);
      await tester.pumpAndSettle();
      await tester.enterText(_field, 'Count me in for the walk on Sunday');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the box is the page\'s colour in both themes', (tester) async {
    for (final brightness in Brightness.values) {
      await ThreadShellRig(thread: planPostThread())
          .pump(tester, open: postId(1), brightness: brightness);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: _box,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(
        decoration.color,
        AppPostDetail.replyBarFill(tester.element(_field)),
      );
    }
  });
}
