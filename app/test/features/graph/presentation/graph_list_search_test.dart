import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/graph_list_screen.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/primitives/inputs/app_search_box.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockIdentity extends Mock implements IdentityRepository {}

class _MockGraph extends Mock implements GraphRepository {}

/// Searching the people you follow, on your own Following.
void main() {
  late _MockGraph repository;

  graph.UserListItem person(String id) => graph.UserListItem(
    user: common.AuthorSnapshot(userId: id, handle: id, displayName: 'P $id'),
    relationship: graph.Relationship(
      followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
    ),
  );

  setUp(() {
    repository = _MockGraph();
    when(() => repository.commonGround(any(), hosting: any(named: 'hosting')))
        .thenAnswer((_) async => const []);
    for (final list in [repository.listFollowers, repository.listFollowing]) {
      when(
        () => list(
          userId: any(named: 'userId'),
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer(
        (_) async => GraphPage(items: [person('ana')], nextPageToken: ''),
      );
    }
    when(() => repository.searchFollowing(any())).thenAnswer(
      (_) async => GraphPage(items: [person('vik')], nextPageToken: ''),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    int following = 51,
    String viewer = 'me',
  }) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
          RepositoryProvider<GraphRepository>.value(value: repository),
        ],
        child: MaterialApp(
          home: GraphListScreen(
            handle: 'me',
            userId: 'me',
            viewerUserId: viewer,
            followersCount: 900,
            followingCount: following,
            initialTab: GraphListTab.following,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('only once there are more than 50, and only on your own', (
    tester,
  ) async {
    await open(tester, following: 50);
    expect(find.byType(AppSearchBox), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester, viewer: 'someone');
    expect(find.byType(AppSearchBox), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.byType(AppSearchBox), findsOneWidget);
    await tester.tap(find.textContaining('Followers'));
    await tester.pumpAndSettle();
    expect(find.byType(AppSearchBox), findsNothing);
  });

  testWidgets('what is typed is searched once it rests; clearing brings the '
      'list back without a request', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'v');
    await tester.pump(const Duration(milliseconds: 50));
    await type(tester, 'vi');
    expect(find.text('@vik'), findsOneWidget);
    expect(find.text('@ana'), findsNothing);
    verify(() => repository.searchFollowing('vi')).called(1);
    verifyNever(() => repository.searchFollowing('v'));

    await type(tester, '  ');
    expect(find.text('@ana'), findsOneWidget);
    expect(find.text('@vik'), findsNothing);
    verify(
      () => repository.listFollowing(
        userId: 'me',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).called(1);
  });

  testWidgets('nobody found says so; a failure offers Retry', (tester) async {
    when(() => repository.searchFollowing('zz'))
        .thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));
    when(() => repository.searchFollowing('off'))
        .thenThrow(const NetworkException('offline'));
    await open(tester);
    await type(tester, 'zz');
    expect(find.text('Nobody you follow matches "zz".'), findsOneWidget);
    await type(tester, 'off');
    expect(find.text('Retry'), findsOneWidget);
  });
}
