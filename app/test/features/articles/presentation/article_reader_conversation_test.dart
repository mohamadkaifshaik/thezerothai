import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/text_size_cubit.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/articles/presentation/articles_screen.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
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

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/beacons_fixtures.dart';

class _Articles extends Fake implements ArticlesRepository {
  _Articles(this.record);

  final ArticleRecord record;

  @override
  Future<ArticleRecord> get(String id) async => record;
}

class _Posts extends Mock implements PostsRepository {}

class _Engagement extends Mock implements EngagementRepository {}

class _Plans extends Mock implements BeaconsRepository {}

class _MemoryTheme implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

class _MemoryTextSize implements TextSizeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

class _Moderation extends Mock implements ModerationRepository {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _articleId = 'a1';
const _postId = 'article-post';

ArticleRecord _record({
  int paragraphs = 30,
  String authorId = 'author',
  List<ArticleBlock> lead = const [],
}) => ArticleRecord(
  draft: ArticleDraft(
    id: _articleId,
    authorId: authorId,
    title: 'How to plan a walk',
    blocks: [
      ...lead,
      ...List.generate(
        paragraphs,
        (_) => ArticleBlock(
          kind: ArticleBlockKind.paragraph,
          runs: [ArticleTextRun(text: 'Pick a route and invite a friend.')],
        ),
      ),
    ],
  ),
  updatedAt: DateTime.now().subtract(const Duration(days: 1)),
  publishedAt: DateTime.now().subtract(const Duration(days: 1)),
  authorName: 'Falkon1',
  authorHandle: 'falkon',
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

// The reader of a published article: the action bar under the page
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
    Size size = const Size(390, 844),
    ThemeData? theme,
    ModerationRepository? moderation,
    BeaconsRepository? plans,
    ThemeModeCubit? mode,
    TextSizeCubit? textSize,
    String location = '/articles/$_articleId',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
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
      initialLocation: location,
      routes: [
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
        GoRoute(
          path: '/plans/:id',
          builder: (_, state) {
            pushed = state.uri.path;
            return const Scaffold(body: Text('plan'));
          },
        ),
        GoRoute(
          path: '/profile/:handle',
          builder: (_, state) {
            pushed = state.uri.path;
            return const Scaffold(body: Text('profile'));
          },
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
          if (plans != null)
            RepositoryProvider<BeaconsRepository>.value(value: plans),
          if (moderation != null)
            RepositoryProvider<ModerationRepository>.value(value: moderation),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<EngagementCubit>.value(value: engagement),
            if (bookmarks != null)
              BlocProvider<BookmarksCubit>.value(value: bookmarks),
            if (mode != null) BlocProvider<ThemeModeCubit>.value(value: mode),
            if (textSize != null)
              BlocProvider<TextSizeCubit>.value(value: textSize),
          ],
          child: ShareLinksScope(
            links: const ShareLinks(origin: 'https://example.test'),
            child: MaterialApp.router(
              routerConfig: router,
              theme: theme ?? appLightTheme,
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

  final bar = find.byKey(const ValueKey('article-action-bar'));
  Finder inBar(Finder finder) => find.descendant(of: bar, matching: finder);
  final reader = find.byType(CustomScrollView).first;

  testWidgets('the bar carries the post actions; the header has Focus '
      'mode and no Bookmark or Share', (tester) async {
    await open(tester);
    expect(bar.hitTestable(), findsOneWidget);
    expect(inBar(byActionIcon(Icons.chat_bubble_outline)), findsOneWidget);
    expect(inBar(byActionIcon(Icons.repeat)), findsOneWidget);
    expect(inBar(byActionIcon(Icons.favorite_border)), findsOneWidget);
    expect(inBar(byActionIcon(Icons.ios_share)), findsOneWidget);
    expect(inBar(find.text('12')), findsOneWidget);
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
    expect(find.text('2 replies'), findsOneWidget);
    expect(find.text('Post your reply'), findsOneWidget);
    expect(find.text('Great read'), findsOneWidget);
    // Past the end, the bar stays.
    expect(bar.hitTestable(), findsOneWidget);
  });

  testWidgets('the header and the bar stay in place while reading', (
    tester,
  ) async {
    await open(tester);
    final header = find.byTooltip('Back');
    final before = (tester.getRect(header), tester.getRect(bar));
    await tester.drag(reader, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect((tester.getRect(header), tester.getRect(bar)), before);
    expect(bar.hitTestable(), findsOneWidget);
  });

  testWidgets('reading progress is full at the end of the article, not of '
      'the replies', (tester) async {
    await open(tester);
    final indicator = find.byWidgetPredicate(
      (widget) =>
          widget is LinearProgressIndicator &&
          widget.semanticsLabel == 'Reading progress',
    );
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    double? progress() =>
        tester.widget<LinearProgressIndicator>(indicator).value;
    // Up to the last paragraph, with the replies still below it.
    while (progress()! < 1) {
      position.jumpTo(position.pixels + 40);
      await tester.pump();
    }
    expect(position.pixels, lessThan(position.maxScrollExtent));
  });

  testWidgets('Reply in the bar opens the reply page for the post', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(inBar(byActionIcon(Icons.chat_bubble_outline)));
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
    expect(bar, findsNothing);
    await tester.drag(reader, const Offset(0, -300));
    await tester.pump(const Duration(seconds: 1));
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    final before = position().pixels;
    expect(before, greaterThan(0));

    thread.complete(pb.GetThreadResponse(focal: _articlePost()));
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);
    expect(position().pixels, before);
  });

  testWidgets("Share in the bar copies the article's link", (tester) async {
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
    await tester.tap(inBar(byActionIcon(Icons.ios_share)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(copied, 'https://example.test/articles/$_articleId');
  });

  testWidgets('Save in the bar saves the article post', (tester) async {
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
    await tester.tap(inBar(byActionIcon(Icons.bookmark_border)));
    await tester.pumpAndSettle();
    expect(inBar(byActionIcon(Icons.bookmark)), findsOneWidget);
  });

  testWidgets('a draft has no bar and no replies', (tester) async {
    final draft = _record();
    await open(
      tester,
      record: ArticleRecord(
        draft: draft.draft,
        updatedAt: draft.updatedAt,
        authorName: 'Falkon1',
      ),
    );
    expect(bar, findsNothing);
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

  // Phase 3: the same reader at every width, in both themes.
  for (final size in const [Size(360, 780), Size(768, 1024), Size(1280, 800)]) {
    for (final dark in [false, true]) {
      testWidgets('${size.width.toInt()} dp ${dark ? 'dark' : 'light'}: the '
          'bar, the byline, the menu and the replies, in a centred column', (
        tester,
      ) async {
        await open(
          tester,
          size: size,
          theme: dark ? appDarkTheme : appLightTheme,
        );
        expect(tester.takeException(), isNull);
        expect(bar.hitTestable(), findsOneWidget);
        // In the header under the title, and in the byline.
        expect(find.text('Falkon1'), findsNWidgets(2));
        expect(find.byKey(const ValueKey('article-byline')), findsOneWidget);
        // The column: at most 640, centred.
        final title = tester.getRect(find.text('How to plan a walk').first);
        expect(title.width, lessThanOrEqualTo(640));
        expect(title.center.dx, moreOrLessEquals(size.width / 2, epsilon: 1));
        // Every bar action is at least 48 dp square.
        for (final tooltip in ['Back', 'Focus mode', 'More options']) {
          final box = tester.getSize(
            find
                .ancestor(
                  of: find.byTooltip(tooltip),
                  matching: find.byWidgetPredicate(
                    (w) => w is IconButton || w is PopupMenuButton,
                  ),
                )
                .first,
          );
          expect(box.width, greaterThanOrEqualTo(48), reason: tooltip);
          expect(box.height, greaterThanOrEqualTo(48), reason: tooltip);
        }
        await tester.scrollUntilVisible(
          find.text('Great read'),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Great read'), findsOneWidget);
      });
    }
  }

  testWidgets('the byline opens the author’s profile with a 48 dp target', (
    tester,
  ) async {
    await open(tester, size: const Size(1280, 800));
    final byline = find.byKey(const ValueKey('article-byline'));
    expect(tester.getSize(byline).height, greaterThanOrEqualTo(48));
    await tester.tap(byline);
    await tester.pumpAndSettle();
    expect(pushed, '/profile/falkon');
  });

  testWidgets('a viewer’s menu: Copy link and Report, no Delete', (
    tester,
  ) async {
    await open(
      tester,
      features: const {'posts', 'replies', 'engagement', 'reports'},
      moderation: _Moderation(),
    );
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text('Report article'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Edit article'), findsNothing);
  });

  testWidgets('the author’s menu: Copy link and Delete, no Report', (
    tester,
  ) async {
    await open(
      tester,
      record: _record(authorId: 'me'),
      features: const {'posts', 'replies', 'engagement', 'reports'},
      moderation: _Moderation(),
    );
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Report article'), findsNothing);
    expect(find.text('Edit article'), findsOneWidget);
    // Delete asks first, and says what goes with it.
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete published article?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('a link in the text opens only after the reader confirms', (
    tester,
  ) async {
    await open(
      tester,
      record: _record(
        lead: [
          ArticleBlock(
            kind: ArticleBlockKind.paragraph,
            runs: [
              ArticleTextRun(
                text: 'the route map',
                link: 'https://example.org/map',
              ),
            ],
          ),
        ],
      ),
    );
    // No raw URL button under the block any more.
    expect(
      find.widgetWithText(AppPillButton, 'https://example.org/map'),
      findsNothing,
    );
    await tester.tap(find.textContaining('the route map', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Open this link?'), findsOneWidget);
    expect(find.text('This leaves DZEROTH for example.org.'), findsOneWidget);
    expect(find.text('https://example.org/map'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Open this link?'), findsNothing);
  });

  group('the author’s next plan', () {
    const flags = {'posts', 'replies', 'engagement', 'beacons'};
    late _Plans plans;

    setUp(() {
      plans = _Plans();
      when(() => plans.listHosted(any())).thenAnswer(
        (_) async => HostedPlans(
          views: [
            beaconView(
              title: 'Walk by the harbour',
              startAt: DateTime.now().add(const Duration(days: 3)),
            ),
          ],
          hosted: 1,
        ),
      );
    });

    testWidgets('closes the article, read once past its middle', (
      tester,
    ) async {
      await open(tester, plans: plans, features: flags);
      verifyNever(() => plans.listHosted(any()));
      await tester.scrollUntilVisible(
        find.text('Walk by the harbour'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      verify(() => plans.listHosted('author')).called(1);
      expect(find.text('Hosting next'), findsOneWidget);
      await tester.tap(find.text('Walk by the harbour'));
      await tester.pumpAndSettle();
      expect(pushed, startsWith('/plans/'));
    });

    testWidgets('not under one’s own article, nor in focus mode', (
      tester,
    ) async {
      await open(
        tester,
        plans: plans,
        features: flags,
        record: _record(authorId: 'me', paragraphs: 1),
      );
      expect(find.text('Hosting next'), findsNothing);
      await open(
        tester,
        plans: plans,
        features: flags,
        record: _record(paragraphs: 1),
        location: '/articles/$_articleId/focus',
      );
      expect(find.text('Hosting next'), findsNothing);
      verifyNever(() => plans.listHosted(any()));
    });
  });

  group('focus mode', () {
    const focus = '/articles/$_articleId/focus';

    testWidgets('the text only: no actions, no Follow, no replies', (
      tester,
    ) async {
      await open(tester, location: focus);
      expect(bar, findsNothing);
      expect(find.text('Replies'), findsNothing);
      expect(find.byTooltip('More options'), findsNothing);
      expect(find.text('1 min left'), findsOneWidget);
      verifyNever(
        () => posts.getThread(
          any(),
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
          sort: any(named: 'sort'),
        ),
      );
    });

    testWidgets('a phone: the controls go reading on, and come back at a tap '
        'or scrolling up', (tester) async {
      await open(tester, location: focus);
      final leave = find.byTooltip('Leave focus mode');
      expect(leave.hitTestable(), findsOneWidget);
      await tester.drag(reader, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(leave, findsNothing);
      await tester.tapAt(const Offset(195, 400));
      await tester.pumpAndSettle();
      expect(leave.hitTestable(), findsOneWidget);
      await tester.drag(reader, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(leave, findsNothing);
      await tester.drag(reader, const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(leave.hitTestable(), findsOneWidget);
    });

    testWidgets('text size and theme are one tap away', (tester) async {
      final mode = ThemeModeCubit(_MemoryTheme());
      final size = TextSizeCubit(_MemoryTextSize());
      addTearDown(mode.close);
      addTearDown(size.close);
      await open(tester, location: focus, mode: mode, textSize: size);
      await tester.tap(find.byTooltip('Dark theme'));
      await tester.pumpAndSettle();
      expect(mode.state, ThemeMode.dark);
      await tester.tap(find.byTooltip('Text size'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('130%'));
      await tester.pumpAndSettle();
      expect(size.state, AppTextSize.larger);
    });

    testWidgets('Leave focus mode is the article', (tester) async {
      await open(tester, location: focus);
      await tester.tap(find.byTooltip('Leave focus mode'));
      await tester.pumpAndSettle();
      expect(bar, findsOneWidget);
      expect(find.byTooltip('Focus mode'), findsOneWidget);
    });
  });
}
