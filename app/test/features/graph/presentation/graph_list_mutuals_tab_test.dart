import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/graph_list_screen.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockIdentity extends Mock implements IdentityRepository {}

class _MockGraph extends Mock implements GraphRepository {}

void main() {
  late _MockGraph graphRepo;

  setUp(() {
    graphRepo = _MockGraph();
    when(() => graphRepo.commonGround(any(), hosting: any(named: 'hosting')))
        .thenAnswer((_) async => const []);
    const empty = GraphPage(items: [], nextPageToken: '');
    when(
      () => graphRepo.listFollowers(
        userId: any(named: 'userId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => empty);
    when(
      () => graphRepo.listFollowing(
        userId: any(named: 'userId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => empty);
    when(
      () => graphRepo.listMutuals(
        userId: 'target',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => GraphPage(
        items: [
          graph.UserListItem(
            user: common.AuthorSnapshot(userId: 'm1', handle: 'mutual1'),
          ),
        ],
        nextPageToken: '',
      ),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    String? viewer,
    GraphListTab tab = GraphListTab.followers,
  }) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: graphRepo),
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
        ],
        child: MaterialApp(
          home: GraphListScreen(
            handle: 'kaif',
            userId: 'target',
            viewerUserId: viewer,
            initialTab: tab,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('someone else\'s lists have a Followers you know tab that '
      'loads ListMutuals only when opened', (tester) async {
    await open(tester, viewer: 'me');
    expect(find.text('Followers you know'), findsOneWidget);
    verifyNever(
      () => graphRepo.listMutuals(
        userId: any(named: 'userId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    );

    await tester.tap(find.text('Followers you know'));
    await tester.pumpAndSettle();
    expect(find.text('@mutual1'), findsWidgets);
  });

  testWidgets('it can open on that tab', (tester) async {
    await open(tester, viewer: 'me', tab: GraphListTab.mutuals);
    expect(find.text('@mutual1'), findsWidgets);
  });

  testWidgets('the viewer\'s own lists have no such tab', (tester) async {
    await open(tester, viewer: 'target', tab: GraphListTab.mutuals);
    expect(find.text('Followers you know'), findsNothing);
    expect(find.text('No followers yet.'), findsOneWidget);
  });
}
