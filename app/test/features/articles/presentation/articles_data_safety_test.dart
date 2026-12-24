// Phase 1 of the Articles upgrade: leaving with unsaved changes, the device
// copy of unsaved edits, block removal with undo, the link dialog, empty
// drafts and the navigation stack.
import 'dart:async';

import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/articles/data/article_local_drafts.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/article_text_controller.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

ArticleBlock _paragraph(String text) => ArticleBlock(
  kind: ArticleBlockKind.paragraph,
  runs: [ArticleTextRun(text: text)],
);

class _Repository implements ArticlesRepository {
  @override
  Future<ArticleRecord> update(
    ArticleDraft draft, {
    required int expectedRevision,
  }) => throw UnimplementedError();

  _Repository({String title = '', List<ArticleBlock> blocks = const []})
    : record = ArticleRecord(
        draft: ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          revision: 1,
          title: title,
          blocks: blocks,
        ),
        updatedAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
      );

  ArticleRecord record;
  bool failSave = false;

  /// When set, save() waits for it (a slow network).
  Completer<void>? saveGate;
  final deleted = <String>[];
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
  }) async => ArticlePage(published ? const [] : [record]);

  @override
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async {
    saves++;
    await saveGate?.future;
    if (failSave) throw StateError('offline');
    if (expectedRevision != record.draft.revision) {
      throw const ArticleRevisionConflict();
    }
    return record = ArticleRecord(
      draft: draft.revise(expectedRevision: expectedRevision),
      updatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> delete(ArticleRecord article) async =>
      deleted.add(article.draft.id);

  @override
  Future<ArticleRecord> publish(
    ArticleRecord article, {
    required String idempotencyKey,
    String caption = '',
    ReplyAudience replyAudience = ReplyAudience.everyone,
  }) async => record;
}

// The editor builds its blocks lazily: one past the screen's edge is built
// (and counts) but is offstage.
Finder _bodyField() => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.controller is ArticleTextController,
  skipOffstage: false,
);

ArticleTextController _body(WidgetTester tester, [int index = 0]) =>
    tester.widget<TextField>(_bodyField().at(index)).controller!
        as ArticleTextController;

/// The editor pushed over a Home page, so Back has somewhere to go.
Future<GoRouter> _pushEditor(
  WidgetTester tester,
  _Repository repository, {
  ArticleLocalDrafts? local,
}) async {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('Home')),
      ),
      GoRoute(
        path: '/compose/articles',
        builder: (_, _) => const ArticlesScreen(),
      ),
      GoRoute(
        path: '/compose/articles/edit/:id',
        builder: (_, state) =>
            ArticlesScreen(articleId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/articles/:id',
        builder: (_, state) =>
            ArticlesScreen(articleId: state.pathParameters['id'], reader: true),
      ),
      GoRoute(
        path: '/articles/:id/focus',
        builder: (_, state) => ArticlesScreen(
          articleId: state.pathParameters['id'],
          reader: true,
          focus: true,
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ArticlesRepository>.value(value: repository),
        if (local != null)
          RepositoryProvider<ArticleLocalDrafts>.value(value: local),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(router.push('/compose/articles/edit/draft'));
  await tester.pumpAndSettle();
  return router;
}

String _path(GoRouter router) => router.state.uri.path;

void main() {
  group('leaving with unsaved changes', () {
    testWidgets('a failed save asks before leaving; Keep editing stays', (
      tester,
    ) async {
      final repository = _Repository(title: 'Kept')..failSave = true;
      final local = InMemoryArticleLocalDrafts();
      final router = await _pushEditor(tester, repository, local: local);
      await tester.enterText(_bodyField(), 'Typed offline');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Changes not saved yet'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(_path(router), '/compose/articles/edit/draft');
      expect(_body(tester).text, 'Typed offline');
    });

    testWidgets('Leave goes back and keeps the edits on the device', (
      tester,
    ) async {
      final repository = _Repository(title: 'Kept')..failSave = true;
      final local = InMemoryArticleLocalDrafts();
      final router = await _pushEditor(tester, repository, local: local);
      await tester.enterText(_bodyField(), 'Typed offline');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(_path(router), '/home');
      expect(local.rows['draft']!.draft.plainText, 'Typed offline');
      expect(local.rows['draft']!.draft.revision, 1);
      // Nothing was deleted: the draft is not empty.
      expect(repository.deleted, isEmpty);
    });

    testWidgets('without a device store the choice says the edits are lost', (
      tester,
    ) async {
      final repository = _Repository(title: 'Kept')..failSave = true;
      await _pushEditor(tester, repository);
      await tester.enterText(_bodyField(), 'Typed offline');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard and leave'), findsOneWidget);
    });

    testWidgets('Back stays enabled while a save is in flight and waits for '
        'it', (tester) async {
      final repository = _Repository(title: 'Kept');
      final router = await _pushEditor(tester, repository);
      repository.saveGate = Completer<void>();
      await tester.enterText(_bodyField(), 'Slow save');
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Back'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(_path(router), '/compose/articles/edit/draft');
      repository.saveGate!.complete();
      await tester.pumpAndSettle();
      expect(_path(router), '/home');
      expect(repository.record.draft.plainText, 'Slow save');
      expect(find.text('Changes not saved yet'), findsNothing);
    });
  });

  group('device copy of unsaved edits', () {
    testWidgets('edits are written to the device and cleared once saved', (
      tester,
    ) async {
      final repository = _Repository(title: 'Title')
        ..saveGate = Completer<void>();
      final local = InMemoryArticleLocalDrafts();
      await _pushEditor(tester, repository, local: local);
      await tester.enterText(_bodyField(), 'Not on the server yet');
      await tester.pump(const Duration(milliseconds: 300));
      expect(local.rows['draft']!.draft.plainText, 'Not on the server yet');
      await tester.pump(const Duration(seconds: 1));
      repository.saveGate!.complete();
      await tester.pumpAndSettle();
      expect(repository.record.draft.plainText, 'Not on the server yet');
      expect(local.rows, isEmpty);
    });

    testWidgets('edits of the current revision are restored and saved', (
      tester,
    ) async {
      final repository = _Repository(
        title: 'Server title',
        blocks: [_paragraph('Server body')],
      );
      final local = InMemoryArticleLocalDrafts();
      await local.write(
        ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          revision: 1,
          title: 'Server title',
          blocks: [_paragraph('Typed before the app was killed')],
        ),
      );
      await _pushEditor(tester, repository, local: local);
      expect(_body(tester).text, 'Typed before the app was killed');
      expect(
        find.text('Restored changes that weren’t saved yet.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        repository.record.draft.plainText,
        'Typed before the app was killed',
      );
      expect(local.rows, isEmpty);
    });

    testWidgets('edits of an older revision wait behind the conflict choice', (
      tester,
    ) async {
      final repository = _Repository(
        title: 'Server title',
        blocks: [_paragraph('Edited on another device')],
      );
      repository.record = ArticleRecord(
        draft: ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          revision: 3,
          title: 'Server title',
          blocks: [_paragraph('Edited on another device')],
        ),
        updatedAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
      );
      final local = InMemoryArticleLocalDrafts();
      await local.write(
        ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          revision: 1,
          title: 'Server title',
          blocks: [_paragraph('Mine from before')],
        ),
      );
      await _pushEditor(tester, repository, local: local);
      expect(_body(tester).text, 'Mine from before');
      expect(find.byKey(const Key('article-conflict')), findsOneWidget);
      // Autosave waits for the author's choice.
      await tester.pump(const Duration(seconds: 2));
      expect(repository.saves, 0);

      // Reload: the server copy, and the device copy is gone for good.
      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();
      expect(_body(tester).text, 'Edited on another device');
      expect(local.rows, isEmpty);
    });

    testWidgets('a copy equal to the server is dropped silently', (
      tester,
    ) async {
      final repository = _Repository(
        title: 'Same',
        blocks: [_paragraph('Same body')],
      );
      final local = InMemoryArticleLocalDrafts();
      await local.write(repository.record.draft);
      await _pushEditor(tester, repository, local: local);
      expect(
        find.text('Restored changes that weren’t saved yet.'),
        findsNothing,
      );
      expect(local.rows, isEmpty);
    });

    test(
      'broken JSON and wrong IDs survive ordinary writes and clears',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final store = DatabaseArticleLocalDrafts(db);
        final draft = ArticleDraft(id: 'abc', authorId: 'owner');
        await store.write(ArticleDraft(id: 'other', authorId: 'owner'));
        final key = DatabaseArticleLocalDrafts.key('abc');
        for (final raw in [
          '{',
          (await db.readSetting(DatabaseArticleLocalDrafts.key('other')))!,
        ]) {
          await db.writeSetting(key, raw);
          final blocked = throwsA(isA<UnreadableArticleDraft>());
          await expectLater(store.read('abc'), blocked);
          await expectLater(store.write(draft), blocked);
          await expectLater(store.clear('abc'), blocked);
          expect(await db.readSetting(key), raw);
        }
        await db.clearAll();
        expect(await store.read('abc'), isNull);
      },
    );

    test(
      'discard is limited to the unreadable bytes and their session',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final store = DatabaseArticleLocalDrafts(db);
        final key = DatabaseArticleLocalDrafts.key('abc');
        Future<UnreadableArticleDraft> damaged() async {
          await db.writeSetting(key, '{');
          try {
            await store.read('abc');
          } on UnreadableArticleDraft catch (problem) {
            return problem;
          }
          fail('damaged copy read successfully');
        }

        final first = await damaged();
        await db.writeSetting(key, 'replacement');
        await first.discard!();
        expect(await db.readSetting(key), 'replacement');
        final old = await damaged();
        db.sessionEpoch.end();
        await db.clearAll();
        final current = await damaged();
        await old.discard!();
        expect(await db.readSetting(key), '{');
        await current.discard!();
        expect(await db.readSetting(key), isNull);
      },
    );

    testWidgets('another author’s draft is never exposed or discarded', (
      tester,
    ) async {
      final local = InMemoryArticleLocalDrafts();
      await local.write(
        ArticleDraft(id: 'draft', authorId: 'other', title: 'Private text'),
      );
      await _pushEditor(tester, _Repository(), local: local);
      expect(find.text('Private text'), findsNothing);
      expect(find.text('Discard local draft'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(local.rows['draft']!.draft.authorId, 'other');
    });

    test('the database store round-trips and sign-out wipes it', () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      final store = DatabaseArticleLocalDrafts(database);
      await store.write(
        ArticleDraft(
          id: 'abc',
          authorId: 'owner',
          revision: 2,
          title: 'T',
          blocks: [_paragraph('Body')],
        ),
      );
      final read = await store.read('abc');
      expect(read!.draft.revision, 2);
      expect(read.draft.plainText, 'Body');
      expect(await store.read('other'), isNull);
      await database.clearAll();
      expect(await store.read('abc'), isNull);
    });
  });

  group('removing blocks', () {
    testWidgets('a removed block comes back with Undo', (tester) async {
      final repository = _Repository(
        title: 'Title',
        blocks: [_paragraph('First'), _paragraph('Second')],
      );
      await _pushEditor(tester, repository);
      // Only the block being edited shows its remove button.
      expect(
        tester
            .widgetList<Visibility>(
              find.ancestor(
                of: find.byTooltip('Remove block'),
                matching: find.byType(Visibility),
              ),
            )
            .map((v) => v.visible),
        [true, false],
      );
      await tester.tap(find.byTooltip('Remove block').first);
      await tester.pumpAndSettle();
      expect(_bodyField(), findsOneWidget);
      expect(_body(tester).text, 'Second');
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(_bodyField(), findsNWidgets(2));
      expect(_body(tester).text, 'First');
      expect(_body(tester, 1).text, 'Second');
    });

    testWidgets('a single empty paragraph has no remove button', (
      tester,
    ) async {
      await _pushEditor(tester, _Repository(title: 'Title'));
      final visibility = tester.widget<Visibility>(
        find.ancestor(
          of: find.byTooltip('Remove block'),
          matching: find.byType(Visibility),
        ),
      );
      expect(visibility.visible, isFalse);
    });
  });

  group('link dialog', () {
    test('normalizes bare domains and refuses words and other schemes', () {
      expect(normalizeArticleLink(' example.com/a '), 'https://example.com/a');
      expect(normalizeArticleLink('http://x.org'), 'http://x.org');
      expect(normalizeArticleLink('hello'), isNull);
      expect(normalizeArticleLink('javascript:alert(1)'), isNull);
      expect(normalizeArticleLink('ftp://x.org'), isNull);
      expect(normalizeArticleLink('two words.com'), isNull);
    });

    testWidgets('shows an error for a bad URL, links a bare domain and '
        'removes a link', (tester) async {
      final repository = _Repository(
        title: 'Title',
        blocks: [_paragraph('Read this')],
      );
      await _pushEditor(tester, repository);
      final body = _body(tester);
      await tester.tap(_bodyField());
      body.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
      await tester.pump();

      await tester.tap(find.byTooltip('Link'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('article-link-url')),
        'not a link',
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Insert'));
      await tester.pump();
      expect(find.textContaining('Enter a web address'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('article-link-url')),
        'example.com',
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Insert'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(body.runs.first.link, 'https://example.com');
      expect(body.runs.first.text, 'Read');

      body.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
      await tester.tap(find.byTooltip('Link'));
      await tester.pumpAndSettle();
      expect(find.text('Edit link'), findsOneWidget);
      await tester.tap(find.text('Remove link'));
      await tester.pumpAndSettle();
      expect(body.runs.every((run) => run.link == null), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('empty drafts', () {
    testWidgets('leaving an empty draft deletes it', (tester) async {
      final repository = _Repository();
      final router = await _pushEditor(tester, repository);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(_path(router), '/home');
      expect(repository.deleted, ['draft']);
    });

    testWidgets('a draft with only a title is kept', (tester) async {
      final repository = _Repository(title: 'Just a title');
      await _pushEditor(tester, repository);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(repository.deleted, isEmpty);
    });
  });

  group('navigation stack', () {
    testWidgets('the reader opened over a page returns there after Focus '
        'mode', (tester) async {
      final repository = _Repository(
        title: 'Published',
        blocks: [_paragraph('Body')],
      );
      repository.record = ArticleRecord(
        draft: repository.record.draft,
        updatedAt: repository.record.updatedAt,
        postId: 'post',
      );
      final router = GoRouter(
        initialLocation: '/feed',
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: '/feed',
            builder: (_, _) => const Scaffold(body: Text('Feed')),
          ),
          GoRoute(
            path: '/articles/:id',
            builder: (_, state) => ArticlesScreen(
              articleId: state.pathParameters['id'],
              reader: true,
            ),
          ),
          GoRoute(
            path: '/articles/:id/focus',
            builder: (_, state) => ArticlesScreen(
              articleId: state.pathParameters['id'],
              reader: true,
              focus: true,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.binding.setSurfaceSize(const Size(1000, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        RepositoryProvider<ArticlesRepository>.value(
          value: repository,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(router.push('/articles/draft'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Focus mode'));
      await tester.pumpAndSettle();
      expect(_path(router), '/articles/draft/focus');
      await tester.tap(find.byTooltip('Leave focus mode'));
      await tester.pumpAndSettle();
      expect(_path(router), '/articles/draft');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      // The feed the article was opened from, not Home.
      expect(_path(router), '/feed');
      expect(find.text('Feed'), findsOneWidget);
    });

    testWidgets('a draft opened from the library returns to it', (
      tester,
    ) async {
      final repository = _Repository(title: 'In the library');
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: '/compose/articles',
            builder: (_, _) => const ArticlesScreen(),
          ),
          GoRoute(
            path: '/compose/articles/edit/:id',
            builder: (_, state) =>
                ArticlesScreen(articleId: state.pathParameters['id']),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        RepositoryProvider<ArticlesRepository>.value(
          value: repository,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      unawaited(router.push('/compose/articles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('In the library'));
      await tester.pumpAndSettle();
      expect(_path(router), '/compose/articles/edit/draft');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(_path(router), '/compose/articles');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(_path(router), '/home');
    });
  });
}
