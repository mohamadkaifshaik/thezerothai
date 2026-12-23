import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/community_hidden_posts_screen.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

final _now = DateTime.now();

pb.HiddenCommunityPost _hidden(String id, {bool reply = false, int? hoursAgo}) {
  final p = pb.HiddenCommunityPost(postId: id, isReply: reply);
  if (hoursAgo != null) {
    p.hiddenAt = ts.Timestamp.fromDateTime(
      _now.subtract(Duration(hours: hoursAgo)).toUtc(),
    );
  }
  return p;
}

const _a = '0000000000000000901';
const _b = '0000000000000000902';
const _c = '0000000000000000903';

void main() {
  late _MockCommunities communities;
  late MockPostsRepository posts;

  setUp(() {
    communities = _MockCommunities();
    posts = MockPostsRepository();
    when(() => posts.getPost(any())).thenAnswer((i) async {
      final id = i.positionalArguments.first as String;
      if (id == _c) throw const NotFoundException('post not found');
      return posts_pb.PostView(
        post: posts_pb.Post(
          postId: id,
          text: 'Text of $id',
          author: common.AuthorSnapshot(handle: 'riya'),
        ),
      );
    });
  });

  /// Pages by token: '' answers [first]; each token answers its entry.
  void stubPages(
    HiddenPostsPage first, {
    Map<String, HiddenPostsPage> more = const {},
    Object? error,
  }) {
    when(
      () => communities.listHiddenPosts(
        communityId: any(named: 'communityId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((i) async {
      if (error != null) throw error;
      final token = i.namedArguments[#pageToken] as String;
      return token.isEmpty ? first : more[token]!;
    });
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800)}) =>
      pumpThemed(
        tester,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CommunitiesRepository>.value(value: communities),
            RepositoryProvider<PostsRepository>.value(value: posts),
          ],
          child: CommunityHiddenPostsScreen(communityId: '77', now: _now),
        ),
        size: size,
        useScaffold: false,
      );

  testWidgets('rows show the kind, author, text and hide time; a gone post '
      'says so', (tester) async {
    stubPages(
      HiddenPostsPage(
        posts: [
          _hidden(_a, hoursAgo: 2),
          _hidden(_b, reply: true),
          _hidden(_c, hoursAgo: 30),
        ],
      ),
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Post by @riya'), findsOneWidget);
    expect(find.text('Text of $_a'), findsOneWidget);
    expect(find.text('Hidden 2h'), findsOneWidget);
    expect(find.text('Reply by @riya'), findsOneWidget);
    expect(find.text('This post is no longer available.'), findsOneWidget);
    expect(find.text('Restore'), findsNWidgets(3));
    expectNoOverflow(tester);
  });

  testWidgets('Restore takes the row out and says so', (tester) async {
    stubPages(HiddenPostsPage(posts: [_hidden(_a), _hidden(_b)]));
    when(
      () => communities.restorePost(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '77',
        postId: _a,
      ),
    ).thenAnswer((_) async {});
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();
    expect(find.text('Text of $_a'), findsNothing);
    expect(find.text('Text of $_b'), findsOneWidget);
    expect(find.text('Restored to the Community.'), findsOneWidget);
  });

  testWidgets('a failed Restore keeps the row with a sentence', (tester) async {
    stubPages(HiddenPostsPage(posts: [_hidden(_a)]));
    when(
      () => communities.restorePost(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: any(named: 'communityId'),
        postId: any(named: 'postId'),
      ),
    ).thenThrow(
      CommunityForbiddenException(CommunityForbiddenReason.notModerator),
    );
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('Text of $_a'), findsOneWidget);
    expect(find.text('Only moderators can do that.'), findsOneWidget);
  });

  testWidgets('an empty page that has more loads the next one at once', (
    tester,
  ) async {
    stubPages(
      const HiddenPostsPage(posts: [], nextPageToken: 't1'),
      more: {
        't1': HiddenPostsPage(posts: [_hidden(_b)]),
      },
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Text of $_b'), findsOneWidget);
    expect(find.text('No hidden posts'), findsNothing);
  });

  testWidgets('nothing hidden is an empty state', (tester) async {
    stubPages(const HiddenPostsPage(posts: []));
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('No hidden posts'), findsOneWidget);
  });

  testWidgets('a member gets the locked sentence, not an error', (
    tester,
  ) async {
    stubPages(
      const HiddenPostsPage(posts: []),
      error: CommunityForbiddenException(CommunityForbiddenReason.notModerator),
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Only moderators can do that.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a failed load offers Retry', (tester) async {
    stubPages(
      const HiddenPostsPage(posts: []),
      error: const NetworkException('offline'),
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('no overflow at 2x text on a narrow phone', (tester) async {
    stubPages(HiddenPostsPage(posts: [_hidden(_a, hoursAgo: 1)]));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, size: const Size(320, 700));
    await tester.pumpAndSettle();
    expectNoOverflow(tester);
    expect(
      tester.getSize(find.widgetWithText(AppPillButton, 'Restore')).height,
      greaterThanOrEqualTo(48),
    );
  });
}
