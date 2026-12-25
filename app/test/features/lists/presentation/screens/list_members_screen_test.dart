import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/domain/lists_feature_flag.dart';
import 'package:dzeroth/features/lists/presentation/list_members_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockLists extends Mock implements ListsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

class _MockRouter extends Mock implements GoRouter {}

graph.UserListItem _member(int i) => graph.UserListItem(
  user: common.AuthorSnapshot(
    userId: 'm$i',
    handle: 'member$i',
    displayName: 'Member $i',
  ),
);

/// `/lists/:id/members` at 360 / 600 / 1200 dp, light and dark, text
/// scale 1.0 / 1.3 / 2.0.
void main() {
  late _MockLists lists;
  late _MockGraph graphRepo;
  late _MockOnboarding onboarding;
  var ownerId = 'owner';

  setUp(() {
    ownerId = 'owner';
    lists = _MockLists();
    graphRepo = _MockGraph();
    onboarding = _MockOnboarding();
    when(() => lists.headerChanges).thenAnswer((_) => const Stream.empty());
    when(() => lists.header('77')).thenAnswer(
      (_) => pb.ListInfo(
        listId: '77',
        name: 'Friends',
        memberCount: 2,
        owner: common.AuthorSnapshot(userId: ownerId, handle: 'o'),
      ),
    );
  });

  void stubMembers(List<graph.UserListItem> users, {String next = ''}) {
    when(
      () => lists.listMembers(
        listId: any(named: 'listId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        maxEmptyPages: any(named: 'maxEmptyPages'),
      ),
    ).thenAnswer(
      (_) async => ListMembersPage(users: users, nextPageToken: next),
    );
  }

  Future<void> open(
    WidgetTester tester, {
    MatrixEnv? env,
    String? viewer,
    GoRouter? router,
  }) {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: viewer ?? 'viewer', handle: 'me'),
        enabledFeatures: const {'lists', 'graph'},
      ),
    );
    return pumpThemed(
      tester,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ListsRepository>.value(value: lists),
          RepositoryProvider<GraphRepository>.value(value: graphRepo),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: router == null
              ? const ListMembersScreen(listId: '77')
              : InheritedGoRouter(
                  goRouter: router,
                  child: const ListMembersScreen(listId: '77'),
                ),
        ),
      ),
      brightness: env?.brightness ?? Brightness.light,
      size: env?.size ?? const Size(360, 800),
      textScale: env?.textScale ?? 1.0,
      useScaffold: false,
    );
  }

  forEachThemeAndWidth(
    'a non-owner sees members with Follow and nothing to manage',
    (tester, env) async {
      stubMembers([_member(1), _member(2)]);
      await open(tester, env: env);

      expectNoOverflow(tester);
      expect(find.text('Member 1'), findsOneWidget);
      expect(find.byTooltip('Options for @member1'), findsNothing);
      expect(find.byTooltip('Add people'), findsNothing);
      expect(find.text('Add people'), findsNothing);
      expect(find.text('Follow'), findsNWidgets(2));
    },
    textScales: kMatrixTextScalesLarge,
  );

  forEachThemeAndWidth(
    'the owner also gets a menu beside Follow, and Add people',
    (tester, env) async {
      ownerId = 'viewer';
      stubMembers([_member(1), _member(2)]);
      await open(tester, env: env);

      expectNoOverflow(tester);
      expect(find.byTooltip('Options for @member1'), findsOneWidget);
      expect(find.byTooltip('Options for @member2'), findsOneWidget);
      expect(
        env.textScale > 1.3
            ? find.byTooltip('Add people')
            : find.text('Add people'),
        findsOneWidget,
      );
      expect(find.text('Follow'), findsNWidgets(2));
    },
    textScales: kMatrixTextScalesLarge,
  );

  testWidgets('the repository is asked to follow empty pages', (tester) async {
    stubMembers([_member(1)]);
    await open(tester);

    verify(
      () => lists.listMembers(
        listId: '77',
        pageSize: any(named: 'pageSize'),
        pageToken: '',
        maxEmptyPages: 5,
      ),
    ).called(1);
  });

  testWidgets('tapping a member opens their profile', (tester) async {
    stubMembers([_member(1), _member(2)]);
    final router = _MockRouter();
    when(() => router.push<Object?>(any())).thenAnswer((_) async => null);
    await open(tester, router: router);

    await tester.tap(find.text('Member 2'));
    await tester.pump();

    verify(() => router.push<Object?>(AppRouter.profileByIdPath('m2')))
        .called(1);
  });

  testWidgets('empty list: the sentence', (tester) async {
    stubMembers([]);
    await open(tester);

    expect(find.text('No one is on this List yet'), findsOneWidget);
  });

  void stubRemove() => when(
    () => lists.removeMember(
      idempotencyKey: any(named: 'idempotencyKey'),
      listId: '77',
      userId: any(named: 'userId'),
    ),
  ).thenAnswer((_) async => pb.ListInfo(listId: '77'));

  Future<void> remove(WidgetTester tester, String handle) async {
    await tester.tap(find.byTooltip('Options for @$handle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from this List'));
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String name) =>
      tester.getTopLeft(find.text(name)).dy;

  testWidgets('Remove takes the person off at once, and Undo puts them back '
      'where they were', (tester) async {
    ownerId = 'viewer';
    stubMembers([_member(1), _member(2)]);
    stubRemove();
    when(
      () => lists.addMember(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '77',
        userId: 'm1',
      ),
    ).thenAnswer((_) async => pb.ListInfo(listId: '77'));
    await open(tester);

    await remove(tester, 'member1');
    verify(
      () => lists.removeMember(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '77',
        userId: 'm1',
      ),
    ).called(1);
    expect(find.text('Member 1'), findsNothing);
    expect(find.text('Removed @member1 from this List.'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    verify(
      () => lists.addMember(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '77',
        userId: 'm1',
      ),
    ).called(1);
    expect(top(tester, 'Member 1'), lessThan(top(tester, 'Member 2')));
  });

  testWidgets('an Undo that fails says why and leaves them off', (
    tester,
  ) async {
    ownerId = 'viewer';
    stubMembers([_member(1), _member(2)]);
    stubRemove();
    when(
      () => lists.addMember(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '77',
        userId: 'm1',
      ),
    ).thenThrow(const LimitReachedException('x', quota: kListMembersLimit));
    await open(tester);
    await remove(tester, 'member1');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Member 1'), findsNothing);
    expect(find.textContaining('This List is full'), findsOneWidget);
  });

  testWidgets('a failed Remove puts the row back with the reason', (
    tester,
  ) async {
    ownerId = 'viewer';
    stubMembers([_member(1)]);
    when(
      () => lists.removeMember(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: any(named: 'listId'),
        userId: any(named: 'userId'),
      ),
    ).thenThrow(const NetworkException('off'));
    await open(tester);
    await remove(tester, 'member1');
    expect(find.text('Member 1'), findsOneWidget);
    expect(find.textContaining('No connection'), findsOneWidget);
  });

  testWidgets('a search looks through everyone, the pages not read yet too', (
    tester,
  ) async {
    for (final (token, page) in [
      ('', ListMembersPage(users: [_member(1)], nextPageToken: 'n')),
      ('n', ListMembersPage(users: [_member(2)])),
    ]) {
      when(
        () => lists.listMembers(
          listId: '77',
          pageSize: any(named: 'pageSize'),
          pageToken: token,
          maxEmptyPages: any(named: 'maxEmptyPages'),
        ),
      ).thenAnswer((_) async => page);
    }
    await open(tester);
    await tester.enterText(find.byType(EditableText), 'MEMBER2');
    await tester.pumpAndSettle();
    expect(find.text('Member 2'), findsOneWidget);
    expect(find.text('Member 1'), findsNothing);

    await tester.enterText(find.byType(EditableText), 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No one on this List matches'), findsOneWidget);
  });

  testWidgets('Add people: the people followed, a search among them, and who '
      'is added joins the top', (tester) async {
    ownerId = 'viewer';
    stubMembers([_member(1)]);
    when(
      () => graphRepo.listFollowing(
        userId: 'viewer',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async =>
          GraphPage(items: [_member(1), _member(3)], nextPageToken: ''),
    );
    when(() => graphRepo.searchFollowing('four')).thenAnswer(
      (_) async => GraphPage(items: [_member(4)], nextPageToken: ''),
    );
    when(
      () => lists.addMember(
        idempotencyKey: any(named: 'idempotencyKey'),
        listId: '77',
        userId: any(named: 'userId'),
      ),
    ).thenAnswer((_) async => pb.ListInfo(listId: '77'));
    await open(tester);
    await tester.tap(find.text('Add people'));
    await tester.pumpAndSettle();
    expect(find.text('On this List'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).last, 'four');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('On this List'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(top(tester, 'Member 4'), lessThan(top(tester, 'Member 1')));
  });

  testWidgets('NOT_FOUND: the unavailable state', (tester) async {
    when(
      () => lists.listMembers(
        listId: any(named: 'listId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        maxEmptyPages: any(named: 'maxEmptyPages'),
      ),
    ).thenThrow(const NotFoundException('gone'));
    await open(tester);

    expect(find.text('This List is unavailable'), findsOneWidget);
  });

  testWidgets('UNIMPLEMENTED (FEATURE_DISABLED): the not-available state', (
    tester,
  ) async {
    when(
      () => lists.listMembers(
        listId: any(named: 'listId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        maxEmptyPages: any(named: 'maxEmptyPages'),
      ),
    ).thenThrow(const FeatureDisabledException('x', feature: 'lists'));
    await open(tester);

    expect(find.text("Lists aren't available right now"), findsOneWidget);
  });
}
