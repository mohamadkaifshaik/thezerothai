import 'package:dzeroth/core/feature_flags/shells_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/theme/text_size_cubit.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:drift/native.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/drawn_pictures.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/shells_harness.dart';

// How an article looks: to its readers, in its author's preview, and both
// without the frame.

const _id = 'article-0123456789ab';

/// A tablet lying down, where the library stands beside the page.
/// The author's library beside the page leaves the header its least room.
const _tabletLeast = ScreenLook(
  'tablet_least_light',
  Size(840, 1000),
  Brightness.light,
);
const _tabletWide = ScreenLook(
  'tablet_wide_light',
  Size(1024, 768),
  Brightness.light,
);

class _Articles extends Fake implements ArticlesRepository {
  _Articles(this.record);

  final ArticleRecord record;

  @override
  bool get canChooseReplyAudience => true;

  @override
  Future<ArticleRecord> get(String id) async => record;

  @override
  Future<ArticlePage> list({
    required bool published,
    String pageToken = '',
  }) async => ArticlePage(
    published ? _published : _drafts,
    draftCount: _drafts.length,
    publishedCount: _published.length,
  );
}

class _Posts extends Mock implements PostsRepository {}

class _Engagement extends Mock implements EngagementRepository {}

class _Saved extends Mock implements BookmarksRepository {}

class _Graph extends Mock implements GraphRepository {}

class _Plans extends Mock implements BeaconsRepository {}

ArticleBlock _text(
  String text, [
  ArticleBlockKind kind = ArticleBlockKind.paragraph,
]) => ArticleBlock(
  kind: kind,
  runs: [ArticleTextRun(text: text)],
);

ArticleRecord _article({
  bool published = true,
  bool mine = false,
  int more = 2,
}) => ArticleRecord(
  draft: ArticleDraft(
    id: _id,
    authorId: published && !mine ? 'priya' : 'uid-1',
    title: published ? 'Waiting for the 201' : 'Drawing the city slowly',
    coverMediaId: 'cover',
    blocks: [
      _text(
        'I started because my phone battery kept dying at Majestic. A pen '
        'does not need charging, and nobody asks you to repeat yourself when '
        'you are drawing.',
      ),
      _text(
        'The first week was all lampposts. They stand still, which is more '
        'than I can say for anything else on MG Road.',
      ),
      _text('Start with chairs', ArticleBlockKind.heading1),
      _text(
        'Every tea stall has one, and every one is broken in a different '
        'place.',
      ),
      _text('A soft pencil', ArticleBlockKind.bulletedListItem),
      _text('Paper you do not mind losing', ArticleBlockKind.bulletedListItem),
      _text('Nobody draws a chair wrong twice.', ArticleBlockKind.quote),
      for (var i = 0; i < more; i++)
        _text(
          'By the fourth week I could do the whole stop before the bus came, '
          'if the bus was late, and the bus is always late.',
        ),
    ],
  ),
  // Years old, so its day is always printed the same.
  updatedAt: DateTime(2020, 3, 14, 9, 30),
  publishedAt: published ? DateTime(2020, 3, 14, 9, 30) : null,
  authorName: published ? 'Priya Suresh' : '',
  authorHandle: published ? 'priya' : '',
  postId: published ? 'post-1' : '',
  coverUrl: 'https://media.test/cover.jpg',
  publicationCaption:
      'A sketchbook changes how you wait for the bus. Notes from forty '
      'mornings around Bengaluru.',
);

ArticleRecord _row(
  String id,
  String title, {
  String cover = '',
  DateTime? at,
  int? views,
  int replies = 0,
}) => ArticleRecord(
  draft: ArticleDraft(id: id, authorId: 'uid-1', title: title),
  updatedAt: at ?? DateTime(2020, 3, 14, 9, 30),
  publishedAt: at,
  postId: at == null ? '' : 'post-$id',
  coverUrl: cover,
  viewCount: views,
  replyCount: replies,
);

const _cover = 'https://media.test/cover.jpg';

final _drafts = [
  _row(_id, 'Drawing the city slowly', cover: _cover),
  _row('article-draft-00000002', ''),
];

final _published = [
  _row(
    'article-live-000000001',
    'Pens that survive the monsoon',
    cover: _cover,
    at: DateTime(2020, 2, 14, 9),
    views: 1240,
    replies: 21,
  ),
  _row(
    'article-live-000000002',
    'A field guide to filter coffee foam',
    cover: _cover,
    at: DateTime(2020, 2, 2, 9),
    views: 860,
    replies: 14,
  ),
];

void main() {
  setUpAll(() async {
    registerFallbackValue(pb.ReplySort.REPLY_SORT_UNSPECIFIED);
    useDrawnPictures();
    await loadScreenFonts();
  });

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    required String location,
    bool published = true,
    bool mine = false,
    int more = 2,
  }) async {
    final posts = _Posts();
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
        focal: pb.PostView(
          post: pb.Post(
            postId: 'post-1',
            author: common.AuthorSnapshot(userId: 'priya', handle: 'priya'),
            likeCount: Int64(96),
            replyCount: Int64(21),
            repostCount: Int64(12),
          ),
        ),
      ),
    );
    final relationship = graph.Relationship(userId: 'priya');
    final people = _Graph();
    when(() => people.cached(any())).thenReturn(relationship);
    when(() => people.relationshipsFor(any()))
        .thenAnswer((_) async => {'priya': relationship});
    when(() => people.relationshipChanges)
        .thenAnswer((_) => const Stream.empty());
    final plans = _Plans();
    when(() => plans.listHosted(any())).thenAnswer(
      (_) async => HostedPlans(
        views: [
          beaconView(
            title: 'Sketch the flower market',
            startAt: DateTime(2099, 6, 7, 6, 15),
            organiserName: 'Priya Suresh',
          ),
        ],
        hosted: 1,
      ),
    );
    final engagement = EngagementCubit(repository: _Engagement());
    addTearDown(engagement.close);
    final saved = _Saved();
    when(() => saved.events).thenAnswer((_) => const Stream.empty());
    final bookmarks = BookmarksCubit(repository: saved);
    addTearDown(bookmarks.close);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final size = TextSizeCubit(DatabaseTextSizeStore(db));
    addTearDown(size.close);
    await pumpShellsApp(
      tester,
      location: location,
      size: look.size,
      brightness: look.brightness,
      textScale: look.textScale,
      flags: {
        kFeatureShells,
        'posts',
        'replies',
        'engagement',
        'bookmarks',
        'graph',
        'article_images',
        'beacons',
      },
      profile: identity.Profile(
        userId: 'uid-1',
        handle: 'ira',
        displayName: 'Ira Menon',
      ),
      wrap: (app) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ArticlesRepository>.value(
            value: _Articles(
              _article(published: published, mine: mine, more: more),
            ),
          ),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<GraphRepository>.value(value: people),
          RepositoryProvider<BeaconsRepository>.value(value: plans),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: engagement),
            BlocProvider.value(value: bookmarks),
            BlocProvider.value(value: size),
          ],
          child: ShareLinksScope(
            links: const ShareLinks(origin: 'https://dzeroth.test'),
            child: app,
          ),
        ),
      ),
    );
    // Pictures drawn smaller than they are take longer to decode.
    await loadDrawnPictures(tester, rounds: 12);
  }

  final reader = AppRouter.articlePath(_id);
  final editor = AppRouter.articleEditPath(_id);

  pictureScreen(
    'article',
    (tester, look) => open(tester, look, location: reader),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('article_end', (tester, look) async {
    await open(tester, look, location: reader);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();
  }, looks: [kPhoneLight, kTabletLight]);
  pictureScreen(
    'article_focus',
    (tester, look) => open(tester, look, location: '$reader/focus', more: 60),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'article_preview',
    (tester, look) =>
        open(tester, look, location: '$editor/preview', published: false),
    looks: [...kScreenLooks, _tabletLeast, kPhoneLargeText],
  );
  pictureScreen('article_preview_card', (tester, look) async {
    await open(tester, look, location: '$editor/preview', published: false);
    await tester.tap(
      find.text(look.width < 600 ? 'Card in the feed' : 'Feed card'),
    );
    await tester.pumpAndSettle();
  }, looks: [kPhoneLight, kTabletLight]);
  pictureScreen(
    'article_preview_focus',
    (tester, look) =>
        open(tester, look, location: '$editor/preview/focus', published: false),
    looks: [...kScreenLooks, kPhoneLargeText],
  );

  pictureScreen(
    'articles',
    (tester, look) =>
        open(tester, look, location: AppRouter.articlesPath, published: false),
    looks: [...kScreenLooks, _tabletWide, kPhoneLargeText],
  );
  pictureScreen(
    'article_editor',
    (tester, look) => open(tester, look, location: editor, published: false),
    looks: [...kScreenLooks, _tabletWide, kPhoneLargeText],
  );
  pictureScreen('article_editor_focus', (tester, look) async {
    await open(tester, look, location: '$editor/focus', published: false);
    final text = find.textContaining(
      'The first week',
      findRichText: true,
      skipOffstage: false,
    );
    await tester.ensureVisible(text.first);
    await tester.pumpAndSettle();
    final controller = tester.widget<EditableText>(text.first).controller;
    await tester.tap(text.first);
    await tester.pump();
    controller.selection = const TextSelection(
      baseOffset: 23,
      extentOffset: 32,
    );
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen('article_update', (tester, look) async {
    await open(tester, look, location: '$editor/update', mine: true);
    await tester.enterText(
      find.byKey(const Key('article-title')),
      'Waiting for the 201, again',
    );
    await tester.pump(const Duration(seconds: 1));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, _tabletWide, kPhoneLargeText]);
}
