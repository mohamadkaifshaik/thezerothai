import 'package:dzeroth/features/rankings/domain/rankings_feature_flag.dart';
import 'package:dzeroth/features/beacons/domain/plan_quick_start.dart';

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/calendar_share.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_people_screen.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/beacons_screen.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/plans_session.dart';
import 'package:dzeroth/features/beacons/presentation/create_beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/edit_beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/my_beacons_screen.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/messages/presentation/bloc/messages_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../fixtures/beacons_fixtures.dart';
import '../fakes/fake_beacons_server.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockGraph extends Mock implements GraphRepository {}

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// Plans (`beacons`) and the tablet shell's two flags.
const kPlansTabletFlags = <String>{kFeatureBeacons};

/// The flag sets the tablet tests run under, by name. One shell since
/// `ui_shell` and `ui_tablet` were retired: the width alone picks the layout.
const kPlansFlagModes = <String, Set<String>>{
  'tablet layout': kPlansTabletFlags,
};

/// The public plans of the rig, in list order.
const kRigPlans = <(String, String)>[
  (kBeaconIdA, 'Coffee at noon'),
  (kBeaconIdB, 'Evening walk'),
  ('1234567890123456791', 'Study group'),
];

/// A root route whose page is not opaque (a dialog page over the shell).
const kRigOverlayPath = '/overlay';

/// The caller's own plans (ListMyBeacons), in order.
const kRigMine = <(String, String)>[
  ('2234567890123456781', 'My run'),
  ('2234567890123456782', 'My lunch'),
  ('2234567890123456783', 'My film'),
];

/// The real `MainShell` in a real `ShellRoute` around the real Plans pages
/// (`BeaconsScreen`, `BeaconScreen`, `BeaconPeopleScreen`, `MyBeaconsScreen`)
/// over a [FakeBeaconsServer], with the app-level [PlansSession] provided
/// (as `AppWidget` does) unless `hoisted: false`. `/plans/new` and
/// `/plans/:id/edit` are stubs unless `realForms: true`, which mounts the
/// real `CreateBeaconScreen` (with the [pickDate] / [pickTime] seams when
/// set, the real pickers otherwise) and `EditBeaconScreen` (T8d).
class PlansTabletRig {
  PlansTabletRig() {
    PlanFormMemory.session.reset();
    final now = DateTime.now();
    var hour = 1;
    for (final (id, title) in kRigPlans) {
      server.public.add(
        beaconView(
          startAt: now.add(Duration(hours: hour++)),
          id: id,
          title: title,
          venue: 'Venue of $title',
        ),
      );
    }
    for (final (id, title) in kRigMine) {
      server.mine.add(
        beaconView(
          startAt: now.add(Duration(hours: hour++)),
          id: id,
          title: title,
          venue: 'Venue of $title',
        ),
      );
    }
  }

  final server = FakeBeaconsServer();
  late GoRouter router;

  /// The viewer's saved area (null: location is off).
  LocationRepository? location;

  /// The hoisted session, or null with `hoisted: false`.
  PlansSession? session;

  /// The create and edit forms' picker seams with `realForms` (both, or
  /// neither: the real pickers).
  BeaconPickDate? pickDate;
  BeaconPickTime? pickTime;

  /// The clock of the real forms and My plans; null: the device's.
  DateTime Function()? clock;

  /// What the plan page hands its calendar file to (null: the device).
  ShareCalendarFile? shareCalendar;

  /// Emits a new `enabled_features` set (a fresh `GetMe`).
  final flagChanges = StreamController<Set<String>>.broadcast();

  /// The location of the top page (a pushed one too).
  Uri get uri => router.state.uri;

  /// How many times [call] reached the server.
  int count(String call) => server.calls.where((c) => c == call).length;

  Future<void> pump(
    WidgetTester tester, {
    String location = AppRouter.plansPath,
    double width = 1024,
    double height = 900,
    Set<String> flags = kPlansTabletFlags,
    bool hoisted = true,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    TextDirection textDirection = TextDirection.ltr,
    bool realForms = false,
    bool profile = true,

    /// The caller's profile when [profile] is true (null: Alice A).
    identity.Profile? viewer,

    /// Provided as the app's `ShareLinksScope` (null: no Share action).
    ShareLinks? shareLinks,

    /// False: pump a frame or two only, for a screen held loading.
    bool settle = true,
  }) async {
    addTearDown(flagChanges.close);
    // The edit form is the organiser's: the plan it opens is the caller's.
    if (location.endsWith('/edit')) {
      for (final v in server.public) {
        if (location.contains('/${v.beacon.beaconId}/')) {
          v.viewer = pb.ViewerState(
            role: pb.ViewerRole.VIEWER_ROLE_ORGANISER,
            canManage: true,
          );
        }
      }
    }
    OnboardingState ready(Set<String> set) => OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: {...set, kFeatureRankings},
      profile: profile
          ? viewer ??
                identity.Profile(
                  userId: 'u-alice',
                  handle: 'alice',
                  displayName: 'Alice A',
                )
          : null,
    );
    final onboarding = _MockOnboardingBloc();
    whenListen(
      onboarding,
      flagChanges.stream.map(ready),
      initialState: ready(flags),
    );
    final auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'u-alice',
          email: 'alice@example.com',
          emailVerified: true,
          isPasswordProvider: true,
        ),
      ),
    );
    final unread = UnreadBadgeCubit(0);
    addTearDown(unread.close);
    final messages = MessagesBadgeCubit();
    addTearDown(messages.close);
    final graph = _MockGraph();
    when(() => graph.followRequestsUnavailable).thenReturn(false);
    if (hoisted) {
      final s = session = PlansSession(
        repository: server,
        location: this.location,
      );
      addTearDown(s.dispose);
    }

    router = GoRouter(
      initialLocation: location,
      routes: [
        // A root page over the shell that does not hide it (like the app's
        // Premium dialog page, and the composer on tablets after T7).
        GoRoute(
          path: kRigOverlayPath,
          pageBuilder: (context, state) => CustomTransitionPage<void>(
            key: state.pageKey,
            opaque: false,
            barrierDismissible: true,
            barrierColor: Colors.black54,
            transitionsBuilder: (_, _, _, child) => child,
            child: const Center(child: Material(child: Text('Overlay stub'))),
          ),
        ),
        ShellRoute(
          builder: (context, state, child) => MainShell(
            location: state.matchedLocation,
            uri: state.uri,
            child: child,
          ),
          routes: [
            GoRoute(
              path: AppRouter.homePath,
              builder: (context, state) =>
                  const Scaffold(body: Text('home body')),
            ),
            GoRoute(
              path: AppRouter.plansPath,
              builder: (context, state) => const BeaconsScreen(),
            ),
            GoRoute(
              path: AppRouter.planNewPath,
              builder: (context, state) => realForms
                  ? (pickDate == null || pickTime == null
                        ? CreateBeaconScreen(now: clock)
                        : CreateBeaconScreen(
                            now: clock,
                            pickDate: pickDate!,
                            pickTime: pickTime!,
                          ))
                  : Scaffold(
                      appBar: AppBar(title: const Text('New plan stub')),
                    ),
            ),
            GoRoute(
              path: AppRouter.plansMinePath,
              builder: (context, state) =>
                  MyBeaconsScreen(now: clock ?? DateTime.now),
            ),
            GoRoute(
              path: '/plans/:id',
              builder: (context, state) => BeaconScreen(
                beaconId: state.pathParameters['id']!,
                shareCalendar: shareCalendar ?? shareCalendarFile,
              ),
            ),
            GoRoute(
              path: '/plans/:id/people',
              builder: (context, state) =>
                  BeaconPeopleScreen(beaconId: state.pathParameters['id']!),
            ),
            GoRoute(
              path: '/u/:id',
              builder: (context, state) =>
                  Scaffold(appBar: AppBar(title: const Text('Profile stub'))),
            ),
            GoRoute(
              path: '/plans/:id/edit',
              builder: (context, state) => realForms
                  ? (pickDate == null || pickTime == null
                        ? EditBeaconScreen(
                            beaconId: state.pathParameters['id']!,
                          )
                        : EditBeaconScreen(
                            beaconId: state.pathParameters['id']!,
                            pickDate: pickDate!,
                            pickTime: pickTime!,
                          ))
                  : Scaffold(appBar: AppBar(title: const Text('Edit stub'))),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<BeaconsRepository>.value(value: server),
          RepositoryProvider<GraphRepository>.value(value: graph),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
          if (session case final s?)
            RepositoryProvider<PlansSession>.value(value: s),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<UnreadBadgeCubit>.value(value: unread),
            BlocProvider<MessagesBadgeCubit>.value(value: messages),
            BlocProvider<ThemeModeCubit>(
              create: (_) => ThemeModeCubit(_MemoryThemeStore()),
            ),
          ],
          child: ShareLinksScope(
            links: shareLinks,
            child: MaterialApp.router(
              theme: buildAppTheme(brightness: brightness),
              routerConfig: router,
              builder: (context, child) => Directionality(
                textDirection: textDirection,
                child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Resizes the window and settles.
  Future<void> resize(
    WidgetTester tester,
    double width, [
    double? height,
  ]) async {
    tester.view.physicalSize = Size(
      width,
      height ?? tester.view.physicalSize.height,
    );
    await tester.pumpAndSettle();
  }
}

/// The shell page: the route child.
Finder findShellPage() => find.byWidgetPredicate(
  (w) =>
      w is BeaconsScreen ||
      w is BeaconScreen ||
      w is BeaconPeopleScreen ||
      w is MyBeaconsScreen,
);

/// [finder] inside the route child.
Finder inShellPage(Finder finder) =>
    find.descendant(of: findShellPage(), matching: finder);
