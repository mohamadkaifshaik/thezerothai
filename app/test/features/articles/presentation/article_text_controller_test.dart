import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/presentation/editor/article_text_controller.dart';

void main() {
  test('formatting splits only selection and survives inserted characters', () {
    final controller = ArticleTextController([
      ArticleTextRun(text: 'hello world'),
    ]);
    addTearDown(controller.dispose);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    expect(controller.format(mark: ArticleMark.bold), isTrue);
    expect(controller.runs.first.text, 'hello');
    expect(controller.runs.first.marks, {ArticleMark.bold});
    expect(controller.runs.last.marks, isEmpty);
    controller.value = const TextEditingValue(
      text: 'hello! world',
      selection: TextSelection.collapsed(offset: 6),
    );
    expect(
      controller.runs.where((run) => run.text.contains('!')).single.marks,
      {ArticleMark.bold},
    );
    expect(controller.runs.last.text, ' world');
  });
  test('deletion preserves later styles and links', () {
    final controller = ArticleTextController([
      ArticleTextRun(text: 'before '),
      ArticleTextRun(text: 'linked', link: 'https://example.com'),
      ArticleTextRun(text: ' after', marks: [ArticleMark.italic]),
    ]);
    addTearDown(controller.dispose);
    controller.text = 'linked after';
    expect(controller.runs.first.link, 'https://example.com');
    expect(controller.runs.last.marks, {ArticleMark.italic});
  });
  test('reapplying mark removes it from the complete selection', () {
    final controller = ArticleTextController([
      ArticleTextRun(text: 'a', marks: [ArticleMark.bold]),
      ArticleTextRun(text: 'b', marks: [ArticleMark.bold, ArticleMark.italic]),
    ]);
    addTearDown(controller.dispose);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    controller.format(mark: ArticleMark.bold);
    expect(
      controller.runs.every((r) => !r.marks.contains(ArticleMark.bold)),
      isTrue,
    );
    expect(controller.runs.last.marks, {ArticleMark.italic});
  });

  group('an edit never leaves half an emoji in a run', () {
    // These share their first UTF-16 unit, the middle two their second.
    const grin = '\u{1F600}', beam = '\u{1F601}', tears = '\u{1F602}';
    for (final (what, before, after) in [
      ('one swapped for another', 'hi $grin!', 'hi $beam!'),
      ('one put before another', grin, '$beam$grin'),
      ('one put after another', grin, '$grin$beam'),
      ('the first of two deleted', '$grin$beam', beam),
      ('the last of two deleted', '$grin$beam', grin),
      ('the middle one deleted', '$grin$beam$tears', '$grin$tears'),
      ('one whose second unit is the same', '\u{1F600}', '\u{1FA00}'),
    ]) {
      testWidgets(what, (tester) async {
        final controller = ArticleTextController([
          ArticleTextRun(text: before),
        ]);
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Material(child: TextField(controller: controller)),
          ),
        );
        await tester.enterText(find.byType(TextField), after);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(controller.runs.map((r) => r.text).join(), after);
        for (final run in controller.runs) {
          expect(
            utf8.decode(utf8.encode(run.text)),
            run.text,
            reason: 'a lone half becomes U+FFFD when it is sent',
          );
        }
      });
    }
  });
}
