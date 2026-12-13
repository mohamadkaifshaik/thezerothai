import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/community_pending_posts_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

final _now = DateTime.now();

pb.PendingCommunityPost _post(
  String id,
  String handle, {
  String text = 'A post for review',
  int hoursAgo = 1,
  int media = 0,
  bool quote = false,
}) => pb.PendingCommunityPost(
  postId: id,
  author: handle.isEmpty
      ? null
      : common.AuthorSnapshot(
          userId: 'uid-$handle',
          handle: handle,
          displayName: 'Person $handle',
        ),
  text: text,
  mediaCount: media,
  isQuote: quote,
  createdAt: ts.Timestamp.fromDateTime(
    _now.subtract(Duration(hours: hoursAgo)).toUtc(),
  ),
);

void main() {
  late _MockCommunities communities;

  setUp(() => communities = _MockCommunities());

  void stubPage(List<pb.PendingCommunityPost> rows, {Object? error}) {
    when(
      () => communities.listPendingPosts(
        communityId: any(named: 'communityId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async {
      if (error != null) throw error;
      return PendingPostsPage(posts: rows);
    });
  }

  void stubDecide({Object? error}) {
    when(
      () => communities.decidePost(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: any(named: 'communityId'),
        postId: any(named: 'postId'),
        approve: any(named: 'approve'),
      ),
    ).thenAnswer((_) async {
      if (error != null) throw error;
    });
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800)}) =>
      pumpThemed(
        tester,
        RepositoryProvider<CommunitiesRepository>.value(
          value: communities,
          child: CommunityPendingPostsScreen(communityId: '77', now: _now),
        ),
        size: size,
        useScaffold: false,
      );

  testWidgets('lists the waiting posts with author, text and extras', (
    tester,
  ) async {
    stubPage([
      _post('1', 'asha', hoursAgo: 3, media: 2, quote: true),
      _post('2', 'ben', text: 'Second'),
    ]);
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Posts to review'), findsOneWidget);
    expect(find.text('Person asha'), findsOneWidget);
    expect(find.text('@asha · 3h'), findsOneWidget);
    expect(find.text('A post for review'), findsOneWidget);
    expect(find.text('Quote · 2 photos or videos'), findsOneWidget);
    expect(find.text('Approve'), findsNWidgets(2));
    expect(find.text('Decline'), findsNWidgets(2));
    verify(
      () => communities.listPendingPosts(
        communityId: '77',
        pageSize: any(named: 'pageSize'),
        pageToken: '',
      ),
    ).called(1);
    expectNoOverflow(tester);
  });

  testWidgets('Approve and Decline decide the post and take the row out', (
    tester,
  ) async {
    stubPage([_post('1', 'asha'), _post('2', 'ben', text: 'Second')]);
    stubDecide();
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Approve post by Person asha'));
    await tester.pumpAndSettle();
    expect(find.text('Person asha'), findsNothing);
    expect(
      find.text('Post approved. It now shows in the community.'),
      findsOneWidget,
    );
    verify(
      () => communities.decidePost(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '77',
        postId: '1',
        approve: true,
      ),
    ).called(1);
    await tester.tap(find.bySemanticsLabel('Decline post by Person ben'));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsNothing);
    expect(find.text('Nothing to review'), findsOneWidget);
    verify(
      () => communities.decidePost(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '77',
        postId: '2',
        approve: false,
      ),
    ).called(1);
  });

  testWidgets('a refused decision keeps the row and says why', (tester) async {
    stubPage([_post('1', 'asha')]);
    stubDecide(
      error: CommunityStateException(CommunityStateReason.communityArchived),
    );
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Approve post by Person asha'));
    await tester.pumpAndSettle();
    expect(find.text('Person asha'), findsOneWidget);
    expect(
      find.text('This community is archived, so it is read-only.'),
      findsOneWidget,
    );
  });

  testWidgets('a gone author reads as unavailable and opens nothing', (
    tester,
  ) async {
    stubPage([_post('1', '')]);
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Unavailable account'), findsOneWidget);
  });

  testWidgets('a non-moderator sees the refusal as a sentence', (tester) async {
    stubPage(
      const [],
      error: CommunityForbiddenException(CommunityForbiddenReason.notModerator),
    );
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Only moderators can do that.'), findsOneWidget);
  });

  testWidgets('rows fit a narrow phone and a wide pane', (tester) async {
    stubPage([
      _post(
        '1',
        'a-very-long-handle-for-a-narrow-row',
        text: List.filled(40, 'long words').join(' '),
      ),
    ]);
    for (final size in const [Size(320, 640), Size(1024, 768)]) {
      await open(tester, size: size);
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      final approve = find.widgetWithText(AppPillButton, 'Approve');
      expect(tester.getSize(approve.first).height, greaterThanOrEqualTo(48));
    }
  });
}
