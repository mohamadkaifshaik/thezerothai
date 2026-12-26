import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_tool_button.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_frame.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/character_counter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

// The Composer and ReplyComposer boards share one frame at every size: Close,
// the title, Drafts and the send button on top; the words; what is attached;
// then one row of tools with what is left of the length.

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 700),
  double textScale = 1,
  Widget? panel,
  int tools = 7,
}) => pumpThemed(
  tester,
  ComposerFrame(
    title: 'New post',
    onClose: () {},
    onDrafts: () {},
    action: AppPillButton(label: 'Post', compact: true, onPressed: () {}),
    body: const [Text('What’s your plan?')],
    tools: [
      for (var i = 0; i < tools; i++)
        ComposerToolButton(
          key: ValueKey('tool-$i'),
          tooltip: 'Tool $i',
          onPressed: () {},
          icon: DzIcons.image,
        ),
    ],
    remaining: 184,
    limit: 280,
    panel: panel,
  ),
  size: size,
  textScale: textScale,
);

void main() {
  setUpAll(loadAppFonts);

  for (final size in const [Size(390, 700), Size(620, 560)]) {
    testWidgets('${size.width.toInt()}: Close, title, Drafts, Post on top; '
        'tools and the ring at the bottom', (tester) async {
      await _pump(tester, size: size);
      final close = tester.getRect(find.byTooltip('Close'));
      final title = tester.getRect(find.text('New post'));
      final drafts = tester.getRect(find.text('Drafts'));
      final post = tester.getRect(find.widgetWithText(AppPillButton, 'Post'));
      expect(close.right, lessThanOrEqualTo(title.left));
      expect(title.right, lessThan(drafts.left));
      expect(drafts.right, lessThan(post.left));
      expect(post.right, greaterThan(size.width - 24));
      for (final r in [title, drafts, post]) {
        expect(r.center.dy, closeTo(close.center.dy, 2));
      }
      final tool = tester.getRect(find.byKey(const ValueKey('tool-0')));
      final ring = tester.getRect(find.byType(CharacterCounter));
      expect(tool.size, const Size.square(44));
      expect(tool.bottom, greaterThan(size.height - 60));
      expect(ring.center.dy, closeTo(tool.center.dy, 1));
      expect(ring.right, greaterThan(size.width - 24));
    });
  }

  testWidgets('more tools than fit scroll sideways, the ring stays', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 600), tools: 9);
    expectNoOverflow(tester);
    final last = find.byKey(const ValueKey('tool-8'));
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(last).right,
      lessThanOrEqualTo(tester.getRect(find.byType(CharacterCounter)).left),
    );
  });

  testWidgets('tools that do not fit show half of the next one', (
    tester,
  ) async {
    // Seven of 44 fit beside the ring almost exactly: the next would be out
    // of sight with nothing to say it is there.
    for (final width in [360.0, 390.0, 412.0]) {
      await _pump(tester, size: Size(width, 700), tools: 8);
      final edge = tester
          .getRect(find.byKey(const ValueKey('composer-tool-row')))
          .right;
      final cut = [
        for (var i = 0; i < 8; i++)
          tester.getRect(find.byKey(ValueKey('tool-$i'))),
      ].where((r) => r.left < edge && r.right > edge).toList();
      expect(cut, hasLength(1), reason: '$width');
      expect(edge - cut.single.left, inInclusiveRange(16, 34));
    }
    // Where all fit they stand side by side.
    await _pump(tester, size: const Size(620, 560));
    expect(
      tester.getRect(find.byKey(const ValueKey('tool-1'))).left,
      tester.getRect(find.byKey(const ValueKey('tool-0'))).right,
    );
  });

  testWidgets('a panel takes at most half of a short window', (tester) async {
    await _pump(
      tester,
      size: const Size(620, 440),
      panel: const SizedBox(key: ValueKey('panel'), height: 280),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('panel'))).height,
      lessThanOrEqualTo(220),
    );
  });

  testWidgets('a panel sits under the tools', (tester) async {
    await _pump(
      tester,
      panel: const SizedBox(key: ValueKey('panel'), height: 240),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('panel'))).top,
      greaterThanOrEqualTo(
        tester.getRect(find.byKey(const ValueKey('tool-0'))).bottom,
      ),
    );
  });

  testWidgets('twice the text size on a small phone fits', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);
    expectNoOverflow(tester);
    expect(find.widgetWithText(AppPillButton, 'Post'), findsOneWidget);
    // The title stays whole; Drafts becomes its icon to make room.
    final title = tester.renderObject<RenderParagraph>(find.text('New post'));
    expect(title.didExceedMaxLines, isFalse);
    expect(find.byTooltip('Drafts'), findsOneWidget);
  });
}
