import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/widgets/search/app_search_field.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/fakes/free_upsell_repository.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/search_field_rig.dart';
import '../../../support/rigs/theme_harness.dart';
import '../../../support/helpers/verified_ticks.dart';

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

const _long =
    'A very long display name that would fill the whole card and much more';

/// The verified tick after a person's name in the typeahead. The results are
/// the app's own rows and cards.
void main() {
  graph.UserListItem person({
    String name = '',
    bool brand = false,
    bool subscriber = false,
  }) {
    final item = searchPerson('gopher', name: name);
    withTick(item.user, brand: brand, subscriber: subscriber);
    return item;
  }

  group('typeahead people', () {
    late FakeSearchRepository repo;
    late List<String> people;

    setUp(() {
      repo = FakeSearchRepository();
      people = [];
    });

    Future<void> suggest(
      WidgetTester tester,
      graph.UserListItem item, {
      MatrixEnv? env,
    }) async {
      repo.peopleResult = SearchPeopleResult(users: [item]);
      await pumpWithSearch(
        tester,
        AppSearchField(
          onSubmitted: (_, _) {},
          onPersonSelected: (_, p) => people.add(p.user.handle),
        ),
        repository: repo,
        store: FakeRecentSearchesStore(),
        size: env?.size ?? const Size(400, 800),
        textScale: env?.textScale ?? 1,
        brightness: env?.brightness ?? Brightness.light,
      );
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '@go');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump();
      expect(find.text('@gopher'), findsOneWidget);
    }

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets(tickCaseName(brand, subscriber, kind), (tester) async {
        final semantics = tester.ensureSemantics();
        await suggest(tester, person(brand: brand, subscriber: subscriber));
        expect(shownTick(tester), kind);
        // The row speaks one label: the tick's, once, after the name.
        expect(
          find.bySemanticsLabel(
            kind == null
                ? 'Name gopher, @gopher'
                : 'Name gopher, ${kind.label}, @gopher',
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    forEachThemeAndWidth(
      'a long name gives way to the tick',
      (tester, env) async {
        await suggest(tester, person(name: _long, subscriber: true), env: env);
        expectNoOverflow(tester);
        expectTickAfterName(tester, find.text(_long), env.size.width);
      },
      widths: const [360, 600, 1200],
      textScales: kMatrixTextScalesLarge,
    );

    testWidgets('a tap on the tick opens its sheet, not the profile', (
      tester,
    ) async {
      await suggest(tester, person(brand: true));
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.byType(VerifiedSheet), findsOneWidget);
      expect(people, isEmpty);
    });

    // The sheet takes focus, the field loses it and the panel (with the
    // tick that opened the sheet) goes away: Get Plus must still open the
    // upsell.
    testWidgets("Get Plus from a suggestion's tick opens the upsell", (
      tester,
    ) async {
      final auth = _MockAuth();
      when(() => auth.state).thenReturn(
        AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'a',
            emailVerified: true,
            isPasswordProvider: false,
          ),
        ),
      );
      final subscription = SubscriptionCubit(
        repository: FreeUpsellRepository(),
        sessionEpoch: SessionEpoch(),
        now: () => DateTime.now().toUtc(),
      );
      addTearDown(subscription.close);
      await subscription.setAccount('a');
      final onboarding = MockSearchOnboardingBloc();
      whenListen(
        onboarding,
        const Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          enabledFeatures: {'search', 'trends'},
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: AppSearchField(
                  onSubmitted: (_, _) {},
                  onPersonSelected: (_, p) => people.add(p.user.handle),
                ),
              ),
            ),
          ),
          GoRoute(
            path: AppRouter.premiumPath,
            builder: (_, _) => const Scaffold(body: Text('PREMIUM')),
          ),
        ],
      );
      addTearDown(router.dispose);
      repo.peopleResult = SearchPeopleResult(users: [person(subscriber: true)]);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<SearchRepository>.value(value: repo),
            RepositoryProvider<RecentSearchesStore>.value(
              value: FakeRecentSearchesStore(),
            ),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<OnboardingBloc>.value(value: onboarding),
              BlocProvider<AuthBloc>.value(value: auth),
              BlocProvider<SubscriptionCubit>.value(value: subscription),
            ],
            child: MaterialApp.router(
              theme: appLightTheme,
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '@go');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump();
      expect(find.text('@gopher'), findsOneWidget);

      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.text('Get Plus'), findsOneWidget);
      await tester.tap(find.text('Get Plus'));
      await tester.pumpAndSettle();
      expect(find.text('PREMIUM'), findsOneWidget);
      expect(people, isEmpty);
    });
  });
}
