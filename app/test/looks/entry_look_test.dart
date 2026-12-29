import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/core/widgets/states/splash_screen.dart';
import 'package:dzeroth/features/account/presentation/account_deleted_screen.dart';
import 'package:dzeroth/features/account/presentation/widgets/account_restricted_view.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/auth_screen.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/bloc/verification_delivery_cubit.dart';
import 'package:dzeroth/features/auth/presentation/welcome_screen.dart';
import 'package:dzeroth/features/auth/presentation/widgets/sign_in_method_unconfirmed_view.dart';
import 'package:dzeroth/features/auth/presentation/widgets/signing_out_overlay.dart';
import 'package:dzeroth/features/auth/presentation/widgets/verify_email_view.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/location/presentation/onboarding_area_screen.dart';
import 'package:dzeroth/features/location/presentation/widgets/area_row.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/create_profile_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/onboarding_communities_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/profile_photo_step_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/session_error_screen.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as communities_pb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../support/fakes/fake_location_repository.dart';
import '../support/fixtures/media_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/not_found_rig.dart';
import '../support/rigs/search_field_rig.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockModeration extends Mock implements ModerationRepository {}

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockIdentity extends Mock implements IdentityRepository {}

class _MockCamera extends Mock implements CameraPhotoService {}

final _communities = [
  (
    'Sunday Sketchers',
    1200,
    communities_pb.CommunityCategory.COMMUNITY_CATEGORY_ART,
  ),
  (
    'Shuttle Buddies',
    860,
    communities_pb.CommunityCategory.COMMUNITY_CATEGORY_SPORTS,
  ),
  (
    'Bengaluru Trails and Weekend Walkers',
    2400,
    communities_pb.CommunityCategory.COMMUNITY_CATEGORY_LEARNING,
  ),
  (
    'Night Metro Club',
    540,
    communities_pb.CommunityCategory.COMMUNITY_CATEGORY_TECH,
  ),
  (
    'Dosa Trail',
    3100,
    communities_pb.CommunityCategory.COMMUNITY_CATEGORY_FOOD,
  ),
];

class _NoThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

// How the app opens, how people get in, and how the pages look when it cannot go on.
void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look,
    Widget page, {
    bool still = false,
    List<BlocProvider<dynamic>> providers = const [],
  }) async {
    tester.view.physicalSize = look.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: look.brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(look.textScale),
          disableAnimations: still,
        ),
        child: child!,
      ),
      home: page,
    );
    await tester.pumpWidget(
      providers.isEmpty
          ? app
          : MultiBlocProvider(providers: providers, child: app),
    );
  }

  pictureScreen('splash_slow', (tester, look) async {
    await open(tester, look, const SplashScreen(), still: true);
    await tester.pump(AppAuthLayout.splashLoaderDelay);
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kDesktopDark, kPhoneLargeText]);

  pictureScreen('session_error', (tester, look) async {
    final bloc = MockSearchOnboardingBloc();
    whenListen(
      bloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.error,
        error: NetworkException('offline'),
      ),
    );
    await open(
      tester,
      look,
      BlocProvider<OnboardingBloc>.value(
        value: bloc,
        child: const SessionErrorScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }, looks: const [...kScreenLooks, kPhoneLargeText]);

  pictureScreen('not_found', (tester, look) async {
    await NotFoundRig(plans: notFoundPlans()).pump(
      tester,
      size: look.size,
      brightness: look.brightness,
      textScale: look.textScale,
    );
  }, looks: const [...kScreenLooks, kPhoneLargeText]);

  Future<void> openAuth(
    WidgetTester tester,
    ScreenLook look,
    Widget page,
  ) async {
    // Where Apple is offered too.
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final bloc = _MockAuthBloc();
    whenListen(
      bloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    final appearance = ThemeModeCubit(_NoThemeStore());
    addTearDown(appearance.close);
    await open(
      tester,
      look,
      RepositoryProvider<AuthRepository>.value(
        value: _MockAuthRepository(),
        child: page,
      ),
      providers: [
        BlocProvider<AuthBloc>.value(value: bloc),
        BlocProvider<ThemeModeCubit>.value(value: appearance),
      ],
    );
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  }

  const looks = [
    ...kScreenLooks,
    kPhoneLargeText,
    ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
  ];

  pictureScreen(
    'welcome',
    (tester, look) => openAuth(tester, look, const WelcomeScreen()),
    looks: looks,
  );

  pictureScreen('sign_in', (tester, look) async {
    await openAuth(tester, look, const AuthScreen(signUp: false));
    await tester.enterText(find.byType(TextField).first, 'ira@example.com');
    await tester.pumpAndSettle();
  }, looks: looks);

  pictureScreen('sign_up', (tester, look) async {
    await openAuth(tester, look, const AuthScreen(signUp: true));
    for (final (i, text) in const [
      'ira@example.com',
      'sunrise-walk-by-lake',
      'sunrise-walk-by-lake',
    ].indexed) {
      await tester.enterText(find.byType(TextField).at(i), text);
    }
    await tester.pumpAndSettle();
  }, looks: looks);

  pictureScreen('password_reset', (tester, look) async {
    await openAuth(tester, look, const AuthScreen(signUp: false));
    await tester.enterText(find.byType(TextField).first, 'ira@example.com');
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kPhoneDark, kDesktopDark]);

  Future<void> openGate(
    WidgetTester tester,
    ScreenLook look,
    Widget page, {
    bool still = false,
    bool signingOut = false,
  }) async {
    final auth = _MockAuthBloc();
    final delivery = VerificationDeliveryCubit();
    addTearDown(delivery.close);
    when(() => auth.verificationDelivery).thenReturn(delivery);
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: AuthState(
        status: AuthStatus.authenticated,
        isSigningOut: signingOut,
        user: const AppUser(
          uid: 'u',
          email: 'ira@example.com',
          emailVerified: false,
          isPasswordProvider: true,
        ),
      ),
    );
    final repository = _MockAuthRepository();
    when(repository.sessionSignInProvider)
        .thenAnswer((_) async => 'google.com');
    final moderation = _MockModeration();
    when(moderation.myEnforcements).thenAnswer(
      (_) async => [
        pb.Enforcement(
          enforcementId: '1',
          kind: pb.EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
          ruleCode: 'HARASSMENT',
          active: true,
          expiresAt: Timestamp.fromDateTime(DateTime(2099, 1, 6, 9).toUtc()),
        ),
      ],
    );
    final appearance = ThemeModeCubit(_NoThemeStore());
    addTearDown(appearance.close);
    await open(
      tester,
      look,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AuthRepository>.value(value: repository),
          RepositoryProvider<ModerationRepository>.value(value: moderation),
        ],
        child: page,
      ),
      still: still,
      providers: [
        BlocProvider<AuthBloc>.value(value: auth),
        BlocProvider<ThemeModeCubit>.value(value: appearance),
      ],
    );
    await tester.pumpAndSettle();
  }

  for (final (name, page) in [
    ('verify_email', const VerifyEmailView()),
    ('method_unconfirmed', const SignInMethodUnconfirmedView()),
    ('account_restricted', const AccountRestrictedView()),
    ('account_deleted', const AccountDeletedScreen()),
  ]) {
    pictureScreen(
      name,
      (tester, look) => openGate(tester, look, page),
      looks: const [...kScreenLooks, kPhoneLargeText],
    );
  }

  pictureScreen(
    'signing_out',
    (tester, look) => openGate(
      tester,
      look,
      const SigningOutOverlay(child: AccountDeletedScreen()),
      still: true,
      signingOut: true,
    ),
    looks: kOverlayLooks,
  );

  Future<void> openStep(
    WidgetTester tester,
    ScreenLook look,
    Widget page,
  ) async {
    final onboarding = MockSearchOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        handle: 'ira',
        displayName: 'Ira Menon',
        bio: 'Slow mornings, sketchbooks and any excuse to be outdoors.',
        handleCheckStatus: HandleCheckStatus.available,
        profile: identity.Profile(
          userId: 'u',
          handle: 'ira',
          displayName: 'Ira Menon',
        ),
        enabledFeatures: const {
          'media',
          'location',
          'communities',
          'beacons',
          'lists',
        },
      ),
    );
    final auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
    final communities = _MockCommunities();
    when(() => communities.listCommunities(pageSize: any(named: 'pageSize')))
        .thenAnswer(
          (_) async => CommunitiesPage(
            communities: [
              for (final (i, (name, members, category)) in _communities.indexed)
                communities_pb.Community(
                  communityId: '$i',
                  name: name,
                  category: category,
                  memberCount: Int64(members),
                ),
            ],
          ),
        );
    await open(
      tester,
      look,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<IdentityRepository>.value(value: _MockIdentity()),
          RepositoryProvider<CommunitiesRepository>.value(value: communities),
          RepositoryProvider<LocationRepository>.value(
            value: FakeLocationRepository()
              ..counts = const {
                'in.tcity': AreaPlans(plans: 40),
                'in.ocity': AreaPlans.few(),
              },
          ),
          RepositoryProvider<ImagePickerService>.value(
            value: FakeImagePicker(),
          ),
          RepositoryProvider<CameraPhotoService?>.value(
            value: look.width < 600 ? _MockCamera() : null,
          ),
          RepositoryProvider<ImageProcessor>.value(value: FakeImageProcessor()),
          RepositoryProvider<MediaRepository>.value(
            value: MockMediaRepository(),
          ),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: page,
      ),
      providers: [
        BlocProvider<AuthBloc>.value(value: auth),
        BlocProvider<OnboardingBloc>.value(value: onboarding),
      ],
    );
    await tester.pumpAndSettle();
  }

  const stepLooks = [
    ...kScreenLooks,
    kPhoneLargeText,
    ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
  ];

  pictureScreen(
    'step_profile',
    (tester, look) => openStep(tester, look, const CreateProfileScreen()),
    looks: stepLooks,
  );
  pictureScreen(
    'step_photo',
    (tester, look) => openStep(tester, look, const ProfilePhotoStepScreen()),
    looks: stepLooks,
  );
  pictureScreen('step_area', (tester, look) async {
    await openStep(tester, look, const OnboardingAreaScreen());
    final row = find.byType(AreaRow).first;
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  }, looks: stepLooks);
  pictureScreen('step_communities', (tester, look) async {
    await openStep(tester, look, const OnboardingCommunitiesScreen());
    for (final name in ['Sunday Sketchers', 'Shuttle Buddies']) {
      await tester.ensureVisible(find.text(name));
      await tester.tap(find.text(name));
    }
    await tester.pumpAndSettle();
  }, looks: stepLooks);
}
