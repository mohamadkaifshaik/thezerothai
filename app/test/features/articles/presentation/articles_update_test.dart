// Phase 6 of the Articles upgrade: the author edits a published article and
// Update replaces it (no autosave), the cover stays, leaving with changes
// asks first, a change elsewhere is the "Changed elsewhere" choice, and the
// reader says when the article was updated.
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _Articles extends Fake implements ArticlesRepository {
  _Articles(this.record);

  ArticleRecord record;
  final updates = <(ArticleDraft, int)>[];
  int saves = 0;

  /// The next update is refused as changed elsewhere; get() then answers
  /// this record.
  ArticleRecord? elsewhere;

  @override
  Future<ArticleRecord> get(String id) async => record;

  @override
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async {
    saves++;
    return record;
  }

  @override
  Future<ArticleRecord> update(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async {
    updates.add((draft, expectedRevision));
    if (elsewhere case final server?) {
      elsewhere = null;
      record = server;
      throw const ArticleRevisionConflict();
    }
    return record = _published(
      title: draft.title,
      revision: expectedRevision + 1,
      blocks: draft.blocks,
      editedAt: DateTime.now().toUtc(),
    );
  }
}

ArticleRecord _published({
  String title = 'Harbour notes',
  int revision = 3,
  Iterable<ArticleBlock>? blocks,
  DateTime? editedAt,
  String coverUrl = '',
}) => ArticleRecord(
  draft: ArticleDraft(
    id: 'a1',
    authorId: 'me',
    revision: revision,
    title: title,
    coverMediaId: coverUrl.isEmpty ? null : 'cover1',
    blocks:
        blocks ??
        [
          ArticleBlock(
            kind: ArticleBlockKind.paragraph,
            runs: [ArticleTextRun(text: 'The tide came in at six.')],
          ),
        ],
  ),
  updatedAt: DateTime.now().toUtc(),
  publishedAt: DateTime.now().toUtc(),
  postId: 'post1',
  authorName: 'Me',
  authorHandle: 'me',
  coverUrl: coverUrl,
  editedAt: editedAt,
);

Future<GoRouter> _open(
  WidgetTester tester,
  _Articles articles, {
  String location = '/articles/a1',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 900);
  addTearDown(tester.view.reset);
  final onboarding = _Onboarding();
  whenListen(
    onboarding,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      profile: identity.Profile(userId: 'me', handle: 'me'),
    ),
  );
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/articles/:id',
        builder: (_, state) =>
            ArticlesScreen(articleId: state.pathParameters['id'], reader: true),
      ),
      GoRoute(
        path: '/compose/articles/edit/:id/update',
        builder: (_, state) =>
            ArticlesScreen(articleId: state.pathParameters['id'], update: true),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepositoryProvider<ArticlesRepository>.value(
      value: articles,
      child: BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: MaterialApp.router(routerConfig: router, theme: appLightTheme),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder get _title => find.byKey(const Key('article-title'));

Future<void> _openEditor(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More options'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit article'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Edit article, change it, Update: the reader shows the new '
      'version and nothing was autosaved', (tester) async {
    final articles = _Articles(_published());
    final router = await _open(tester, articles);
    await _openEditor(tester);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/compose/articles/edit/a1/update',
    );
    final update = find.byKey(const ValueKey('article-update'));
    expect(update, findsOneWidget);
    // Nothing changed yet: nothing to update.
    expect(
      tester.widget<AppPillButton>(update).onPressed,
      isNull,
      reason: 'Update waits for a change',
    );

    await tester.enterText(_title, 'Harbour notes, revised');
    await tester.pump(const Duration(seconds: 2));
    expect(articles.saves, 0, reason: 'a published article never autosaves');
    expect(tester.widget<AppPillButton>(update).onPressed, isNotNull);

    await tester.tap(update);
    await tester.pumpAndSettle();
    expect(articles.updates, hasLength(1));
    expect(articles.updates.single.$1.title, 'Harbour notes, revised');
    expect(articles.updates.single.$2, 3);
    // Back on the reader, reloaded.
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/articles/a1',
    );
    expect(find.text('Harbour notes, revised'), findsWidgets);
    expect(find.textContaining('updated '), findsOneWidget);
  });

  testWidgets('the cover stays as published: no cover controls', (
    tester,
  ) async {
    await _open(
      tester,
      _Articles(_published()),
      location: '/compose/articles/edit/a1/update',
    );
    expect(_title, findsOneWidget);
    expect(find.text('Replace cover image'), findsNothing);
    expect(find.text('Remove cover image'), findsNothing);
    expect(
      find.text(
        'We recommend an image with a 5:2 aspect ratio for best results.',
      ),
      findsNothing,
    );
  });

  testWidgets('says the article is live and how much changed; View live is '
      'over the changes', (tester) async {
    await _open(
      tester,
      _Articles(_published()),
      location: '/compose/articles/edit/a1/update',
    );
    expect(find.text('Editing a live article'), findsOneWidget);
    expect(find.text('No changes yet'), findsOneWidget);
    expect(
      find.textContaining('Readers still see the old version'),
      findsOneWidget,
    );
    await tester.enterText(_title, 'Harbour notes, revised');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 change not published'), findsOneWidget);

    await tester.tap(find.text('View live'));
    await tester.pumpAndSettle();
    expect(find.text('Harbour notes'), findsWidgets);
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();
    expect(find.text('Harbour notes, revised'), findsOneWidget);
    expect(find.text('1 change not published'), findsOneWidget);
  });

  testWidgets('Back with changes asks; Keep editing stays, Discard leaves '
      'the published version as it is', (tester) async {
    final articles = _Articles(_published());
    final router = await _open(tester, articles);
    await _openEditor(tester);
    await tester.enterText(_title, 'Half-finished');
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(_title, findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/articles/a1',
    );
    expect(articles.updates, isEmpty);
    expect(find.text('Harbour notes'), findsWidgets);
  });

  testWidgets('a blank title is not sent: Update says what is missing', (
    tester,
  ) async {
    final articles = _Articles(_published());
    await _open(tester, articles, location: '/compose/articles/edit/a1/update');
    await tester.enterText(_title, '');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('article-update')));
    await tester.pumpAndSettle();
    expect(find.text('Not ready to update'), findsOneWidget);
    expect(find.text('Add a title.'), findsOneWidget);
    expect(articles.updates, isEmpty);
  });

  testWidgets('changed on another device: the choice, and Keep mine sends '
      'the edits on the newer version', (tester) async {
    final articles = _Articles(_published())
      ..elsewhere = _published(title: 'Changed elsewhere', revision: 4);
    await _open(tester, articles, location: '/compose/articles/edit/a1/update');
    await tester.enterText(_title, 'Mine');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('article-update')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsOneWidget);

    await tester.tap(find.text('Keep mine'));
    await tester.pumpAndSettle();
    expect(articles.updates, hasLength(2));
    expect(articles.updates.last.$1.title, 'Mine');
    expect(articles.updates.last.$2, 4);
  });
}
