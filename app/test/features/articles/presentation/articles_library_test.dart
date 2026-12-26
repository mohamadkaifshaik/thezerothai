// Phase 2 of the Articles upgrade: numbered lists, and the library's error,
// paging, refresh and delete states.
import 'dart:async';

import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ArticleBlock _block(ArticleBlockKind kind, String text) => ArticleBlock(
  kind: kind,
  runs: [ArticleTextRun(text: text)],
);

ArticleRecord _row(String id, {bool published = false}) => ArticleRecord(
  draft: ArticleDraft(id: id, authorId: 'owner', revision: 1, title: id),
  updatedAt: DateTime.now().toUtc(),
  postId: published ? 'post-$id' : '',
);

class _Repository implements ArticlesRepository {
  @override
  Future<ArticleRecord> update(
    ArticleDraft draft, {
    required int expectedRevision,
  }) => throw UnimplementedError();

  ArticleRecord record = ArticleRecord(
    draft: ArticleDraft(id: 'draft', authorId: 'owner', revision: 1),
    updatedAt: DateTime.now().toUtc(),
  );

  /// Pages by token; '' is the first.
  Map<String, ArticlePage> pages = {};

  /// The published list; empty unless a test fills it.
  Map<String, ArticlePage> published = {};
  Object? listError;

  /// When set, list() of a next page waits for it.
  Completer<void>? moreGate;

  /// When set, delete() waits for it.
  Completer<void>? deleteGate;
  final deleted = <String>[];
  int lists = 0;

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
  }) async {
    lists++;
    if (listError case final error?) throw error;
    if (pageToken.isNotEmpty) await moreGate?.future;
    return (published ? this.published : pages)[pageToken] ??
        const ArticlePage([]);
  }

  @override
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async => record = ArticleRecord(
    draft: draft.revise(expectedRevision: expectedRevision),
    updatedAt: DateTime.now().toUtc(),
  );

  @override
  Future<void> delete(ArticleRecord article) async {
    await deleteGate?.future;
    deleted.add(article.draft.id);
  }

  @override
  Future<ArticleRecord> publish(
    ArticleRecord article, {
    required String idempotencyKey,
    String caption = '',
    ReplyAudience replyAudience = ReplyAudience.everyone,
  }) async => record;
}

Future<void> _pump(
  WidgetTester tester,
  _Repository repository, {
  ArticlesScreen screen = const ArticlesScreen(),
}) async {
  await tester.pumpWidget(
    RepositoryProvider<ArticlesRepository>.value(
      value: repository,
      child: MaterialApp(
        home: ShareLinksScope(
          links: const ShareLinks(origin: 'https://dzeroth.test'),
          child: screen,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('numbered lists', () {
    test('count along each run and restart after another block', () {
      const n = ArticleBlockKind.numberedListItem;
      const p = ArticleBlockKind.paragraph;
      expect(articleListNumbers([p, n, n, p, n, n, n]), [0, 1, 2, 0, 1, 2, 3]);
      expect(articleListNumbers(const []), isEmpty);
    });

    testWidgets('the reader numbers a list that starts mid-article from 1', (
      tester,
    ) async {
      final repository = _Repository()
        ..record = ArticleRecord(
          draft: ArticleDraft(
            id: 'draft',
            authorId: 'owner',
            revision: 1,
            title: 'Steps',
            blocks: [
              _block(ArticleBlockKind.paragraph, 'Intro'),
              _block(ArticleBlockKind.paragraph, 'More intro'),
              _block(ArticleBlockKind.numberedListItem, 'First'),
              _block(ArticleBlockKind.numberedListItem, 'Second'),
            ],
          ),
          updatedAt: DateTime.now().toUtc(),
          postId: 'post',
        );
      await _pump(
        tester,
        repository,
        screen: const ArticlesScreen(articleId: 'draft', reader: true),
      );
      expect(find.text('1. First', findRichText: true), findsOneWidget);
      expect(find.text('2. Second', findRichText: true), findsOneWidget);
      expect(find.textContaining('3.', findRichText: true), findsNothing);
    });

    testWidgets('the editor numbers by list position, not block position', (
      tester,
    ) async {
      final repository = _Repository()
        ..record = ArticleRecord(
          draft: ArticleDraft(
            id: 'draft',
            authorId: 'owner',
            revision: 1,
            title: 'Steps',
            blocks: [
              _block(ArticleBlockKind.paragraph, 'Intro'),
              _block(ArticleBlockKind.numberedListItem, 'First'),
              _block(ArticleBlockKind.numberedListItem, 'Second'),
            ],
          ),
          updatedAt: DateTime.now().toUtc(),
        );
      await _pump(
        tester,
        repository,
        screen: const ArticlesScreen(articleId: 'draft'),
      );
      // The editor builds blocks lazily: the last is past the screen.
      expect(find.text('1. ', skipOffstage: false), findsOneWidget);
      expect(find.text('2. ', skipOffstage: false), findsOneWidget);
      expect(find.text('3. ', skipOffstage: false), findsNothing);
    });
  });

  group('library', () {
    testWidgets('a failed list shows its own error with Retry', (tester) async {
      final repository = _Repository()..listError = StateError('offline');
      await _pump(tester, repository);
      expect(
        find.byKey(const Key('articles-library-error-false')),
        findsOneWidget,
      );
      // Not the empty "start writing" state, and no second Retry banner.
      expect(find.text('This is where you write'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      repository
        ..listError = null
        ..pages = {
          '': ArticlePage([_row('abcdefghijklmnop0001')]),
        };
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('abcdefghijklmnop0001'), findsOneWidget);
      expect(
        find.byKey(const Key('articles-library-error-false')),
        findsNothing,
      );
    });

    testWidgets('Load more shows progress and cannot be pressed twice', (
      tester,
    ) async {
      final repository = _Repository()
        ..pages = {
          '': ArticlePage([
            _row('abcdefghijklmnop0001'),
          ], nextPageToken: 'next'),
          'next': ArticlePage([_row('abcdefghijklmnop0002')]),
        }
        ..moreGate = Completer<void>();
      await _pump(tester, repository);
      final lists = repository.lists;
      await tester.tap(find.text('Load more'));
      await tester.pump();
      final button = tester.widget<AppPillButton>(
        find.widgetWithText(AppPillButton, 'Load more'),
      );
      expect(button.busy, isTrue);
      expect(button.onPressed, isNull);
      repository.moreGate!.complete();
      await tester.pumpAndSettle();
      expect(repository.lists, lists + 1);
      expect(find.text('abcdefghijklmnop0002'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);
    });

    testWidgets('pull to refresh reads the list again', (tester) async {
      final repository = _Repository()
        ..pages = {
          '': ArticlePage([_row('abcdefghijklmnop0001')]),
        };
      await _pump(tester, repository);
      final lists = repository.lists;
      repository.pages = {
        '': ArticlePage([
          _row('abcdefghijklmnop0003'),
          _row('abcdefghijklmnop0001'),
        ]),
      };
      await tester.fling(
        find.text('abcdefghijklmnop0001'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(repository.lists, greaterThan(lists));
      expect(find.text('abcdefghijklmnop0003'), findsOneWidget);
    });

    testWidgets('deleting a published article says what goes with it and '
        'shows progress', (tester) async {
      final repository = _Repository()
        ..published = {
          '': ArticlePage([_row('abcdefghijklmnop0001', published: true)]),
        }
        ..deleteGate = Completer<void>();
      await _pump(tester, repository);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit article'), findsOneWidget);
      expect(find.text('Copy link'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete published article?'), findsOneWidget);
      expect(find.textContaining('replies'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'Delete'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byTooltip('More options'), findsNothing);
      repository.deleteGate!.complete();
      await tester.pumpAndSettle();
      expect(repository.deleted, ['abcdefghijklmnop0001']);
    });

    testWidgets('Copy link copies the article link', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final repository = _Repository()
        ..published = {
          '': ArticlePage([_row('abcdefghijklmnop0001', published: true)]),
        };
      await _pump(tester, repository);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();
      expect(copied, 'https://dzeroth.test/articles/abcdefghijklmnop0001');
      expect(find.text('Link copied'), findsOneWidget);
    });

    testWidgets('a draft can only be deleted from its menu', (tester) async {
      final repository = _Repository()
        ..pages = {
          '': ArticlePage([_row('abcdefghijklmnop0001')]),
        };
      await _pump(tester, repository);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit article'), findsNothing);
      expect(find.text('Copy link'), findsNothing);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete draft?'), findsOneWidget);
    });

    testWidgets('the tabs carry their numbers, and a page of its own shows '
        'the published articles under the drafts', (tester) async {
      final day = DateTime.now().subtract(const Duration(days: 1));
      final repository = _Repository()
        ..pages = {
          '': ArticlePage(
            [_row('A draft')],
            draftCount: 1,
            publishedCount: 12,
          ),
        }
        ..published = {
          '': ArticlePage([
            ArticleRecord(
              draft: ArticleDraft(id: 'live', authorId: 'owner', title: 'Live'),
              updatedAt: day,
              publishedAt: day,
              postId: 'post',
              viewCount: 1200,
              replyCount: 1,
            ),
          ]),
        };
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await _pump(tester, repository);
      expect(find.text('Drafts, 1'), findsOneWidget);
      expect(find.text('Draft, edited just now'), findsOneWidget);
      expect(find.textContaining('1.2K views, 1 reply'), findsOneWidget);
      await tester.tap(find.text('Published, 12'));
      await tester.pumpAndSettle();
      expect(find.text('A draft'), findsNothing);
      expect(find.text('Live'), findsOneWidget);
    });
  });
}
