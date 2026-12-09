import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/rigs/search_field_rig.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _NoThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// Explore links on the real router: `?tab=` picks the tab (or the full
/// Nearby list) and `?tag=` lands on the search results for the hashtag.
void main() {
  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  Future<Uri> openAt(WidgetTester tester, String location) async {
    final auth = _MockAuthBloc();
    final onboarding = _MockOnboardingBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: user,
      ),
    );
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'uid-1', handle: 'me'),
        enabledFeatures: const {'search', 'ui_shell'},
      ),
    );
    final appRouter = AppRouter(authBloc: auth, onboardingBloc: onboarding);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<ThemeModeCubit>(
            create: (_) => ThemeModeCubit(_NoThemeStore()),
          ),
        ],
        child: MultiRepositoryProvider(
          // Enough for the search results page `?tag=` lands on.
          providers: [
            RepositoryProvider<SearchRepository>.value(
              value: FakeSearchRepository(),
            ),
            RepositoryProvider<RecentSearchesStore>.value(
              value: FakeRecentSearchesStore(),
            ),
            RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
          ],
          child: MaterialApp.router(routerConfig: appRouter.router),
        ),
      ),
    );
    appRouter.router.go(location);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    return appRouter.router.routeInformationProvider.value.uri;
  }

  ExploreScreen screen(WidgetTester tester) =>
      tester.widget<ExploreScreen>(find.byType(ExploreScreen));

  testWidgets('/explore opens with no tab chosen (Explore)', (tester) async {
    final uri = await openAt(tester, '/explore');
    expect(uri.path, AppRouter.explorePath);
    expect(screen(tester).initialTab, isNull);
    expect(screen(tester).openNearby, isFalse);
  });

  testWidgets('?tab=for-you opens For you', (tester) async {
    final uri = await openAt(tester, '/explore?tab=for-you');
    expect(uri.path, AppRouter.explorePath);
    expect(screen(tester).initialTab, ExploreTab.forYou);
    expect(screen(tester).openNearby, isFalse);
  });

  testWidgets('?tab=nearby opens the full Nearby list', (tester) async {
    final uri = await openAt(tester, '/explore?tab=nearby');
    expect(uri.path, AppRouter.explorePath);
    expect(screen(tester).openNearby, isTrue);
  });

  testWidgets('?tag=go lands on the search results for #go', (tester) async {
    final uri = await openAt(tester, '/explore?tag=go');
    expect(uri.path, AppRouter.searchRoute);
    expect(uri.queryParameters['q'], '#go');
  });

  testWidgets('the viewer without its feed (a cold link) opens Explore', (
    tester,
  ) async {
    final uri = await openAt(tester, AppRouter.exploreViewerPath);
    expect(uri.path, AppRouter.explorePath);
    expect(find.byType(ExploreScreen), findsOneWidget);
  });

  testWidgets('an invalid ?tag= opens Explore', (tester) async {
    final uri = await openAt(tester, '/explore?tag=a%20b');
    expect(uri.path, AppRouter.explorePath);
    expect(screen(tester).initialTab, isNull);
  });
}
