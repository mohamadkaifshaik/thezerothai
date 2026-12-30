import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/features/account/domain/account_feature_flag.dart';
import 'package:dzeroth/core/feature_flags/sign_in_methods_feature_flag.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/profile/domain/profile_edit_feature_flag.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import '../../../../support/fakes/free_upsell_repository.dart';

import 'package:dzeroth/core/icons/dz_icons.dart';

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _shellDestinations = [
  AppNavDestination(icon: DzIcons.home, label: 'Home'),
  AppNavDestination(icon: DzIcons.bell, label: 'Notifications'),
];

/// [screen] inside the shell's phone chrome: the floating bar (`ui_shell` on)
/// or the docked legacy bar.
Widget _inShell(Widget screen, {required bool floating}) => ResponsiveScaffold(
  selectedIndex: null,
  onDestinationSelected: (_) {},
  destinations: _shellDestinations,
  body: screen,
);

/// Jumps the page's list to its end: not a user scroll, so the floating bar
/// stays up.
Future<void> _jumpToEnd(WidgetTester tester, Finder inList) async {
  final position = tester
      .state<ScrollableState>(
        find.ancestor(of: inList, matching: find.byType(Scrollable)).first,
      )
      .position;
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
}

Rect _pillRect(WidgetTester tester) => tester.getRect(
  find.descendant(
    of: find.byType(AppFloatingBottomBar),
    matching: find.byType(Material),
  ),
);

double _barOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byType(AppFloatingBottomBar),
        matching: find.byType(AnimatedOpacity),
      ),
    )
    .opacity;

void _setView(WidgetTester tester, double height) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(360, height);
  addTearDown(tester.view.reset);
}

class _MockAuthRepository extends Mock implements AuthRepository {}

typedef _Access = SubscriptionAccess Function(String uid);

/// A subscription status: Free and never subscribed unless told otherwise.
SubscriptionAccess _access(
  String uid, {
  bool onSale = false,
  bool plus = false,
  bool lapsed = false,
}) => SubscriptionAccess(
  uid: uid,
  tier: plus ? SubscriptionTier.plus : SubscriptionTier.free,
  verification: plus || lapsed
      ? SubscriptionVerification.verified
      : SubscriptionVerification.noSubscription,
  verifiedAt: plus || lapsed ? DateTime.now() : null,
  validUntil: plus || lapsed
      ? DateTime.now().add(const Duration(minutes: 15))
      : null,
  purchasesAvailable: onSale,
);

class _StatusRepository extends FreeUpsellRepository {
  _StatusRepository(this.access);

  final _Access access;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async => access(uid);
}

void main() {
  setUpAll(() {
    registerFallbackValue(const AuthSignOutRequested());
  });

  late MockAuthBloc authBloc;
  late MockOnboardingBloc onboardingBloc;

  setUp(() {
    authBloc = MockAuthBloc();
    when(() => authBloc.add(any())).thenReturn(null);
    onboardingBloc = MockOnboardingBloc();
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(),
    );
  });

  Widget wrap({
    String? category,
    bool? floatingBar,
    SubscriptionCubit? subscription,
    AuthRepository? auth,
  }) {
    final page = MultiBlocProvider(
      providers: [
        if (subscription != null)
          BlocProvider<SubscriptionCubit>.value(value: subscription),
        BlocProvider<AuthBloc>.value(value: authBloc),
        BlocProvider<ThemeModeCubit>(
          create: (_) => ThemeModeCubit(_MemoryThemeStore()),
        ),
        BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
      ],
      child: MaterialApp(
        home: floatingBar == null
            ? SettingsScreen(categoryId: category)
            : _inShell(const SettingsScreen(), floating: floatingBar),
      ),
    );
    return auth == null
        ? page
        : RepositoryProvider<AuthRepository>.value(value: auth, child: page);
  }

  testWidgets('shows the signed-in email, masked', (tester) async {
    const user = AppUser(
      uid: 'uid-1',
      email: 'a@example.com',
      emailVerified: true,
      isPasswordProvider: true,
    );
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: user,
      ),
    );

    await tester.pumpWidget(wrap(category: 'account'));

    expect(find.text('a•••••@example.com'), findsOneWidget);
  });

  testWidgets('tapping "Sign out" dispatches AuthSignOutRequested', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );

    await tester.pumpWidget(wrap());
    await tester.ensureVisible(find.text('Sign out'));
    await tester.pump();
    await tester.tap(find.text('Sign out'));
    await tester.pump();

    verify(() => authBloc.add(const AuthSignOutRequested())).called(1);
  });

  // Premium audit P1-3: Restore and Manage stay reachable whatever `shells`
  // says. A Free account that never subscribed has no row while Plus is not on
  // sale: the page would only say that it cannot be bought.
  group('the Subscription row', () {
    for (final (name, access, shown) in <(String, _Access, bool)>[
      ('Free, on sale', (uid) => _access(uid, onSale: true), true),
      ('Free, sales closed', _access, false),
      ('paying, sales closed', (uid) => _access(uid, plus: true), true),
      ('lapsed payer, sales closed', (uid) => _access(uid, lapsed: true), true),
      (
        'status unavailable',
        (uid) => SubscriptionAccess(
          uid: uid,
          tier: SubscriptionTier.unknown,
          verification: SubscriptionVerification.unavailable,
        ),
        true,
      ),
    ]) {
      testWidgets('$name: ${shown ? 'shown' : 'absent'}', (tester) async {
        whenListen(
          authBloc,
          const Stream<AuthState>.empty(),
          initialState: const AuthState(),
        );
        final subscription = SubscriptionCubit(
          repository: _StatusRepository(access),
          sessionEpoch: SessionEpoch(),
        );
        addTearDown(subscription.close);
        await tester.pumpWidget(
          wrap(category: 'account', subscription: subscription),
        );
        expect(
          find.text(kSubscriptionRowTitle),
          findsNothing,
          reason: 'nothing is known yet',
        );

        await subscription.setAccount('uid-1');
        await tester.pumpAndSettle();

        expect(
          find.text(kSubscriptionRowTitle),
          shown ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  testWidgets('the Subscription row names the plan once it is certain', (
    tester,
  ) async {
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    final subscription = SubscriptionCubit(
      repository: FreeUpsellRepository(),
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);

    await tester.pumpWidget(
      wrap(category: 'account', subscription: subscription),
    );
    expect(find.text('Free'), findsNothing);

    await subscription.setAccount('uid-1');
    await tester.pumpAndSettle();
    expect(find.text('Free'), findsOneWidget);

    // The home says it beside the handle.
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        profile: identity.Profile(handle: 'ira', displayName: 'Ira Menon'),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(wrap(subscription: subscription));
    expect(find.text('@ira, Free plan'), findsOneWidget);
  });

  testWidgets('Sign-in methods says how many are linked', (tester) async {
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        enabledFeatures: {kFeatureSignInMethods},
      ),
    );
    final auth = _MockAuthRepository();
    when(() => auth.linkedSignInProviders)
        .thenReturn(['google.com', 'password']);

    await tester.pumpWidget(wrap(category: 'account', auth: auth));

    expect(find.text('2 linked'), findsOneWidget);
  });

  testWidgets('builds without billing have no Subscription row', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );

    await tester.pumpWidget(wrap(category: 'account'));

    expect(find.text(kSubscriptionRowTitle), findsNothing);
  });

  testWidgets('shows a "Privacy Policy" list tile', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );

    await tester.pumpWidget(wrap(category: 'about'));

    expect(find.text('Privacy Policy'), findsOneWidget);
  });

  testWidgets('hides "Blocked accounts"/"Muted accounts" when the graph flag '
      'is off, and never offers a private-account toggle', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );

    await tester.pumpWidget(wrap(category: 'privacy'));

    expect(find.text('Blocked and muted accounts'), findsNothing);
    expect(find.textContaining('Private account'), findsNothing);
  });

  testWidgets(
    '"Edit profile"/"Change handle" follow the profile_snapshot flag',
    (tester) async {
      whenListen(
        authBloc,
        Stream<AuthState>.empty(),
        initialState: const AuthState(),
      );

      await tester.pumpWidget(wrap(category: 'account'));
      expect(find.text('Edit profile'), findsNothing);
      expect(find.text('Change handle'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          enabledFeatures: {kFeatureProfileSnapshot},
        ),
      );
      await tester.pumpWidget(wrap(category: 'account'));
      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.text('Change handle'), findsOneWidget);
    },
  );

  testWidgets('"Download my data" follows the account_lifecycle flag', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );

    await tester.pumpWidget(wrap(category: 'account'));
    expect(find.text('Download my data'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        enabledFeatures: {kFeatureAccountLifecycle},
      ),
    );
    await tester.pumpWidget(wrap(category: 'account'));
    expect(find.text('Download my data'), findsOneWidget);
  });

  testWidgets('shows "Blocked accounts"/"Muted accounts" when the graph flag '
      'is on', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(enabledFeatures: {'graph'}),
    );

    await tester.pumpWidget(wrap(category: 'privacy'));

    expect(find.text('Blocked and muted accounts'), findsOneWidget);
    expect(find.text('Blocked accounts'), findsNothing);
    expect(find.text('Muted accounts'), findsNothing);
  });

  testWidgets('hides "Delete account" when the account_lifecycle flag is off', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );

    await tester.pumpWidget(wrap(category: 'account'));
    expect(find.text('Delete account'), findsNothing);
  });

  testWidgets('shows "Delete account" with the account_lifecycle flag', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        enabledFeatures: {'account_lifecycle'},
      ),
    );
    await tester.pumpWidget(wrap(category: 'account'));
    expect(find.text('Delete account'), findsOneWidget);
  });

  testWidgets('shows "Delete account" with account_delete alone, while the '
      'data export stays behind account_lifecycle', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        enabledFeatures: {kFeatureAccountDelete},
      ),
    );
    await tester.pumpWidget(wrap(category: 'account'));
    expect(find.text('Delete account'), findsOneWidget);
    expect(find.text('Download my data'), findsNothing);
  });

  group('under the shell bar (bottom inset)', () {
    Finder signOut() => find.widgetWithText(AppPillButton, 'Sign out');

    /// The height at which Sign out ends 40 dp above the
    /// bottom edge: inside the 78 dp of the floating bar, on a list that
    /// fits the screen without the bar.
    Future<double> shortHeight(WidgetTester tester) async {
      _setView(tester, 2000);
      await tester.pumpWidget(wrap(floatingBar: false));
      await tester.pumpAndSettle();
      return (tester.getRect(signOut()).bottom + 40).roundToDouble();
    }

    setUp(() {
      whenListen(
        authBloc,
        Stream<AuthState>.empty(),
        initialState: const AuthState(),
      );
    });

    testWidgets('Sign out ends above the pill and takes the '
        'tap', (tester) async {
      final height = await shortHeight(tester);
      _setView(tester, height);
      await tester.pumpWidget(wrap(floatingBar: true));
      await tester.pumpAndSettle();
      await _jumpToEnd(tester, signOut());

      expect(_barOpacity(tester), 1);
      final pill = _pillRect(tester);
      expect(pill.top, height - 76);
      expect(tester.getRect(signOut()).bottom, lessThanOrEqualTo(pill.top));
      await tester.tap(signOut());
      await tester.pump();
      verify(() => authBloc.add(const AuthSignOutRequested())).called(1);
    });
  });
}
