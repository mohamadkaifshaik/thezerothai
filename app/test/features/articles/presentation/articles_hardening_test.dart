// Phase 5 of the Articles upgrade: word counts for scripts written without
// spaces, per-block text direction, heading and link semantics, the input
// method's composing underline, and a long article that stays light to edit.
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/editor/article_text_controller.dart';
import 'package:dzeroth/features/articles/presentation/editor/article_text_direction.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ArticleBlock _text(ArticleBlockKind kind, String text, {String? link}) =>
    ArticleBlock(
      kind: kind,
      runs: [ArticleTextRun(text: text, link: link)],
    );

class _Repo implements ArticlesRepository {
  @override
  Future<ArticleRecord> update(
    ArticleDraft draft, {
    required int expectedRevision,
  }) => throw UnimplementedError();

  _Repo(this.record);
  ArticleRecord record;
  int saves = 0;

  @override
  bool get canChooseReplyAudience => false;

  @override
  Future<ArticleRecord> create() async => record;

  @override
  Future<ArticleRecord> get(String id) async => record;

  @override
  Future<ArticlePage> list({
    required bool published,
    String pageToken = '',
  }) async => const ArticlePage([]);

  @override
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async {
    saves++;
    return record = ArticleRecord(
      draft: draft.revise(expectedRevision: expectedRevision),
      updatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> delete(ArticleRecord article) async {}

  @override
  Future<ArticleRecord> publish(
    ArticleRecord article, {
    required String idempotencyKey,
    String caption = '',
    ReplyAudience replyAudience = ReplyAudience.everyone,
  }) async => article;
}

ArticleRecord _record(List<ArticleBlock> blocks, {bool published = false}) =>
    ArticleRecord(
      draft: ArticleDraft(
        id: 'draft',
        authorId: 'owner',
        revision: 1,
        title: 'Harbour notes',
        blocks: blocks,
      ),
      updatedAt: DateTime.now().toUtc(),
      publishedAt: published ? DateTime.now().toUtc() : null,
      postId: published ? 'post' : '',
    );

Future<_Repo> _open(
  WidgetTester tester,
  ArticleRecord record, {
  bool reader = false,
  Size size = const Size(1280, 900),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final repo = _Repo(record);
  await tester.pumpWidget(
    RepositoryProvider<ArticlesRepository>.value(
      value: repo,
      child: MaterialApp(
        home: ArticlesScreen(articleId: 'draft', reader: reader),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

TextDirection _directionAt(WidgetTester tester, Finder finder) =>
    Directionality.of(tester.element(finder));

void main() {
  group('word count', () {
    test('Latin words are whitespace-separated, as before', () {
      expect(articleWordCount('Pick a route and invite a friend.'), 7);
      expect(articleWordCount('  '), 0);
    });

    test('CJK, Thai and the like: a word per two characters', () {
      expect(articleWordCount('東京' * 300), 300);
      expect(articleWordCount('こんにちは'), 3);
      // Six Thai code points (marks included), and a mixed field adds its
      // Latin word: as the server counts (content.go countWords).
      expect(articleWordCount('สวัสดี Tokyo東京'), 3 + 2);
      expect(articleReadMinutes(articleWordCount('東京' * 300)), 2);
    });
  });

  group('text direction', () {
    test('the first strong character decides', () {
      expect(articleTextDirection('مرحبا بالعالم'), TextDirection.rtl);
      expect(articleTextDirection('שלום'), TextDirection.rtl);
      expect(articleTextDirection('Hello مرحبا'), TextDirection.ltr);
      expect(articleTextDirection('2024: مرحبا'), TextDirection.rtl);
      expect(articleTextDirection('東京'), TextDirection.ltr);
      expect(articleTextDirection('123 — !'), isNull);
      expect(articleTextDirection(''), isNull);
    });

    testWidgets('the reader sets each block in its own direction', (
      tester,
    ) async {
      await _open(
        tester,
        _record([
          _text(ArticleBlockKind.paragraph, 'An English paragraph.'),
          _text(ArticleBlockKind.paragraph, 'فقرة باللغة العربية.'),
          _text(ArticleBlockKind.quote, 'اقتباس'),
        ], published: true),
        reader: true,
      );
      final english = find.textContaining('An English', findRichText: true);
      final arabic = find.textContaining('فقرة', findRichText: true);
      expect(_directionAt(tester, english), TextDirection.ltr);
      expect(_directionAt(tester, arabic), TextDirection.rtl);
      // Right to left, the Arabic line ends at the column's right edge.
      expect(
        tester.getRect(arabic).right,
        moreOrLessEquals(tester.getRect(english).right, epsilon: 1),
      );
      expect(
        _directionAt(tester, find.textContaining('اقتباس', findRichText: true)),
        TextDirection.rtl,
      );
    });

    testWidgets('the editor follows the text as it is typed', (tester) async {
      await _open(tester, _record([_text(ArticleBlockKind.paragraph, '')]));
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.controller is ArticleTextController,
      );
      await tester.enterText(field, 'مرحبا');
      await tester.pump();
      expect(
        _directionAt(tester, find.byType(EditableText).last),
        TextDirection.rtl,
      );
      await tester.enterText(field, 'Hello');
      await tester.pump();
      expect(
        _directionAt(tester, find.byType(EditableText).last),
        TextDirection.ltr,
      );
      await tester.pump(const Duration(seconds: 1));
    });
  });

  testWidgets('reader headings are headers and links are links', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(
      tester,
      _record([
        _text(ArticleBlockKind.heading1, 'Before you go'),
        _text(
          ArticleBlockKind.paragraph,
          'the route map',
          link: 'https://example.org/map',
        ),
      ], published: true),
      reader: true,
    );
    expect(find.bySemanticsLabel('Before you go'), findsOneWidget);
    final heading = tester.getSemantics(find.bySemanticsLabel('Before you go'));
    expect(heading.flagsCollection.isHeader, isTrue);
    // The linked run is its own node in the paragraph's semantics.
    final link = find.semantics.byLabel('the route map').evaluate().single;
    expect(link.flagsCollection.isLink, isTrue);
    expect(link.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
  });

  test('the composing range is underlined while an input method composes', () {
    final controller = ArticleTextController([
      ArticleTextRun(text: 'abc', marks: const [ArticleMark.bold]),
      ArticleTextRun(text: 'def'),
    ]);
    addTearDown(controller.dispose);
    controller.value = controller.value.copyWith(
      composing: const TextRange(start: 2, end: 4),
    );
    final span = controller.buildTextSpan(
      context: _FakeContext(),
      withComposing: true,
    );
    final parts = [
      for (final child in span.children!.cast<TextSpan>())
        (
          child.text,
          child.style?.decoration?.contains(TextDecoration.underline) ?? false,
          child.style?.fontWeight,
        ),
    ];
    expect(parts, [
      ('ab', false, FontWeight.bold),
      ('c', true, FontWeight.bold),
      ('d', true, null),
      ('ef', false, null),
    ]);
    // Without composing (or not asked to show it), the runs as they are.
    final plain = controller.buildTextSpan(
      context: _FakeContext(),
      withComposing: false,
    );
    expect(plain.children!.length, 2);
  });

  testWidgets('a 100,000-character article builds only what is near the '
      'screen, and typing does not rebuild the page', (tester) async {
    // 1,000 blocks of 99 characters (and the line breaks between them):
    // up to the server's limits.
    final repo = await _open(
      tester,
      _record([
        for (var i = 0; i < articleMaxBlocks; i++)
          _text(ArticleBlockKind.paragraph, '${'x' * 98} '),
      ]),
      size: const Size(1280, 900),
    );
    final built = find.byWidgetPredicate(
      (w) => w is TextField && w.controller is ArticleTextController,
      skipOffstage: false,
    );
    expect(built.evaluate().length, lessThan(80));
    expect(find.textContaining('1000 words'), findsOneWidget);

    final watch = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      await tester.enterText(built.first, 'typed $i ${'x' * 88}');
      await tester.pump();
    }
    watch.stop();
    // Generous: a smoke check that a keystroke is not whole-document work.
    expect(watch.elapsedMilliseconds, lessThan(5000));
    // The count follows once typing pauses (999 + "typed 19 x…"), and the
    // save goes out.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('1002 words'), findsOneWidget);
    expect(repo.saves, greaterThan(0));
  });
}

class _FakeContext extends Fake implements BuildContext {}
