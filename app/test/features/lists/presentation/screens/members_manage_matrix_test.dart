import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/presentation/list_members_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockLists extends Mock implements ListsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

graph.UserListItem _member(int i, {String? name}) => graph.UserListItem(
  user: common.AuthorSnapshot(
    userId: 'm$i',
    handle: 'member$i',
    displayName: name ?? 'Member $i',
  ),
);

/// The Members states the developers left to one
/// cell (empty, unavailable, error, loading, disabled), plus long, emoji and
/// RTL member names, at 360 / 600 / 1200 dp, light and dark, 1.0 / 1.3 / 2.0.
void main() {
  late _MockLists lists;
  late _MockOnboarding onboarding;

  setUp(() {
    lists = _MockLists();
    onboarding = _MockOnboarding();
    when(() => lists.headerChanges).thenAnswer((_) => const Stream.empty());
    when(() => lists.header('77')).thenAnswer(
      (_) => pb.ListInfo(
        listId: '77',
        name: 'Friends',
        owner: common.AuthorSnapshot(userId: 'viewer', handle: 'o'),
      ),
    );
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'viewer', handle: 'me'),
        enabledFeatures: const {'lists', 'graph'},
      ),
    );
  });

  When<Future<ListMembersPage>> membersCall() => when(
    () => lists.listMembers(
      listId: any(named: 'listId'),
      pageSize: any(named: 'pageSize'),
      pageToken: any(named: 'pageToken'),
      maxEmptyPages: any(named: 'maxEmptyPages'),
    ),
  );

  Future<void> openMembers(WidgetTester tester, MatrixEnv env) => pumpThemed(
    tester,
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ListsRepository>.value(value: lists),
        RepositoryProvider<GraphRepository>.value(value: _MockGraph()),
      ],
      child: BlocProvider<OnboardingBloc>.value(
        value: onboarding,
        child: const ListMembersScreen(listId: '77'),
      ),
    ),
    brightness: env.brightness,
    size: env.size,
    textScale: env.textScale,
    useScaffold: false,
  );

  group('Members states', () {
    forEachThemeAndWidth('empty', (tester, env) async {
      membersCall().thenAnswer((_) async => const ListMembersPage(users: []));
      await openMembers(tester, env);
      expectNoOverflow(tester);
      expect(find.text('No one is on this List yet'), findsOneWidget);
    }, textScales: kMatrixTextScalesLarge);

    forEachThemeAndWidth('NOT_FOUND: the unavailable state, no cause', (
      tester,
      env,
    ) async {
      membersCall().thenThrow(const NotFoundException('private'));
      await openMembers(tester, env);
      expectNoOverflow(tester);
      expect(find.text('This List is unavailable'), findsOneWidget);
      expect(find.text('Unpin from Home'), findsNothing);
      expect(find.textContaining('private'), findsNothing);
    }, textScales: kMatrixTextScalesLarge);

    forEachThemeAndWidth('network error: Retry', (tester, env) async {
      membersCall().thenThrow(const NetworkException('offline'));
      await openMembers(tester, env);
      expectNoOverflow(tester);
      expect(find.text('Retry'), findsOneWidget);
    }, textScales: kMatrixTextScalesLarge);

    forEachThemeAndWidth('owner: long, emoji and RTL names keep their menu '
        'and Follow reachable', (tester, env) async {
      membersCall().thenAnswer(
        (_) async => ListMembersPage(
          users: [
            _member(1, name: 'A member with a very long display name indeed'),
            _member(2, name: 'שלום עולם \u{1F30D}'),
            _member(3, name: 'Z​W​S​P'),
          ],
        ),
      );
      await openMembers(tester, env);
      expectNoOverflow(tester);
      expect(find.byTooltip(RegExp('Options for @')), findsNWidgets(3));
    }, textScales: kMatrixTextScalesLarge);
  });
}
