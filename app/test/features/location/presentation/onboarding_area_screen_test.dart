import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/routes/location_routes.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/location/domain/location_copy.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/location/presentation/widgets/area_row.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../support/helpers/app_fonts.dart';
import '../../../support/fakes/fake_location_repository.dart';

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Onboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

_Onboarding _onboardingWith(Set<String> features) {
  final bloc = _Onboarding();
  whenListen(
    bloc,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: features,
    ),
  );
  return bloc;
}

const _suggestions = {
  'indiranagar': 'Indiranagar',
  'koramangala': 'Koramangala',
  'hsr-layout': 'HSR Layout',
  'whitefield': 'Whitefield',
  'jayanagar': 'Jayanagar',
};

class _OnboardingRepository extends FakeLocationRepository {
  @override
  Future<AreaCatalog> catalog() async => AreaCatalog(
    version: 1,
    areas: [
      ...fakeCatalogEntries,
      const AreaEntry(
        ref: AreaRef(
          id: 'in.blr',
          name: 'Bengaluru',
          type: AreaType.city,
          cityId: 'in.blr',
          cityName: 'Bengaluru',
        ),
      ),
      for (final entry in _suggestions.entries)
        AreaEntry(
          ref: AreaRef(
            id: 'in.blr.${entry.key}',
            name: entry.value,
            type: AreaType.area,
            cityId: 'in.blr',
            cityName: 'Bengaluru',
          ),
        ),
    ],
  );
}

Future<GoRouter> _open(
  WidgetTester tester,
  FakeLocationRepository repo, {
  Size size = const Size(390, 844),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  OnboardingBloc? onboarding,
}) async {
  final auth = _Auth();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: const AuthState(
      status: AuthStatus.authenticated,
      user: AppUser(uid: 'u1', emailVerified: true, isPasswordProvider: true),
    ),
  );
  final router = GoRouter(
    initialLocation: AppRouter.onboardingAreaPath,
    routes: [
      ...locationRootRoutes(),
      for (final path in [AppRouter.homePath, AppRouter.plansPath])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text(path)),
        ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(repo.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepositoryProvider<LocationRepository>.value(
      value: repo,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          if (onboarding != null)
            BlocProvider<OnboardingBloc>.value(value: onboarding),
        ],
        child: MaterialApp.router(
          theme: buildAppTheme(brightness: brightness),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 13 suggests cities, chooses nothing, fixed footer', (
    tester,
  ) async {
    await _open(tester, _OnboardingRepository());

    // The catalogue's cities with neighbourhoods, the most first: no city is
    // built into the app, and nothing is chosen for the user.
    final rows = find.byType(AreaRow);
    expect(
      tester.widgetList<AreaRow>(rows).map((r) => r.label),
      orderedEquals(['Bengaluru', 'Testville', 'Otherton']),
    );
    expect(tester.widgetList<AreaRow>(rows).any((r) => r.chosen), isFalse);
    expect(
      find.textContaining('aged 18 or older. Younger? Choose Skip'),
      findsOneWidget,
    );
    expect(find.text('See plans'), findsOneWidget);
    expect(
      tester
          .widget<AppPillButton>(
            find.widgetWithText(AppPillButton, 'See plans'),
          )
          .onPressed,
      isNull,
    );
    // The search, the list; the button at the bottom.
    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThan(tester.getRect(rows.first).top),
    );
    expect(
      tester.getRect(find.widgetWithText(AppPillButton, 'See plans')).bottom,
      844 - 20,
    );

    await tester.tap(find.text('Testville'));
    await tester.pumpAndSettle();
    expect(find.text('See plans in Testville'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Kora');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Koramangala'));
    await tester.tap(find.text('Koramangala'));
    await tester.pumpAndSettle();
    expect(find.text('See plans in Koramangala'), findsOneWidget);
  });

  testWidgets('the button promises the plans only when they come next', (
    tester,
  ) async {
    final onboarding = _Onboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {'communities'},
        communitiesStepPending: true,
      ),
    );
    await _open(tester, _OnboardingRepository(), onboarding: onboarding);
    expect(find.widgetWithText(AppPillButton, 'Use this area'), findsOneWidget);
    await tester.tap(find.text('Testville'));
    await tester.pumpAndSettle();
    // The communities are chosen next, and that step ends on Home.
    expect(find.text('Use Testville'), findsOneWidget);
    expect(find.textContaining('See plans'), findsNothing);
  });

  testWidgets(
    'search uses the full catalogue and saves with the consent on the page',
    (tester) async {
      final repo = _OnboardingRepository();
      final router = await _open(tester, repo);
      final search = find.byType(TextField);
      await tester.enterText(search, 'missing area');
      await tester.pumpAndSettle();
      expect(find.text('No areas found'), findsOneWidget);
      expect(
        tester
            .widget<AppPillButton>(
              find.widgetWithText(AppPillButton, 'See plans'),
            )
            .onPressed,
        isNull,
      );

      await tester.enterText(search, 'Bee Town');
      await tester.pumpAndSettle();
      await tester.tap(find.text(fakeAreaTwo.name));
      await tester.pumpAndSettle();
      // Without the tick nothing is sent, and the page says what is missing.
      final save = find.text('See plans in ${fakeAreaTwo.name}');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tick this to see plans'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('set:')), isEmpty);

      final adult = find.text(kLocationAdultTick);
      await tester.ensureVisible(adult);
      await tester.tap(adult);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tick this to see plans'), findsNothing);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.settings.area, fakeAreaTwo);
      expect(repo.lastConsent?.adultConfirmed, isTrue);
      expect(router.state.uri.path, AppRouter.plansPath);
    },
  );

  testWidgets('save waits for the stored settings and stops if they fail', (
    tester,
  ) async {
    final repo = FakeLocationRepository()
      ..loadError = const NetworkException('down');
    await _open(tester, repo);
    await tester.tap(find.text(fakeCityBlr.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See plans in ${fakeCityBlr.name}'));
    await tester.pumpAndSettle();

    // The settings were read again, nothing was sent and no consent was asked
    // for on a guess.
    expect(repo.calls.where((c) => c == 'get'), hasLength(2));
    expect(repo.calls.where((c) => c.startsWith('set:')), isEmpty);
    expect(find.textContaining('Tick this to see plans'), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('Skip is reachable on a small dark screen with larger text', (
    tester,
  ) async {
    final repo = FakeLocationRepository();
    final router = await _open(
      tester,
      repo,
      size: const Size(320, 568),
      brightness: Brightness.dark,
      textScale: 1.5,
    );

    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, AppRouter.homePath);
    expect(repo.settings.area, isNull);
  });

  testWidgets('the whole notice is one tap away', (tester) async {
    await _open(tester, _OnboardingRepository());
    final read = find.text(kLocationReadNotice);
    await tester.ensureVisible(read);
    await tester.tap(read);
    await tester.pumpAndSettle();
    expect(find.text(kLocationRationaleTitle), findsOneWidget);
    expect(find.text(kLocationRationaleStored), findsOneWidget);
  });

  testWidgets('a consent that still stands is not asked for again', (
    tester,
  ) async {
    final repo = _OnboardingRepository()
      ..settings = LocationSettingsData(
        consent: ConsentInfo(
          granted: true,
          copyVersion: kLocationConsentCopyVersion,
          at: DateTime.now(),
        ),
      );
    final router = await _open(tester, repo);
    expect(find.text(kLocationAdultTick), findsNothing);
    await tester.tap(find.text('Testville'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See plans in Testville'));
    await tester.pumpAndSettle();
    expect(repo.lastConsent, isNull);
    expect(router.state.uri.path, AppRouter.plansPath);
  });

  testWidgets('the photo is not a step of its own: the area is 2 of 2', (
    tester,
  ) async {
    await _open(
      tester,
      _OnboardingRepository(),
      onboarding: _onboardingWith({'media', 'location'}),
    );
    expect(find.bySemanticsLabel('Step 2 of 2'), findsOneWidget);
  });
}
