import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:connectrpc/connect.dart' as connect;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/articles/data/rpc_articles_repository.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/article_text_controller.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/features/premium/presentation/plus_upsell.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/shared/widgets/primitives/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/posts/presentation/post_error_messages.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart'
    as engagement;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';

import '../../../support/app_fonts.dart';
import '../../../support/beacons_rig.dart' show FakeOnboardingBloc;
import '../../../support/fake_articles_server.dart';
import '../../../support/fake_transport.dart';
import '../../../support/geometry.dart';
import '../../../support/verified_ticks.dart';

import 'package:dzeroth/core/theme/app_theme.dart';

const _screenshots = bool.fromEnvironment('ARTICLE_SCREENSHOTS');

class _ReaderPosts extends Fake implements PostsRepository {
  @override
  Future<posts.PostView> getPost(String postId) async => posts.PostView(
    post: posts.Post(postId: postId),
    bookmarkedByViewer: false,
  );
}

class _ReaderGraph extends Fake implements GraphRepository {
  @override
  graph.Relationship? cached(String userId) => null;

  @override
  Future<Map<String, graph.Relationship>> relationshipsFor(
    List<String> ids,
  ) async => {
    for (final id in ids)
      id: graph.Relationship(
        userId: id,
        followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
      ),
  };

  @override
  Future<graph.Relationship> unfollow({
    required String userId,
    required String idempotencyKey,
  }) async => graph.Relationship(
    userId: userId,
    followState: graph.FollowState.FOLLOW_STATE_NONE,
  );
}

String _materialIconFont() {
  final override = Platform.environment['ARTICLE_ICON_FONT'];
  if (override != null) return override;
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk != null) {
    return '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  }
  var directory = File(Platform.resolvedExecutable).parent;
  while (true) {
    final candidate = File(
      '${directory.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (candidate.existsSync()) return candidate.path;
    final parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }
  throw StateError(
    'Set ARTICLE_ICON_FONT to capture article screenshots on this host.',
  );
}

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String name,
) async {
  if (!_screenshots) return;
  await tester.pumpAndSettle();
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/artifacts/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class _Repository implements ArticlesRepository {
  ArticleRecord record = ArticleRecord(
    draft: ArticleDraft(id: 'draft', authorId: 'owner'),
    updatedAt: DateTime.now().toUtc(),
  );
  ArticlePage? page;
  int saves = 0;
  int gets = 0;
  // When set, get() waits for it (a slow GetArticle).
  Completer<void>? getGate;
  String? publishKey;
  bool failSave = false;
  bool failGet = false;
  // Commit the save, then lose the reply (the client sees a network error).
  bool loseReply = false;
  // When set, create() is refused with it (e.g. the server's draft cap).
  Object? createError;
  int creates = 0;
  @override
  Future<ArticleRecord> create() async {
    creates++;
    if (createError case final error?) throw error;
    return record;
  }

  @override
  Future<ArticleRecord> get(String id) async {
    gets++;
    await getGate?.future;
    if (failGet) throw StateError('offline');
    return record;
  }

  @override
  Future<ArticlePage> list({
    required bool published,
    String pageToken = '',
  }) async => page ?? ArticlePage([record]);
  @override
  Future<void> delete(ArticleRecord article) async {}
  @override
  Future<ArticleRecord> save(
    ArticleDraft draft, {
    required int expectedRevision,
  }) async {
    saves++;
    if (failSave) throw StateError('offline');
    // The server's revision CAS.
    if (expectedRevision != record.draft.revision) {
      throw const ArticleRevisionConflict();
    }
    record = ArticleRecord(
      draft: draft.revise(expectedRevision: expectedRevision),
      updatedAt: DateTime.now().toUtc(),
    );
    if (loseReply) {
      loseReply = false;
      throw StateError('connection lost after commit');
    }
    return record;
  }

  @override
  bool canChooseReplyAudience = false;
  final publishedAudiences = <ReplyAudience>[];
  // When set, publish() is refused with it (and the record is unchanged).
  Object? publishError;

  @override
  Future<ArticleRecord> publish(
    ArticleRecord article, {
    required String idempotencyKey,
    String caption = '',
    ReplyAudience replyAudience = ReplyAudience.everyone,
  }) async {
    publishKey = idempotencyKey;
    publishedAudiences.add(replyAudience);
    if (publishError case final error?) {
      // What the real repository does with FEATURE_DISABLED reply_audience:
      // the posts gate remembers it until the next GetMe.
      if (error is FeatureDisabledException &&
          error.feature == kFeatureReplyAudience) {
        canChooseReplyAudience = false;
      }
      throw error;
    }
    record = ArticleRecord(
      draft: article.draft,
      updatedAt: article.updatedAt,
      postId: 'post',
    );
    return record;
  }
}

void main() {
  for (final pushed in [false, true]) {
    testWidgets('library Back leaves articles (pushed: $pushed)', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: pushed ? '/profile' : '/compose/articles',
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: '/profile',
            builder: (_, _) => const Scaffold(body: Text('Profile')),
          ),
          GoRoute(
            path: '/compose/articles',
            builder: (_, _) => const ArticlesScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        RepositoryProvider<ArticlesRepository>.value(
          value: _Repository(),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      if (pushed) router.push('/compose/articles');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        pushed ? '/profile' : '/home',
      );
    });
  }

  testWidgets('library rows show the server excerpt of body-less records', (
    tester,
  ) async {
    final repository = _Repository()
      ..page = ArticlePage([
        ArticleRecord(
          draft: ArticleDraft(id: 'listed', authorId: 'owner', title: 'Listed'),
          updatedAt: DateTime.now().toUtc(),
          excerpt: 'Only the excerpt travels in a list',
        ),
      ]);
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(home: ArticlesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Only the excerpt travels in a list'),
      findsOneWidget,
    );
  });

  testWidgets('wide library has a writing pane and collapses on phones', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: _Repository(),
        child: const MaterialApp(home: ArticlesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Drafts'), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Write'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('This is where you write')).dx,
      greaterThan(350),
    );
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.text('Drafts'), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'Write'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor saves before publication and opens the reader', (
    tester,
  ) async {
    if (_screenshots) {
      final windowsDirectory = Platform.environment['WINDIR'];
      final textFont =
          Platform.environment['ARTICLE_TEXT_FONT'] ??
          (windowsDirectory == null
              ? throw StateError(
                  'Set ARTICLE_TEXT_FONT to capture article screenshots on this host.',
                )
              : '$windowsDirectory/Fonts/arial.ttf');
      final iconFont = _materialIconFont();
      final loader = FontLoader('Roboto')
        ..addFont(
          Future.value(ByteData.sublistView(File(textFont).readAsBytesSync())),
        );
      await loader.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(ByteData.sublistView(File(iconFont).readAsBytesSync())),
        );
      await icons.load();
      await tester.runAsync(loadAppFonts);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
    }
    final boundaryKey = GlobalKey();
    final repository = _Repository();
    final router = GoRouter(
      initialLocation: '/compose/articles/edit/draft',
      routes: [
        GoRoute(
          path: '/compose/articles/edit/:id',
          builder: (_, state) =>
              ArticlesScreen(articleId: state.pathParameters['id']),
        ),
        GoRoute(
          path: '/articles/:id',
          builder: (_, state) => ArticlesScreen(
            articleId: state.pathParameters['id'],
            reader: true,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: appLightTheme,
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('article-title')),
      'My article',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.controller is ArticleTextController,
      ),
      'Article body',
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.record.draft.title, 'My article');
    expect(repository.record.draft.plainText, 'Article body');
    expect(find.text('Saved'), findsOneWidget);
    await _capture(tester, boundaryKey, 'articles-editor-wide');
    if (_screenshots) {
      tester.view.physicalSize = const Size(390, 844);
      await _capture(tester, boundaryKey, 'articles-editor-phone');
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Publish').first);
    await tester.pumpAndSettle();
    expect(find.text('Publish Article'), findsOneWidget);
    await _capture(tester, boundaryKey, 'articles-publish-wide');
    await tester.tap(find.widgetWithText(AppPillButton, 'Publish').last);
    await tester.pumpAndSettle();
    expect(repository.publishKey, isNotEmpty);
    expect(router.routeInformationProvider.value.uri.path, '/articles/draft');
    expect(find.text('My article'), findsOneWidget);
    await _capture(tester, boundaryKey, 'articles-reader-wide');
    if (_screenshots) {
      tester.view.physicalSize = const Size(390, 844);
      await _capture(tester, boundaryKey, 'articles-reader-phone');
    }
  });
  testWidgets(
    'phone article lays out the cover and connects its header and byline actions',
    (tester) async {
      if (_screenshots) await tester.runAsync(loadAppFonts);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final boundaryKey = GlobalKey();
      const authorId = 'article-author';
      const articleId = 'article-design-25';
      const postId = 'article-post';
      final articles = _Repository()
        ..record = ArticleRecord(
          draft: ArticleDraft(
            id: articleId,
            authorId: authorId,
            title: 'How I designed plans for small groups',
            blocks: [
              ArticleBlock(
                kind: ArticleBlockKind.paragraph,
                runs: [
                  ArticleTextRun(
                    text: 'Big events are easy to find. What’s hard is finding two or three people who want to do the same small thing, this week, near you.',
                  ),
                ],
              ),
              ArticleBlock(
                kind: ArticleBlockKind.heading2,
                runs: [ArticleTextRun(text: 'Keep it small')],
              ),
              ArticleBlock(
                kind: ArticleBlockKind.paragraph,
                runs: [
                  ArticleTextRun(
                    text: 'Plans cap at six people. Small groups feel safer, fill faster, and actually happen.',
                  ),
                ],
              ),
              ArticleBlock(
                kind: ArticleBlockKind.quote,
                runs: [
                  ArticleTextRun(
                    text: 'A plan is a promise to show up — design should make that promise easy to keep.',
                  ),
                ],
              ),
            ],
          ),
          updatedAt: DateTime(2026, 11, 25),
          publishedAt: DateTime(2026, 11, 24),
          topic: 'design',
          authorName: 'Falkon1',
          postId: postId,
        );
      final onboarding = FakeOnboardingBloc();
      whenListen(
        onboarding,
        const Stream<OnboardingState>.empty(),
        initialState: OnboardingState(
          status: OnboardingStatus.ready,
          profile: identity.Profile(userId: 'viewer'),
          enabledFeatures: const {'bookmarks', 'graph'},
        ),
      );
      final bookmarkRepository = BookmarksRepository(
        apiClient: ApiClient.withTransport(
          FakeTransport((procedure, input) async {
            expect(procedure, endsWith('/AddBookmark'));
            expect((input as engagement.AddBookmarkRequest).postId, postId);
            return engagement.AddBookmarkResponse(
              state: engagement.BookmarkState(postId: postId, bookmarked: true),
            );
          }),
        ),
        gate: ServiceFeatureGate(isEnabled: () => true),
        epoch: SessionEpoch(),
      );
      final bookmarks = BookmarksCubit(repository: bookmarkRepository);
      addTearDown(() async {
        await onboarding.close();
        await bookmarks.close();
        await bookmarkRepository.dispose();
      });
      const links = ShareLinks(origin: 'https://example.test');
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ArticlesRepository>.value(value: articles),
            RepositoryProvider<PostsRepository>.value(value: _ReaderPosts()),
            RepositoryProvider<GraphRepository>.value(value: _ReaderGraph()),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<OnboardingBloc>.value(value: onboarding),
              BlocProvider<BookmarksCubit>.value(value: bookmarks),
            ],
            child: ShareLinksScope(
              links: links,
              child: RepaintBoundary(
                key: boundaryKey,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appLightTheme,
                  home: const ArticlesScreen(
                    articleId: articleId,
                    reader: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(LinearProgressIndicator)),
        const Rect.fromLTWH(0, 73, 390, 3),
      );
      expect(find.text('24 Nov 2026'), findsOneWidget);
      expect(find.text('DESIGN · 1 MIN READ'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      await _capture(tester, boundaryKey, 'articles-reader-screen-25');

      await tester.tap(find.byTooltip('Bookmark article'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove article bookmark'), findsOneWidget);
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(find.text('Follow'), findsOneWidget);

      String? copiedLink;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedLink = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.byTooltip('Share article'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();
      expect(copiedLink, 'https://example.test/articles/$articleId');
    },
  );

  testWidgets('phone reader tracks scroll progress in both directions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = _Repository()
      ..record = ArticleRecord(
        draft: ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          title: 'How to plan a walk',
          blocks: List.generate(
            30,
            (_) => ArticleBlock(
              kind: ArticleBlockKind.paragraph,
              runs: [ArticleTextRun(text: 'Pick a route and invite a friend.')],
            ),
          ),
        ),
        updatedAt: DateTime.now().toUtc(),
        authorName: 'Falkon1',
        postId: 'post',
      );
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: ArticlesScreen(articleId: 'draft', reader: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 MIN READ'), findsOneWidget);
    expect(find.text('Falkon1'), findsOneWidget);

    final indicator = find.byWidgetPredicate(
      (widget) =>
          widget is LinearProgressIndicator &&
          widget.semanticsLabel == 'Reading progress',
    );
    double? progress() =>
        tester.widget<LinearProgressIndicator>(indicator).value;
    expect(progress(), 0);
    final reader = find.byType(SingleChildScrollView).first;
    await tester.drag(reader, const Offset(0, -600));
    await tester.pumpAndSettle();
    final scrolled = progress()!;
    expect(scrolled, greaterThan(0));
    await tester.drag(reader, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(progress(), lessThan(scrolled));
  });

  testWidgets('phone reader: the top bar scrolls away reading down and comes '
      'back scrolling up', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    final repository = _Repository()
      ..record = ArticleRecord(
        draft: ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          title: 'How to plan a walk',
          blocks: List.generate(
            30,
            (_) => ArticleBlock(
              kind: ArticleBlockKind.paragraph,
              runs: [ArticleTextRun(text: 'Pick a route and invite a friend.')],
            ),
          ),
        ),
        updatedAt: DateTime.now().toUtc(),
        authorName: 'Falkon1',
        postId: 'post',
      );
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: ArticlesScreen(articleId: 'draft', reader: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final title = find.text('Article');
    final progress = find.byWidgetPredicate(
      (widget) =>
          widget is LinearProgressIndicator &&
          widget.semanticsLabel == 'Reading progress',
    );
    // At the top: the bar shows under the status bar, the page under it.
    expect(title.hitTestable(), findsOneWidget);
    final barBottom = tester.getTopLeft(progress).dy;
    expect(barBottom, greaterThan(24 + 40));

    final reader = find.byType(SingleChildScrollView).first;
    await tester.drag(reader, const Offset(0, -600));
    await tester.pumpAndSettle();
    // Reading down: the bar is gone, the page starts under the status bar.
    expect(title.hitTestable(), findsNothing);
    expect(tester.getTopLeft(progress).dy, 24);

    await tester.drag(reader, const Offset(0, 300));
    await tester.pumpAndSettle();
    // Scrolling up: it comes back whole, though the top is not reached.
    expect(title.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(progress).dy, barBottom);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone reader: the bounce at the end of an article does not '
      'bring the bar back', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final repository = _Repository()
      ..record = ArticleRecord(
        draft: ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          title: 'How to plan a walk',
          blocks: List.generate(
            30,
            (_) => ArticleBlock(
              kind: ArticleBlockKind.paragraph,
              runs: [ArticleTextRun(text: 'Pick a route and invite a friend.')],
            ),
          ),
        ),
        updatedAt: DateTime.now().toUtc(),
        authorName: 'Falkon1',
        postId: 'post',
      );
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: ArticlesScreen(articleId: 'draft', reader: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reader = find.byType(SingleChildScrollView).first;
    final position = Scrollable.of(tester.element(find.text('Falkon1')))
        .position;
    // Read to the end: the bar goes.
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Article').hitTestable(), findsNothing);

    // Pull past the end and let go: the page bounces back up.
    final gesture = await tester.startGesture(tester.getCenter(reader));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(position.pixels, greaterThan(position.maxScrollExtent));
    await gesture.up();
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Article').hitTestable(), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.text('Article').hitTestable(), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  group('the author tick in the reader byline', () {
    Future<void> pumpReader(
      WidgetTester tester, {
      required double width,
      String name = 'Falkon1',
      bool brand = false,
      bool subscriber = false,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final repository = _Repository()
        ..record = ArticleRecord(
          draft: ArticleDraft(
            id: 'draft',
            authorId: 'owner',
            title: 'How to plan a walk',
            blocks: [
              ArticleBlock(
                kind: ArticleBlockKind.paragraph,
                runs: [ArticleTextRun(text: 'Pick a route.')],
              ),
            ],
          ),
          updatedAt: DateTime.now().toUtc(),
          authorName: name,
          authorHandle: 'falkon',
          authorVerified: brand,
          authorSubscriptionVerified: subscriber,
          postId: 'post',
        );
      await tester.pumpWidget(
        RepositoryProvider<ArticlesRepository>.value(
          value: repository,
          child: const MaterialApp(
            home: ArticlesScreen(articleId: 'draft', reader: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (label, width) in [('phone', 390.0), ('wide', 1280.0)]) {
      for (final (brand, subscriber, kind) in kTickCases) {
        testWidgets('$label: ${tickCaseName(brand, subscriber, kind)}', (
          tester,
        ) async {
          await pumpReader(
            tester,
            width: width,
            brand: brand,
            subscriber: subscriber,
          );
          expect(shownTick(tester), kind);
          if (kind != null) {
            expect(
              tester.widget<VerifiedBadge>(find.byType(VerifiedBadge)).onDark,
              isFalse,
              reason: 'the reader follows the theme',
            );
            expectTickAfterName(tester, find.text('Falkon1'), width);
          }
        });
      }

      testWidgets('$label: with no display name the tick follows @handle, '
          'shown once', (tester) async {
        await pumpReader(tester, width: width, name: '', subscriber: true);
        expect(find.text('@falkon'), findsOneWidget);
        expectTickAfterName(tester, find.text('@falkon'), width);
      });

      testWidgets('$label: a long name gives way to the tick', (tester) async {
        const long =
            'A very long author name that would fill the whole byline and '
            'much more besides, and then some more words again and again';
        await pumpReader(tester, width: width, name: long, subscriber: true);
        expectNoOverflow(tester);
        expectTickAfterName(tester, find.text(long), width);
      });
    }
  });

  Future<void> pumpEditor(WidgetTester tester, _Repository repository) async {
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(home: ArticlesScreen(articleId: 'draft')),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder bodyField() => find.byWidgetPredicate(
    (widget) =>
        widget is TextField && widget.controller is ArticleTextController,
  );

  testWidgets('a lost save reply adopts the server revision and continues', (
    tester,
  ) async {
    final repository = _Repository()..loseReply = true;
    await pumpEditor(tester, repository);
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    // The save committed (revision 1) but the editor never heard back.
    expect(repository.record.draft.revision, 1);
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    // Retry was refused as stale; the server holds exactly what was sent.
    expect(repository.gets, 2);
    expect(find.byKey(const Key('article-conflict')), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
    // Editing continues from the adopted revision.
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine 2');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.record.draft.revision, 2);
    expect(repository.record.draft.title, 'Mine 2');
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('typing while the conflict read is in flight saves once, '
      'on the adopted revision', (tester) async {
    final repository = _Repository()..loseReply = true;
    await pumpEditor(tester, repository);
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.record.draft.revision, 1);
    repository.getGate = Completer<void>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    // The stale retry was refused; GetArticle is still in flight.
    await tester.enterText(
      find.byKey(const Key('article-title')),
      'Mine, continued',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(repository.saves, 2); // no save while the read is pending
    repository.getGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsNothing);
    expect(repository.saves, 3);
    expect(repository.record.draft.revision, 2);
    expect(repository.record.draft.title, 'Mine, continued');
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('a failed Reload keeps the conflict and the local text', (
    tester,
  ) async {
    final repository = _Repository();
    await pumpEditor(tester, repository);
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine');
    repository.record = ArticleRecord(
      draft: ArticleDraft(
        id: 'draft',
        authorId: 'owner',
        revision: 4,
        title: 'Theirs',
      ),
      updatedAt: DateTime.now().toUtc(),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsOneWidget);
    repository.failGet = true;
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsOneWidget);
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Unsaved changes'), findsOneWidget);
  });

  testWidgets('a change elsewhere offers Keep mine without dropping blocks', (
    tester,
  ) async {
    final repository = _Repository();
    await pumpEditor(tester, repository);
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine');
    await tester.enterText(bodyField(), 'My local body');
    // Another device saves first.
    repository.record = ArticleRecord(
      draft: ArticleDraft(
        id: 'draft',
        authorId: 'owner',
        revision: 4,
        title: 'Theirs',
      ),
      updatedAt: DateTime.now().toUtc(),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsOneWidget);
    expect(find.text('Keep mine'), findsOneWidget);
    // Autosave pauses: further edits do not hammer the stale revision.
    final saves = repository.saves;
    await tester.enterText(bodyField(), 'My local body, edited');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.saves, saves);
    expect(find.text('My local body, edited'), findsOneWidget);
    await tester.tap(find.text('Keep mine'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsNothing);
    expect(repository.record.draft.revision, 5);
    expect(repository.record.draft.title, 'Mine');
    expect(repository.record.draft.plainText, 'My local body, edited');
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('a change elsewhere can be reloaded on request', (tester) async {
    final repository = _Repository();
    await pumpEditor(tester, repository);
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine');
    repository.record = ArticleRecord(
      draft: ArticleDraft(
        id: 'draft',
        authorId: 'owner',
        revision: 4,
        title: 'Theirs',
      ),
      updatedAt: DateTime.now().toUtc(),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsOneWidget);
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('article-conflict')), findsNothing);
    expect(find.text('Theirs'), findsOneWidget);
    expect(repository.record.draft.revision, 4);
  });

  testWidgets('an over-limit body is kept locally and never sent', (
    tester,
  ) async {
    final repository = _Repository();
    await pumpEditor(tester, repository);
    // 60,001 CJK characters: under the code-point limit, over the byte cap.
    final long = '語' * 60001;
    await tester.enterText(bodyField(), long);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.saves, 0);
    expect(
      find.textContaining('of $articleMaxBodyBytes bytes'),
      findsOneWidget,
    );
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(find.text(long), findsOneWidget);
    // Shortening it saves normally.
    await tester.enterText(bodyField(), '語' * 100);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.saves, 1);
    expect(find.text('Saved'), findsOneWidget);
  });

  const draftCap = LimitReachedException(
    'server copy',
    quota: kArticleDraftsLimit,
  );

  testWidgets('the draft cap on New article shows the cap message and can '
      'be dismissed', (tester) async {
    final repository = _Repository()..createError = draftCap;
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(home: ArticlesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Create article'));
    await tester.pumpAndSettle();
    expect(repository.creates, 1);
    expect(find.text(articleDraftLimitMessage), findsOneWidget);
    expect(
      articleDraftLimitMessage,
      'You have 50 drafts. Publish or delete one to start a new draft.',
    );
    // Retrying cannot help: the banner only dismisses.
    expect(find.text('Retry'), findsNothing);
    // Non-blocking: the library stays usable.
    expect(find.text('Drafts'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text(articleDraftLimitMessage), findsNothing);
  });

  testWidgets('the draft cap shows the server max and still only dismisses', (
    tester,
  ) async {
    final repository = _Repository()
      ..createError = const LimitReachedException(
        'too many drafts',
        quota: kArticleDraftsLimit,
        max: 75,
      );
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(home: ArticlesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Create article'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'You have 75 drafts. Publish or delete one to start a new draft.',
      ),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.textContaining('75 drafts'), findsNothing);
  });

  testWidgets('the draft cap refusing New article from the editor keeps '
      'the text in the editor', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _Repository()..createError = draftCap;
    await pumpEditor(tester, repository);
    await tester.enterText(find.byKey(const Key('article-title')), 'Mine');
    await tester.enterText(bodyField(), 'My unsaved body');
    // New article before the autosave fired: the open draft (an existing id,
    // never refused) saves first, then the new draft is refused.
    await tester.tap(find.byTooltip('Create article'));
    await tester.pumpAndSettle();
    expect(repository.creates, 1);
    expect(find.text(articleDraftLimitMessage), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('article-title')))
          .controller!
          .text,
      'Mine',
    );
    // In the editor (the library pane beside it lists the saved draft's
    // excerpt on its own line too).
    expect(
      find.descendant(of: bodyField(), matching: find.text('My unsaved body')),
      findsOneWidget,
    );
    expect(repository.record.draft.title, 'Mine');
    expect(repository.record.draft.plainText, 'My unsaved body');
    expect(find.text('Saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('other limits keep the server message', (tester) async {
    final repository = _Repository()
      ..createError = const LimitReachedException('server says no');
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(home: ArticlesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Create article'));
    await tester.pumpAndSettle();
    expect(find.text('server says no'), findsOneWidget);
    expect(find.text(articleDraftLimitMessage), findsNothing);
  });

  testWidgets('failed autosave remains unsaved and offers retry', (
    tester,
  ) async {
    final repository = _Repository()..failSave = true;
    await tester.pumpWidget(
      RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: const MaterialApp(home: ArticlesScreen(articleId: 'draft')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('article-title')), 'Unsaved');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    repository.failSave = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(repository.record.draft.title, 'Unsaved');
  });

  group('publish reply audience', () {
    const restricted = ['Accounts you follow', 'Only accounts you mention'];
    _Repository publishable({
      bool pending = false,
      ReplyPolicy stored = ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
    }) => _Repository()
      ..record = ArticleRecord(
        draft: ArticleDraft(
          id: 'draft',
          authorId: 'owner',
          title: 'Title',
          blocks: [
            ArticleBlock(
              kind: ArticleBlockKind.paragraph,
              runs: [ArticleTextRun(text: 'Body')],
            ),
          ],
        ),
        updatedAt: DateTime.now().toUtc(),
        publicationPending: pending,
        publicationReplyPolicy: stored,
      );
    Future<GoRouter> pumpEditor(
      WidgetTester tester,
      _Repository repository, {
      Widget Function(Widget child)? wrap,
    }) async {
      final router = GoRouter(
        initialLocation: '/compose/articles/edit/draft',
        routes: [
          GoRoute(
            path: '/compose/articles/edit/:id',
            builder: (_, state) =>
                ArticlesScreen(articleId: state.pathParameters['id']),
          ),
          GoRoute(
            path: '/articles/:id',
            builder: (_, _) => const Scaffold(body: Text('Reader')),
          ),
        ],
      );
      addTearDown(router.dispose);
      final app = RepositoryProvider<ArticlesRepository>.value(
        value: repository,
        child: MaterialApp.router(routerConfig: router),
      );
      await tester.pumpWidget(wrap == null ? app : wrap(app));
      await tester.pumpAndSettle();
      return router;
    }

    Future<void> openDialog(WidgetTester tester) async {
      await tester.tap(find.text('Publish').first);
      await tester.pumpAndSettle();
      expect(find.text('Publish Article'), findsOneWidget);
    }

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(AppPillButton, 'Publish').last);
      await tester.pumpAndSettle();
    }

    final dropdown = find.byType(DropdownButtonFormField<ReplyAudience>);

    /// Signed in as 'owner' with a loaded Free status; [canBuy] is whether
    /// the server says Plus can be bought.
    Future<Widget Function(Widget)> subscribed({required bool canBuy}) async {
      final auth = _MockAuth();
      when(() => auth.state).thenReturn(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'owner',
            emailVerified: true,
            isPasswordProvider: false,
          ),
        ),
      );
      final cubit = SubscriptionCubit(
        repository: _SubscriptionRepository(canBuy: canBuy),
        sessionEpoch: SessionEpoch(),
      );
      addTearDown(cubit.close);
      await cubit.setAccount('owner');
      return (child) => MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<SubscriptionCubit>.value(value: cubit),
        ],
        child: child,
      );
    }

    testWidgets('a Free user who can upsell gets the upsell instead of the '
        'publish dialog', (tester) async {
      final repository = publishable();
      await pumpEditor(
        tester,
        repository,
        wrap: await subscribed(canBuy: true),
      );
      await tester.tap(find.text('Publish').first);
      await tester.pumpAndSettle();

      expect(find.text(kPlusUpsellText), findsOneWidget);
      expect(find.text('Publish Article'), findsNothing);
      expect(repository.publishedAudiences, isEmpty);

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text(kPlusUpsellText), findsNothing);
      expect(repository.publishedAudiences, isEmpty);
    });

    testWidgets('a user who just bought Plus elsewhere gets the publish '
        'dialog, not the upsell', (tester) async {
      final repository = publishable();
      final subscriptions = _SubscriptionRepository(canBuy: true);
      final auth = _MockAuth();
      when(() => auth.state).thenReturn(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'owner',
            emailVerified: true,
            isPasswordProvider: false,
          ),
        ),
      );
      final cubit = SubscriptionCubit(
        repository: subscriptions,
        sessionEpoch: SessionEpoch(),
      );
      addTearDown(cubit.close);
      await cubit.setAccount('owner');
      expect(cubit.canUpsell(), isTrue, reason: 'cached as Free');
      // Bought on another device a moment ago: the cache is still fresh.
      subscriptions.plus = true;
      await pumpEditor(
        tester,
        repository,
        wrap: (child) => MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<SubscriptionCubit>.value(value: cubit),
          ],
          child: child,
        ),
      );
      await openDialog(tester);

      expect(find.text(kPlusUpsellText), findsNothing);
      await confirm(tester);
      expect(repository.publishedAudiences, hasLength(1));
    });

    testWidgets('a refusal with upsell available opens the upsell', (
      tester,
    ) async {
      // Plus could not be bought when Publish was tapped, so the dialog
      // opened; by the refusal it can be (status refreshed meanwhile).
      final repository = publishable()
        ..publishError = const SubscriptionRequiredException(
          'publishing requires a Plus subscription',
          feature: 'articles',
        );
      final canBuy = _SubscriptionRepository(canBuy: false);
      final auth = _MockAuth();
      when(() => auth.state).thenReturn(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'owner',
            emailVerified: true,
            isPasswordProvider: false,
          ),
        ),
      );
      final cubit = SubscriptionCubit(
        repository: canBuy,
        sessionEpoch: SessionEpoch(),
      );
      addTearDown(cubit.close);
      await cubit.setAccount('owner');
      await pumpEditor(
        tester,
        repository,
        wrap: (child) => MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<SubscriptionCubit>.value(value: cubit),
          ],
          child: child,
        ),
      );
      await openDialog(tester);
      canBuy.canBuy = true;
      await tester.runAsync(cubit.refresh);
      await confirm(tester);

      expect(repository.publishedAudiences, hasLength(1));
      expect(find.text(kPlusUpsellText), findsOneWidget);
      expect(
        find.text('publishing requires a Plus subscription'),
        findsNothing,
      );
    });

    testWidgets('refusal without a cubit shows unavailable copy', (
      tester,
    ) async {
      final repository = publishable()
        ..publishError = const SubscriptionRequiredException(
          'publishing requires a Plus subscription',
          feature: 'articles',
        );
      await pumpEditor(tester, repository);
      await openDialog(tester);
      await confirm(tester);

      expect(find.text(kPlusUnavailableArticleMessage), findsOneWidget);
      expect(
        kPlusUnavailableArticleMessage,
        "Publishing articles needs Plus, which isn't available yet.",
      );
      expect(find.text(kPlusUpsellText), findsNothing);
      // Not locked as a pending publication: the next try opens the dialog
      // with its choices again.
      repository.publishError = null;
      await openDialog(tester);
      await confirm(tester);
      expect(repository.publishedAudiences, hasLength(2));
    });

    testWidgets('with reply_audience off the dialog offers no restricted '
        'choice and publishes as Everyone', (tester) async {
      // A refused earlier choice is still stored on the record.
      final repository = publishable(
        stored: ReplyPolicy.REPLY_POLICY_FOLLOWING,
      );
      final router = await pumpEditor(tester, repository);
      await openDialog(tester);
      // Like the composer: no reply control at all.
      expect(find.text('Who can reply?'), findsNothing);
      expect(dropdown, findsNothing);
      for (final label in restricted) {
        expect(find.text(label), findsNothing);
      }
      await confirm(tester);
      expect(repository.publishedAudiences, [ReplyAudience.everyone]);
      expect(router.routeInformationProvider.value.uri.path, '/articles/draft');
    });

    for (final audience in ReplyAudience.values) {
      testWidgets('with reply_audience on all three choices are offered and '
          '${audience.name} is published', (tester) async {
        final repository = publishable()..canChooseReplyAudience = true;
        await pumpEditor(tester, repository);
        await openDialog(tester);
        expect(find.text('Who can reply?'), findsOneWidget);
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        for (final label in ['Everyone', ...restricted]) {
          expect(find.text(label), findsWidgets);
        }
        await tester.tap(find.text(audience.optionLabel).last);
        await tester.pumpAndSettle();
        await confirm(tester);
        expect(repository.publishedAudiences, [audience]);
      });
    }

    testWidgets('FEATURE_DISABLED reply_audience mid-session shows the '
        'reply-audience copy and the next try offers only Everyone', (
      tester,
    ) async {
      final repository = publishable()
        ..canChooseReplyAudience = true
        ..publishError = const FeatureDisabledException(
          'server says no',
          feature: kFeatureReplyAudience,
        );
      final router = await pumpEditor(tester, repository);
      await openDialog(tester);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts you follow').last);
      await tester.pumpAndSettle();
      await confirm(tester);
      expect(find.text(kReplyAudienceUnavailableMessage), findsOneWidget);
      expect(find.text('server says no'), findsNothing);
      repository.publishError = null;
      await openDialog(tester);
      expect(dropdown, findsNothing);
      await confirm(tester);
      expect(repository.publishedAudiences, [
        ReplyAudience.following,
        ReplyAudience.everyone,
      ]);
      expect(router.routeInformationProvider.value.uri.path, '/articles/draft');
    });

    testWidgets('a pending publication shows its stored choice locked even '
        'with the capability gone', (tester) async {
      final repository = publishable(
        pending: true,
        stored: ReplyPolicy.REPLY_POLICY_FOLLOWING,
      );
      await pumpEditor(tester, repository);
      await openDialog(tester);
      expect(find.text('Accounts you follow'), findsOneWidget);
      expect(
        tester
            .widget<DropdownButton<ReplyAudience>>(
              find.byType(DropdownButton<ReplyAudience>),
            )
            .onChanged,
        isNull,
      );
      await confirm(tester);
      expect(repository.publishedAudiences, [ReplyAudience.following]);
    });

    group('against the articles service rules, reply_audience off', () {
      late FakeArticlesServer server;
      late AppDatabase db;
      setUp(() {
        server = FakeArticlesServer();
        db = AppDatabase.forTesting(NativeDatabase.memory());
      });
      tearDown(() => db.close());
      Future<GoRouter> pumpService(WidgetTester tester) async {
        final router = GoRouter(
          initialLocation: '/compose/articles/edit/draft',
          routes: [
            GoRoute(
              path: '/compose/articles/edit/:id',
              builder: (_, state) =>
                  ArticlesScreen(articleId: state.pathParameters['id']),
            ),
            GoRoute(
              path: '/articles/:id',
              builder: (_, _) => const Scaffold(body: Text('Reader')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          RepositoryProvider<ArticlesRepository>.value(
            value: RpcArticlesRepository(
              apiClient: ApiClient.withTransport(FakeTransport(server.handle)),
              store: TimelineStore(db),
              gate: PostsFeatureGate(isPostsEnabled: () => true),
              currentUid: () => server.authorId,
              isReplyAudienceEnabled: () => false,
            ),
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        return router;
      }

      testWidgets('a refused pending FOLLOWING whose refresh fails is not '
          'resent: the next publish goes out as UNSPECIFIED', (tester) async {
        server.leavePending(ReplyPolicy.REPLY_POLICY_FOLLOWING);
        final router = await pumpService(tester);
        server.getError = connect.ConnectException(
          connect.Code.unavailable,
          'offline',
        );
        await openDialog(tester);
        // Locked to the stored choice: it must be sent again unchanged.
        expect(find.text('Accounts you follow'), findsOneWidget);
        await confirm(tester);
        expect(find.text(kReplyAudienceUnavailableMessage), findsOneWidget);
        await openDialog(tester);
        expect(dropdown, findsNothing);
        await confirm(tester);
        expect(server.sent, [
          ReplyPolicy.REPLY_POLICY_FOLLOWING,
          ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
        ]);
        expect(server.published, isTrue);
        expect(
          router.routeInformationProvider.value.uri.path,
          '/articles/draft',
        );
      });

      testWidgets('a legacy pending EVERYONE is refused once with the '
          'reply-audience copy, then publishes as UNSPECIFIED', (tester) async {
        server.leavePending(ReplyPolicy.REPLY_POLICY_EVERYONE);
        final router = await pumpService(tester);
        await openDialog(tester);
        await confirm(tester);
        expect(find.text(kReplyAudienceUnavailableMessage), findsOneWidget);
        expect(server.published, isFalse);
        await openDialog(tester);
        expect(dropdown, findsNothing);
        await confirm(tester);
        expect(server.sent, [
          ReplyPolicy.REPLY_POLICY_EVERYONE,
          ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
        ]);
        expect(server.published, isTrue);
        expect(
          router.routeInformationProvider.value.uri.path,
          '/articles/draft',
        );
      });
    });
  });
}

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _SubscriptionRepository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  _SubscriptionRepository({required this.canBuy});
  bool canBuy;
  bool plus = false;

  @override
  bool get hasStoreUi => true;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async => plus
      ? SubscriptionAccess(
          uid: uid,
          tier: SubscriptionTier.plus,
          verification: SubscriptionVerification.verified,
          verifiedAt: DateTime.now(),
          validUntil: DateTime.now().add(const Duration(minutes: 15)),
          purchasesAvailable: canBuy,
        )
      : SubscriptionAccess(
          uid: uid,
          tier: SubscriptionTier.free,
          verification: SubscriptionVerification.noSubscription,
          purchasesAvailable: canBuy,
        );

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async => [
    const SubscriptionOffering(
      packageIdentifier: 'plus-monthly',
      productIdentifier: 'test-plus',
      tier: SubscriptionTier.plus,
      localizedPrice: 'localized-store-price',
      billingPeriod: 'monthly',
    ),
  ];

  @override
  void clearSession() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
