// Phase 3 of the Articles upgrade: the reader's loading, unavailable, code
// and quote states, and its read time.
import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/articles/presentation/widgets/article_reader_skeleton.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Articles extends Fake implements ArticlesRepository {
  _Articles({this.record, this.error, this.gate});

  final ArticleRecord? record;
  final Object? error;
  final Completer<void>? gate;

  @override
  Future<ArticleRecord> get(String id) async {
    await gate?.future;
    if (error case final error?) throw error;
    return record!;
  }
}

ArticleRecord _article(List<ArticleBlock> blocks) => ArticleRecord(
  draft: ArticleDraft(
    id: 'a1',
    authorId: 'author',
    title: 'Notes from the harbour',
    blocks: blocks,
  ),
  updatedAt: DateTime.now().toUtc(),
  publishedAt: DateTime.now().toUtc(),
  authorName: 'Falkon1',
);

Future<void> _open(
  WidgetTester tester,
  _Articles articles, {
  Size size = const Size(390, 844),
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepositoryProvider<ArticlesRepository>.value(
      value: articles,
      child: MaterialApp(
        theme: appLightTheme,
        home: const ArticlesScreen(articleId: 'a1', reader: true),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  test('read time matches the server: 230 words a minute, rounded up', () {
    expect(articleReadMinutes(0), 1);
    expect(articleReadMinutes(1), 1);
    expect(articleReadMinutes(230), 1);
    expect(articleReadMinutes(231), 2);
    expect(articleReadMinutes(1000), 5);
  });

  for (final size in const [Size(360, 780), Size(1280, 800)]) {
    testWidgets('${size.width.toInt()} dp: an article-shaped skeleton while '
        'it loads', (tester) async {
      final gate = Completer<void>();
      await _open(
        tester,
        _Articles(record: _article(const []), gate: gate),
        size: size,
        settle: false,
      );
      await tester.pump();
      expect(find.byType(ArticleReaderSkeleton), findsOneWidget);
      expect(find.bySemanticsLabel('Loading article'), findsOneWidget);
      expect(tester.takeException(), isNull);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ArticleReaderSkeleton), findsNothing);
      expect(find.text('Notes from the harbour'), findsWidgets);
    });
  }

  testWidgets('a deleted article says so, with Back and no Retry', (
    tester,
  ) async {
    await _open(
      tester,
      _Articles(error: const NotFoundException('article not found')),
    );
    expect(
      find.text('This article was deleted or isn’t available.'),
      findsOneWidget,
    );
    expect(find.text('Go back'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a failed load still offers Retry', (tester) async {
    await _open(tester, _Articles(error: const NetworkException('offline')));
    expect(
      find.text('We couldn’t load this article right now.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsWidgets);
  });

  for (final size in const [Size(360, 780), Size(1280, 800)]) {
    testWidgets('${size.width.toInt()} dp: a long code line scrolls sideways '
        'in its surface; a quote has its rule', (tester) async {
      await _open(
        tester,
        _Articles(
          record: _article([
            ArticleBlock(
              kind: ArticleBlockKind.code,
              runs: [
                ArticleTextRun(text: 'final route = ${'waypoint, ' * 40};'),
              ],
            ),
            ArticleBlock(
              kind: ArticleBlockKind.quote,
              runs: [ArticleTextRun(text: 'Walk before you run.')],
            ),
          ]),
        ),
        size: size,
      );
      expect(tester.takeException(), isNull);
      final code = find.byKey(const ValueKey('article-code-block'));
      expect(code, findsOneWidget);
      final scroller = find.descendant(
        of: code,
        matching: find.byType(SingleChildScrollView),
      );
      expect(
        tester.widget<SingleChildScrollView>(scroller).scrollDirection,
        Axis.horizontal,
      );
      // The code is wider than its surface, and the surface stays in the
      // column.
      final line = tester.getSize(
        find.textContaining('final route', findRichText: true),
      );
      expect(line.width, greaterThan(tester.getSize(code).width));
      expect(tester.getSize(code).width, lessThanOrEqualTo(680));
      final quote = find.ancestor(
        of: find.textContaining('Walk before you run.', findRichText: true),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border is BorderDirectional,
        ),
      );
      expect(quote, findsOneWidget);
    });
  }
}
