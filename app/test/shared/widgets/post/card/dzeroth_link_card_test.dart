import 'dart:async';

import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/articles/domain/article.dart';
import 'package:dzeroth/features/articles/domain/articles_repository.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart' show VideoLabel;
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as communities;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as lists;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/embedded_post_card.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card_link_preview.dart';
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_network_image.dart';
import 'package:dzeroth/shared/widgets/primitives/display/dz_mark.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

class _Posts extends Mock implements PostsRepository {}

class _Identity extends Mock implements IdentityRepository {}

class _Communities extends Mock implements CommunitiesRepository {}

class _Lists extends Mock implements ListsRepository {}

class _Articles extends Mock implements ArticlesRepository {}

class _Graph extends Mock implements GraphRepository {}

const _origin = 'https://dzeroth.com';
const _id = '1000000000000000001';

pb.PostView _post({String text = '', int photos = 0}) => pb.PostView(
  post: pb.Post(
    postId: _id,
    text: text,
    author: common.AuthorSnapshot(
      userId: 'u1',
      handle: 'asha',
      displayName: 'Asha',
      subscriptionVerified: true,
    ),
    media: [
      for (var i = 0; i < photos; i++)
        common.MediaRef(
          mediaId: 'm$i',
          url: 'https://media.example.com/$i.jpg',
          thumbUrl: 'https://media.example.com/$i-thumb.jpg',
          width: 800,
          height: 600,
          contentType: 'image/jpeg',
        ),
    ],
  ),
);

void main() {
  late _Posts posts;
  late _Identity people;
  late _Communities groups;
  late _Lists userLists;
  late _Articles articles;
  late _Graph relations;

  setUp(() {
    forgetInternalLinkPreviews();
    posts = _Posts();
    people = _Identity();
    groups = _Communities();
    userLists = _Lists();
    articles = _Articles();
    relations = _Graph();
  });

  Future<void> show(
    WidgetTester tester,
    String path, {
    bool compact = false,
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<PostsRepository>.value(value: posts),
        RepositoryProvider<IdentityRepository>.value(value: people),
        RepositoryProvider<CommunitiesRepository>.value(value: groups),
        RepositoryProvider<ListsRepository>.value(value: userLists),
        RepositoryProvider<ArticlesRepository>.value(value: articles),
        RepositoryProvider<GraphRepository>.value(value: relations),
      ],
      child: ShareLinksScope(
        links: const ShareLinks(origin: _origin),
        child: MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: PostLinkPreview(
                key: ValueKey('$path$compact'),
                uri: Uri.parse('$_origin$path'),
                compact: compact,
                onTap: onTap ?? () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );

  void answer(pb.PostView view) =>
      when(() => posts.getPost(_id)).thenAnswer((_) async => view);

  testWidgets('a post is drawn as the post: who, what and its photo', (
    tester,
  ) async {
    answer(_post(text: 'Sunset from the bridge', photos: 1));
    var taps = 0;
    await show(tester, '/post/$_id', onTap: () => taps++);
    await tester.pump();
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('@asha'), findsOneWidget);
    expect(find.text('Sunset from the bridge'), findsOneWidget);
    expect(find.byType(PostMedia), findsOneWidget);
    expect(find.text('D0'), findsNothing);
    expect(find.text('dzeroth.com'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('^Post by Asha, .*with 1 photo')),
      findsOneWidget,
    );
    await tester.tap(find.text('Sunset from the bridge'));
    expect(taps, 1);
  });

  testWidgets('large text keeps the name of who posted it', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final view = _post(text: 'Sunset');
    // Old enough to print the full date, the longest there is.
    view.post.createdAt = Timestamp.fromDateTime(
      DateTime.now().subtract(const Duration(days: 800)),
    );
    answer(view);
    await show(tester, '/post/$_id');
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text('Asha')).width, greaterThan(60));
  });

  testWidgets('a post of only a photo shows the photo, not a bare name', (
    tester,
  ) async {
    answer(_post(photos: 1));
    await show(tester, '/post/$_id');
    await tester.pump();
    expect(find.byType(PostMedia), findsOneWidget);
  });

  testWidgets('in a narrow place a post is one short row', (tester) async {
    answer(_post(photos: 1));
    await show(tester, '/post/$_id', compact: true);
    await tester.pump();
    expect(find.byType(EmbeddedPostCard), findsNothing);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Post with 1 photo'), findsOneWidget);
    expect(find.byType(VerifiedBadge), findsOneWidget);
  });

  testWidgets('that row marks a video, and shows nothing of one marked as '
      'sensitive', (tester) async {
    for (final (labels, pictures, icon) in [
      (0, findsOneWidget, DzIcons.play),
      (VideoLabel.ai.bit, findsOneWidget, DzIcons.play),
      (VideoLabel.violence.bit, findsNothing, DzIcons.eyeOff),
    ]) {
      forgetInternalLinkPreviews();
      final view = _post(photos: 1);
      view.post.media.single
        ..contentType = 'video/mp4'
        ..videoLabels = labels;
      answer(view);
      await show(tester, '/post/$_id', compact: true);
      await tester.pump();
      expect(find.byType(AppNetworkImage), pictures, reason: '$labels');
      expect(
        find.byWidgetPredicate((w) => w is DzIcon && w.data == icon),
        findsOneWidget,
        reason: '$labels',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a post of someone the viewer blocked stays hidden', (
    tester,
  ) async {
    answer(_post(text: 'secret'));
    when(() => relations.cached('u1'))
        .thenReturn(graph.Relationship(userId: 'u1', blocking: true));
    for (final compact in [false, true]) {
      await show(tester, '/post/$_id', compact: compact);
      await tester.pump();
      expect(find.text('You blocked this account'), findsOneWidget);
      expect(find.text('secret'), findsNothing);
      expect(find.text('Asha'), findsNothing);
    }
  });

  testWidgets('a post that is gone says so beside the logo, and is not asked '
      'for again', (tester) async {
    when(() => posts.getPost(_id))
        .thenAnswer((_) async => throw const NotFoundException('gone'));
    for (var i = 0; i < 2; i++) {
      await show(tester, '/post/$_id');
      await tester.pump();
      expect(find.byType(DzLogo), findsOneWidget);
      expect(find.text('dzeroth post'), findsOneWidget);
      expect(find.text("This post isn't available"), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
    verify(() => posts.getPost(_id)).called(1);
  });

  testWidgets('offline: the logo and a way in; asked again next time', (
    tester,
  ) async {
    when(() => posts.getPost(_id))
        .thenAnswer((_) async => throw const NetworkException('offline'));
    await show(tester, '/post/$_id');
    await tester.pump();
    expect(find.text('Tap to open'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    answer(_post(text: 'back again'));
    await show(tester, '/post/$_id');
    await tester.pump();
    expect(find.text('back again'), findsOneWidget);
  });

  testWidgets('scrolled back to, it is whole in its first frame', (
    tester,
  ) async {
    final answered = Completer<pb.PostView>();
    when(() => posts.getPost(_id)).thenAnswer((_) => answered.future);
    await show(tester, '/post/$_id');
    expect(find.text('Loading…'), findsOneWidget);
    answered.complete(_post(text: 'Sunset'));
    await tester.pump();
    await tester.pump();
    final height = tester.getSize(find.byType(PostLinkPreview)).height;
    await tester.pumpWidget(const SizedBox());

    await show(tester, '/post/$_id');
    expect(find.text('Sunset'), findsOneWidget);
    expect(tester.getSize(find.byType(PostLinkPreview)).height, height);
    verify(() => posts.getPost(_id)).called(1);
  });

  testWidgets('a profile, a community, a list and an article say what they '
      'are', (tester) async {
    when(() => people.getProfile(handle: 'asha')).thenAnswer(
      (_) async => identity.Profile(
        handle: 'asha',
        displayName: 'Asha',
        followersCount: Int64(1200),
      ),
    );
    when(() => groups.getCommunity(_id, publishIf: any(named: 'publishIf')))
        .thenAnswer(
          (_) async => communities.GetCommunityResponse(
            community: communities.Community(
              communityId: _id,
              name: 'City Walkers',
              memberCount: Int64(1),
            ),
          ),
        );
    when(() => userLists.getList(_id, publishIf: any(named: 'publishIf')))
        .thenAnswer(
          (_) async => lists.ListInfo(
            listId: _id,
            name: 'Bridge news',
            memberCount: 7,
            owner: common.AuthorSnapshot(handle: 'ravi'),
          ),
        );
    when(() => articles.get('article-0123456789')).thenAnswer(
      (_) async => ArticleRecord(
        draft: ArticleDraft(
          id: 'article-0123456789',
          authorId: 'u1',
          title: 'Why bridges fall',
        ),
        updatedAt: DateTime.now(),
        authorName: 'Asha',
      ),
    );
    for (final (path, title, line) in [
      ('/profile/asha', 'Asha', '@asha · 1.2K followers'),
      ('/communities/$_id', 'City Walkers', 'Community · 1 member'),
      ('/lists/$_id', 'Bridge news', 'List · 7 people · @ravi'),
      ('/articles/article-0123456789', 'Why bridges fall', 'Article by Asha'),
      ('/rankings/creator/asha', "@asha's rank", 'Rankings'),
    ]) {
      await show(tester, path);
      await tester.pump();
      expect(find.text(title), findsOneWidget, reason: path);
      expect(find.text(line), findsOneWidget, reason: path);
      expect(find.byType(DzLogo), findsNothing, reason: path);
    }
    await show(tester, '/profile/asha');
    expect(find.byType(AppAvatar), findsOneWidget);
  });

  testWidgets('any other page of ours is the logo, never a raw path', (
    tester,
  ) async {
    for (final path in ['', '/privacy.html', '/settings/delete-account']) {
      await show(tester, path);
      await tester.pump();
      expect(find.byType(DzLogo), findsOneWidget, reason: path);
      expect(find.textContaining('/'), findsNothing, reason: path);
    }
  });

  testWidgets('another site keeps its link card', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: ShareLinksScope(
          links: const ShareLinks(origin: _origin),
          child: Scaffold(
            body: PostLinkPreview(
              uri: Uri.parse('https://dzeroth.com.example.net/post/$_id'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DzLogo), findsNothing);
    expect(find.text('dzeroth.com.example.net'), findsOneWidget);
  });
}
