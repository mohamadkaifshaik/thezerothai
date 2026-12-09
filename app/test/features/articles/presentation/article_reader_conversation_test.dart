import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart'
    as engagement;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/fakes/fake_transport.dart';

class _Articles extends Fake implements ArticlesRepository {
  _Articles(this.record);

  final ArticleRecord record;

  @override
  Future<ArticleRecord> get(String id) async => record;
}

class _Posts extends Mock implements PostsRepository {}

class _Engagement extends Mock implements EngagementRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _articleId = 'a1';
const _postId = 'article-post';

ArticleRecord _record({int paragraphs = 30}) => ArticleRecord(
  draft: ArticleDraft(
    id: _articleId,
    authorId: 'author',
    title: 'How to plan a walk',
    blocks: List.generate(
      paragraphs,
      (_) => ArticleBlock(
        kind: ArticleBlockKind.paragraph,
        runs: [ArticleTextRun(text: 'Pick a route and invite a friend.')],
      ),
    ),
  ),
  updatedAt: DateTime.now().subtract(const Duration(days: 1)),
  publishedAt: DateTime.now().subtract(const Duration(days: 1)),
  authorName: 'Falkon1',
  postId: _postId,
);

pb.PostView _articlePost() => pb.PostView(
  post: pb.Post(
    postId: _postId,
    text: 'How to plan a walk',
    author: common.AuthorSnapshot(userId: 'author', handle: 'falkon'),
    conversationId: _postId,
    replyCount: Int64(2),
    likeCount: Int64(12),
    article: pb.ArticlePreview(articleId: _articleId, title: 'How to plan'),
  ),
);

pb.PostView _reply(int n, String text) => pb.PostView(
  post: pb.Post(
    postId: 'reply-$n',
    text: text,
    author: common.AuthorSnapshot(userId: 'u-$n', handle: 'h$n'),
    conversationId: _postId,
    replyToPostId: _postId,
  ),
);

// The phone reader of a published article: the action pill over the page
// and the article's replies after its end.
void main() {
  setUpAll(() => registerFallbackValue(pb.ReplySort.REPLY_SORT_UNSPECIFIED));

  late _Posts posts;
  late String? pushed;

  setUp(() {
    posts = _Posts();
    pushed = null;
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer(
      (_) async => pb.GetThreadResponse(
        focal: _articlePost(),
        replies: [_reply(1, 'Great read'), _reply(2, 'Thanks for this')],
      ),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    ArticleRecord? record,
    Set<String> features = const {'posts', 'replies', 'engagement'},
    BookmarksCubit? bookmarks,
    bool settle = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'me'),
        enabledFeatures: features,
      ),
    );
    final engagement = EngagementCubit(repository: _Engagement());
    addTearDown(engagement.close);
    final router = GoRouter(
      initialLocation: '/articles/$_articleId',
      routes: [
        GoRoute(
          path: '/articles/:id',
          builder: (_, state) => ArticlesScreen(
            articleId: state.pathParameters['id'],
            reader: true,
          ),
        ),
        GoRoute(
          path: '/compose/reply/:id',
          builder: (_, state) {
            pushed = state.uri.path;
            return const Scaffold(body: Text('reply composer'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ArticlesRepository>.value(
            value: _Articles(record ?? _record()),
          ),
          RepositoryProvider<PostsRepository>.value(value: posts),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<EngagementCubit>.value(value: engagement),
            if (bookmarks != null)
              BlocProvider<BookmarksCubit>.value(value: bookmarks),
          ],
          child: ShareLinksScope(
            links: const ShareLinks(origin: 'https://example.test'),
            child: MaterialApp.router(
              routerConfig: router,
              theme: appLightTheme,
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // A spinner runs while the post loads: pump frames, do not settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final pill = find.byKey(const ValueKey('article-action-pill'));
  Finder inPill(Finder finder) => find.descendant(of: pill, matching: finder);
  final reader = find.byType(CustomScrollView).first;

  testWidgets('the pill carries the post actions; the top bar has Focus '
      'mode and no Bookmark or Share', (tester) async {
    await open(tester);
    expect(pill.hitTestable(), findsOneWidget);
    expect(inPill(byActionIcon(Icons.chat_bubble_outline)), findsOneWidget);
    expect(inPill(byActionIcon(Icons.repeat)), findsOneWidget);
    expect(inPill(byActionIcon(Icons.favorite_border)), findsOneWidget);
    expect(inPill(byActionIcon(Icons.ios_share)), findsOneWidget);
    expect(inPill(find.text('12')), findsOneWidget);
    expect(find.byTooltip('Focus mode'), findsOneWidget);
    expect(find.byTooltip('Bookmark article'), findsNothing);
    expect(find.byTooltip('Share article'), findsNothing);
    expect(find.text('View conversation'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the replies follow the end of the article', (tester) async {
    await open(tester);
    await tester.scrollUntilVisible(
      find.text('Thanks for this'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('End of article'), findsOneWidget);
    expect(find.text('Replies · 2'), findsOneWidget);
    expect(find.text('Post your reply'), findsOneWidget);
    expect(find.text('Great read'), findsOneWidget);
    // Past the end, the pill stays.
    expect(pill.hitTestable(), findsOneWidget);
  });

  testWidgets('the pill slides away reading down and comes back scrolling up', (
    tester,
  ) async {
    await open(tester);
    await tester.drag(reader, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(pill.hitTestable(), findsNothing);
    await tester.drag(reader, const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(pill.hitTestable(), findsOneWidget);
  });

  testWidgets('reading progress is full at the end of the article, not of '
      'the replies', (tester) async {
    await open(tester);
    final indicator = find.byWidgetPredicate(
      (widget) =>
          widget is LinearProgressIndicator &&
          widget.semanticsLabel == 'Reading progress',
    );
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('End of article'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(reader, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.widget<LinearProgressIndicator>(indicator).value, 1);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, lessThan(position.maxScrollExtent));
  });

  testWidgets('Reply in the pill opens the reply page for the post', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(inPill(byActionIcon(Icons.chat_bubble_outline)));
    await tester.pumpAndSettle();
    expect(find.text('reply composer'), findsOneWidget);
    expect(pushed, '/compose/reply/$_postId');
  });

  testWidgets('the reading position stays when the post arrives', (
    tester,
  ) async {
    final thread = Completer<pb.GetThreadResponse>();
    when(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer((_) => thread.future);
    await open(tester, settle: false);
    expect(pill, findsNothing);
    await tester.drag(reader, const Offset(0, -300));
    await tester.pump(const Duration(seconds: 1));
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    final before = position().pixels;
    expect(before, greaterThan(0));

    thread.complete(pb.GetThreadResponse(focal: _articlePost()));
    await tester.pumpAndSettle();
    expect(pill, findsOneWidget);
    expect(position().pixels, before);
  });

  testWidgets("Share in the pill copies the article's link", (tester) async {
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await open(tester);
    await tester.tap(inPill(byActionIcon(Icons.ios_share)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(copied, 'https://example.test/articles/$_articleId');
  });

  testWidgets('Bookmark in the pill saves the article post', (tester) async {
    final repository = BookmarksRepository(
      apiClient: ApiClient.withTransport(
        FakeTransport((procedure, input) async {
          expect(procedure, endsWith('/AddBookmark'));
          expect((input as engagement.AddBookmarkRequest).postId, _postId);
          return engagement.AddBookmarkResponse(
            state: engagement.BookmarkState(postId: _postId, bookmarked: true),
          );
        }),
      ),
      gate: ServiceFeatureGate(isEnabled: () => true),
      epoch: SessionEpoch(),
    );
    final bookmarks = BookmarksCubit(repository: repository);
    addTearDown(() async {
      await bookmarks.close();
      await repository.dispose();
    });
    await open(
      tester,
      features: const {'posts', 'replies', 'engagement', 'bookmarks'},
      bookmarks: bookmarks,
    );
    await tester.tap(inPill(byActionIcon(Icons.bookmark_border)));
    await tester.pumpAndSettle();
    expect(inPill(byActionIcon(Icons.bookmark)), findsOneWidget);
  });

  testWidgets('a draft has no pill and no replies', (tester) async {
    final draft = _record();
    await open(
      tester,
      record: ArticleRecord(
        draft: draft.draft,
        updatedAt: draft.updatedAt,
        authorName: 'Falkon1',
      ),
    );
    expect(pill, findsNothing);
    expect(find.text('Post your reply'), findsNothing);
    verifyNever(
      () => posts.getThread(
        any(),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
        sort: any(named: 'sort'),
      ),
    );
  });
}
