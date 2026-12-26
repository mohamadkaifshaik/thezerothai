import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/presentation/user_lists_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fakes/mock_graph.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/fakes/mock_lists.dart';

class _MockLists extends MockLists {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

pb.ListInfo _list(int i, {String? name}) => pb.ListInfo(
  listId: 'l$i',
  name: name ?? 'List $i',
  description: 'About $i',
  memberCount: 3,
  followerCount: 240,
  owner: common.AuthorSnapshot(
    userId: 'u9',
    handle: 'kaif',
    displayName: 'Kaif Shaik',
  ),
);

/// Another person's public Lists at 360 / 600 / 1200 dp, light and
/// dark, text scale 1.0 / 1.3 / 2.0.
void main() {
  late _MockLists repo;
  late MockGraph graphRepository;
  final onboarding = _MockOnboarding();

  setUp(() {
    repo = _MockLists();
    graphRepository = MockGraph();
    when(() => repo.enabled).thenReturn(true);
    when(() => onboarding.state).thenReturn(
      OnboardingState(
        profile: identity.Profile(userId: 'me'),
        enabledFeatures: const {'lists', 'list_follows', 'graph'},
      ),
    );
  });

  When<Future<ListsPage>> listCall() => when(
    () => repo.listUserLists(
      ownerId: any(named: 'ownerId'),
      containsUserId: any(named: 'containsUserId'),
      pageSize: any(named: 'pageSize'),
      pageToken: any(named: 'pageToken'),
    ),
  );

  Future<void> open(WidgetTester tester, {MatrixEnv? env}) => pumpThemed(
    tester,
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ListsRepository>.value(value: repo),
        RepositoryProvider<GraphRepository>.value(value: graphRepository),
      ],
      child: BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: const UserListsScreen(userId: 'u9', handle: 'kaif'),
      ),
    ),
    brightness: env?.brightness ?? Brightness.light,
    size: env?.size ?? const Size(360, 800),
    textScale: env?.textScale ?? 1.0,
    useScaffold: false,
  );

  forEachThemeAndWidth('rows fit and read as buttons', (tester, env) async {
    listCall().thenAnswer(
      (_) async => ListsPage(
        lists: [
          _list(1, name: 'Mine'),
          _list(2, name: 'A very long list name that could fill the row'),
        ],
      ),
    );
    final semantics = tester.ensureSemantics();
    await open(tester, env: env);

    expectNoOverflow(tester);
    expect(find.text("Kaif Shaik's lists"), findsOneWidget);
    expect(find.text('2 public lists'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Mine, About 1, 3 people, 240 followers'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Private lists are never shown here.'),
      160,
    );
    // Someone else's lists: no Create, no Edit.
    expect(find.byTooltip('Create a new list'), findsNothing);
    expect(findDz(DzIcons.compose), findsNothing);
    semantics.dispose();
  }, textScales: kMatrixTextScalesLarge);

  testWidgets('asks for the owner\'s lists, once', (tester) async {
    listCall().thenAnswer((_) async => ListsPage(lists: [_list(1)]));
    await open(tester);
    verify(
      () => repo.listUserLists(
        ownerId: 'u9',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).called(1);
  });

  testWidgets('Follow on a row; a refusal takes it back and says why', (
    tester,
  ) async {
    listCall().thenAnswer((_) async => ListsPage(lists: [_list(1)]));
    When<Future<pb.ListInfo>> follow() => when(
      () => repo.followList(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: 'l1',
      ),
    );
    follow().thenThrow(const NetworkException('offline'));
    await open(tester);
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);

    follow().thenAnswer((_) async => _list(1)..followedByViewer = true);
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
  });

  testWidgets('empty: public-lists sentence', (tester) async {
    listCall().thenAnswer((_) async => const ListsPage(lists: []));
    await open(tester);
    expect(find.text('No public lists'), findsOneWidget);
  });

  testWidgets('NOT_FOUND: one fixed text, no cause', (tester) async {
    listCall().thenThrow(const NotFoundException('profile not found'));
    await open(tester);
    expect(find.text('These lists are unavailable'), findsOneWidget);
    expect(find.textContaining('profile not found'), findsNothing);
  });

  testWidgets('PROTECTED_ACCOUNT: the protected-account view, no retry', (
    tester,
  ) async {
    listCall().thenThrow(const ProtectedAccountException());
    when(() => graphRepository.profileRelationshipFor('u9')).thenAnswer(
      (_) async => ProfileRelationship(
        relationship: graph.Relationship(userId: 'u9'),
        followedBy: false,
      ),
    );
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.text('These lists are protected'), findsOneWidget);
    expect(find.textContaining('@kaif'), findsWidgets);
    expect(findDz(DzIcons.lock), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    // The way in: the same Follow as on the profile.
    expect(find.text('Follow'), findsOneWidget);
    expect(find.text("@kaif's lists"), findsOneWidget);
    // The generic repost/quote text of the exception never leaks in.
    expect(find.textContaining('repost'), findsNothing);
    expect(find.text('These lists are unavailable'), findsNothing);
    semantics.dispose();
  });

  testWidgets('network error: Retry reloads', (tester) async {
    listCall().thenThrow(const NetworkException('offline'));
    await open(tester);
    expect(find.text('Retry'), findsOneWidget);

    listCall().thenAnswer((_) async => ListsPage(lists: [_list(1)]));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('List 1', findRichText: true), findsOneWidget);
  });

  testWidgets('FEATURE_DISABLED: the calm unavailable state', (tester) async {
    listCall().thenThrow(const FeatureDisabledException('off'));
    await open(tester);
    expect(find.text("Lists aren't available right now"), findsOneWidget);
  });
}
