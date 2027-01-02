import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/telemetry/telemetry_adapters.dart';
import 'package:dzeroth/core/telemetry/telemetry_consent_store.dart';
import 'package:dzeroth/core/telemetry/telemetry_controller.dart';
import 'package:dzeroth/core/telemetry/telemetry_device_forget.dart';
import 'package:drift/native.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/routes/auth_routes.dart'
    show accountDeletedRoute;
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/account/domain/account_feature_flag.dart';
import 'package:dzeroth/features/account/presentation/delete_account_screen.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/notifications/data/push_opt_in_store.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';

import 'package:dzeroth/shared/widgets/primitives/overlays/app_dialog.dart';

import '../../../support/helpers/form_column.dart';
import '../../../support/fakes/fake_drafts_repository.dart';
import '../../../support/fakes/free_upsell_repository.dart';

import 'package:dzeroth/features/posts/domain/composer_draft.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:material_ui/material_ui.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../core/telemetry/fake_telemetry.dart';
import '../../../support/fakes/fake_push_opt_in_store.dart';

import 'package:dzeroth/core/icons/dz_icons.dart';

class _MockAccounts extends Mock implements AccountRepository {}

/// An account with verified Plus, which counts the visits to the store's page.
class _PlusRepository extends FreeUpsellRepository {
  _PlusRepository({this.hasStoreUi = true});

  @override
  final bool hasStoreUi;
  final managed = <String>[];

  @override
  Future<SubscriptionAccess> getAccess(String uid) async {
    final now = DateTime.now();
    return SubscriptionAccess(
      uid: uid,
      tier: SubscriptionTier.plus,
      verification: SubscriptionVerification.verified,
      verifiedAt: now,
      validUntil: now.add(const Duration(days: 30)),
      purchasesAvailable: true,
    );
  }

  @override
  Future<void> openStoreSubscriptions(String uid) async => managed.add(uid);
}

class _MockAuth extends Mock implements AuthRepository {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockPlans extends Mock implements BeaconsRepository {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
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

void main() {
  late _MockAccounts accounts;
  late _MockAuth auth;
  late _MockAuthBloc authBloc;
  late _MockOnboardingBloc onboardingBloc;
  late FakePushOptInStore optIn;
  late FakeDraftsRepository drafts;
  late List<Object> reported;
  String? passwordSeen;

  setUpAll(() {
    registerFallbackValue(const AuthSignOutRequested());
  });

  setUp(() {
    passwordSeen = null;
    accounts = _MockAccounts();
    auth = _MockAuth();
    authBloc = _MockAuthBloc();
    onboardingBloc = _MockOnboardingBloc();
    reported = [];
    drafts = FakeDraftsRepository();
    // Two accounts remembered a "Not now"; only the deleted one may go.
    optIn = FakePushOptInStore(
      records: {
        'uid-1': DateTime.now().toUtc(),
        'uid-2': DateTime.now().toUtc(),
      },
    );
    when(() => authBloc.add(any())).thenReturn(null);
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'uid-1',
          email: 'a@example.com',
          emailVerified: true,
          isPasswordProvider: false,
        ),
      ),
    );
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: const {kFeatureAccountLifecycle},
        profile: identity.Profile(userId: 'u1', handle: 'Kaif'),
      ),
    );
    when(() => auth.reauthNeedsGesture).thenReturn(false);
    when(() => auth.canSkipDeleteReauth).thenReturn(false);
    when(() => auth.reauthUsesPassword).thenReturn(false);
    when(
      () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
    ).thenAnswer((_) async => const ReauthResult());
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer((_) async => DateTime(2026));
  });

  Future<GoRouter> pump(
    WidgetTester tester, {
    Size? size,
    double textScale = 1,
    String initial = AppRouter.deleteAccountPath,
    TelemetryDeviceForget? telemetry,
    bool? floatingBar,
    Widget Function(Widget screen)? wrapScreen,
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: AppRouter.deleteAccountPath,
          builder: (_, _) => wrapScreen != null
              ? wrapScreen(const DeleteAccountScreen())
              : floatingBar == null
              ? const DeleteAccountScreen()
              : _inShell(const DeleteAccountScreen(), floating: floatingBar),
        ),
        // The app's own route: it hands the deleted uid (`extra`) on.
        accountDeletedRoute(),
        GoRoute(
          path: AppRouter.exportDataPath,
          builder: (_, _) => const Scaffold(body: Text('export stub')),
        ),
        GoRoute(
          path: AppRouter.onboardingPath,
          builder: (_, _) => const Scaffold(body: Text('setup stub')),
        ),
        GoRoute(
          path: AppRouter.welcomePath,
          builder: (_, _) => const Scaffold(body: Text('welcome stub')),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AccountRepository>.value(value: accounts),
          RepositoryProvider<AuthRepository>.value(value: auth),
          RepositoryProvider<PushOptInStore>.value(value: optIn),
          RepositoryProvider<DraftsRepository>.value(value: drafts),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, _) => reported.add(error),
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
          ],
          child: TelemetryForgetScope(
            forget: telemetry ?? const TelemetryDeviceForget.none(),
            child: MaterialApp.router(
              routerConfig: router,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  // R4: the action is the danger pill (DeleteAccount.dc.html).
  Finder button() => find.widgetWithText(AppPillButton, 'Delete my account');

  Future<void> tapDelete(WidgetTester tester) async {
    await tester.ensureVisible(button());
    await tester.pump();
    await tester.tap(button());
  }

  bool enabled(WidgetTester tester) {
    final pill = tester.widget<AppPillButton>(button());
    return pill.onPressed != null && !pill.busy;
  }

  Future<void> typeHandle(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const ValueKey('delete-account-handle')),
      text,
    );
    await tester.pump();
  }

  testWidgets('explains the consequences and links to the export', (
    tester,
  ) async {
    await pump(tester);

    expect(find.textContaining('permanent'), findsOneWidget);
    expect(find.text(kDeleteRetainedNote), findsOneWidget);
    for (final goes in [
      '@Kaif',
      'With their photos and replies',
      'People going will be told',
      'The messages you sent',
    ]) {
      expect(find.text(goes), findsOneWidget, reason: goes);
    }
    await tester.ensureVisible(find.text('Download my data first'));
    await tester.pump();
    await tester.tap(find.text('Download my data first'));
    await tester.pumpAndSettle();
    expect(find.text('export stub'), findsOneWidget);
  });

  testWidgets('no export is offered while its page is off', (tester) async {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: const {kFeatureAccountDelete},
        profile: identity.Profile(userId: 'u1', handle: 'Kaif'),
      ),
    );
    await pump(tester);
    expect(find.text('Delete my account'), findsOneWidget);
    expect(find.text('Download my data first'), findsNothing);
  });

  // Premium audit P1-4: a store subscription outlives the account.
  testWidgets('builds that sell Plus say deletion does not cancel it', (
    tester,
  ) async {
    final subscription = SubscriptionCubit(
      repository: FreeUpsellRepository(),
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);
    await pump(
      tester,
      wrapScreen: (screen) => BlocProvider<SubscriptionCubit>.value(
        value: subscription,
        child: screen,
      ),
    );
    expect(find.text(kDeleteKeepsSubscriptionNote), findsOneWidget);
    await subscription.setAccount('uid-1');
    await tester.pumpAndSettle();
    // Free: there is nothing to manage.
    expect(find.text('Manage subscription'), findsNothing);
  });

  testWidgets('someone with Plus gets to the store page from here', (
    tester,
  ) async {
    final store = _PlusRepository();
    final subscription = SubscriptionCubit(
      repository: store,
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);
    await subscription.setAccount('uid-1');
    await pump(
      tester,
      wrapScreen: (screen) => BlocProvider<SubscriptionCubit>.value(
        value: subscription,
        child: screen,
      ),
    );
    expect(find.text(kDeleteKeepsSubscriptionNote), findsOneWidget);
    final manage = find.widgetWithText(AppPillButton, 'Manage subscription');
    await tester.ensureVisible(manage);
    await tester.pump();
    await tester.tap(manage);
    await tester.pumpAndSettle();
    expect(store.managed, ['uid-1']);
    // Managing the subscription deletes nothing.
    verifyNever(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    );
  });

  testWidgets('a build with no store shows the note without the button', (
    tester,
  ) async {
    final subscription = SubscriptionCubit(
      repository: _PlusRepository(hasStoreUi: false),
      sessionEpoch: SessionEpoch(),
    );
    addTearDown(subscription.close);
    await subscription.setAccount('uid-1');
    await pump(
      tester,
      wrapScreen: (screen) => BlocProvider<SubscriptionCubit>.value(
        value: subscription,
        child: screen,
      ),
    );
    expect(find.text(kDeleteKeepsSubscriptionNote), findsOneWidget);
    expect(find.text('Manage subscription'), findsNothing);
  });

  testWidgets('builds without billing say nothing about Plus', (tester) async {
    await pump(tester);
    expect(find.textContaining('Plus subscription'), findsNothing);
  });

  testWidgets('the button stays disabled until the handle matches', (
    tester,
  ) async {
    await pump(tester);

    expect(enabled(tester), isFalse);
    await typeHandle(tester, 'wrong');
    expect(enabled(tester), isFalse);
    await typeHandle(tester, '@kaif ');
    expect(enabled(tester), isTrue);
    verifyNever(
      () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
    );
  });

  testWidgets('success re-auths, deletes once, signs out and confirms', (
    tester,
  ) async {
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    verify(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).called(1);
    verify(
      () => authBloc.add(
        const AuthSignOutRequested(
          reason: SessionEnd.accountDeleted,
          uid: 'uid-1',
        ),
      ),
    ).called(1);
    expect(find.text('Your account is being deleted'), findsOneWidget);

    await tester.tap(find.text('Back to the start'));
    await tester.pumpAndSettle();
    expect(find.text('welcome stub'), findsOneWidget);
    // The confirmation page got the deleted uid from the flow: its own
    // sign-out (still authenticated in this rig) is the deletion's again.
    verify(
      () => authBloc.add(
        const AuthSignOutRequested(
          reason: SessionEnd.accountDeleted,
          uid: 'uid-1',
        ),
      ),
    ).called(1);
  });

  testWidgets('success wipes the deleted uid\'s drafts and only that uid\'s', (
    tester,
  ) async {
    ComposerDraft draft(String id, String uid) => ComposerDraft(
      id: id,
      uid: uid,
      text: 'unsent $id',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await drafts.upsert(draft('a', 'uid-1'));
    await drafts.upsert(draft('b', 'uid-2'));
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(drafts.wiped, ['uid-1']);
    expect(await drafts.watch('uid-1').first, isEmpty);
    expect((await drafts.watch('uid-2').first).map((d) => d.id), ['b']);
  });

  testWidgets('success forgets the deleted uid\'s "Not now" before the final '
      'page, and only that uid', (tester) async {
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(optIn.forgotten, ['uid-1']);
    expect(optIn.records.keys, ['uid-2']);
    expect(find.text('Your account is being deleted'), findsOneWidget);
  });

  testWidgets('success forgets the device telemetry of the deleted uid before '
      'the final page (TEL-8)', (tester) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final consent = TelemetryConsentStore(database);
    final log = CallLog();
    final controller = TelemetryController(
      adapters: TelemetryAdapters(
        crash: FakeCrashReporter(log),
        analytics: FakeUsageAnalytics(log),
      ),
      platformSupported: true,
      consent: consent,
      debugLog: (_) {},
    );
    addTearDown(() async {
      await controller.dispose();
      await consent.dispose();
      await database.close();
    });
    for (final uid in ['uid-1', 'uid-2']) {
      await consent.setAll(uid, {
        TelemetryKind.crash: ConsentChoice.on,
        TelemetryKind.usage: ConsentChoice.on,
      });
    }
    log.clear();
    await pump(
      tester,
      telemetry: TelemetryDeviceForget.of(
        consent: consent,
        controller: controller,
      ),
    );
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(await database.readSetting('telemetry_consent:crash:uid-1'), isNull);
    expect(await database.readSetting('telemetry_consent:usage:uid-1'), isNull);
    expect(await database.readSetting('telemetry_consent:crash:uid-2'), 'on');
    expect(log.calls, containsAll(['crash.deleteUnsent', 'usage.reset']));
    expect(find.text('Your account is being deleted'), findsOneWidget);
  });

  testWidgets('a failed delete leaves the device telemetry alone', (
    tester,
  ) async {
    var forgotten = <String>[];
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenThrow(const UnknownApiException('boom'));
    await pump(
      tester,
      telemetry: TelemetryDeviceForget((uid) async => forgotten.add(uid)),
    );
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(forgotten, isEmpty);
  });

  testWidgets('a failed delete leaves the "Not now" record alone', (
    tester,
  ) async {
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenThrow(const NetworkException('offline'));
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(optIn.forgotten, isEmpty);
    expect(optIn.records.keys, containsAll(['uid-1', 'uid-2']));
  });

  testWidgets('a failed delete leaves the unsent posts alone', (tester) async {
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenThrow(const NetworkException('offline'));
    await drafts.upsert(
      ComposerDraft(
        id: 'a',
        uid: 'uid-1',
        text: 'still mine',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(drafts.wiped, isEmpty);
    expect((await drafts.watch('uid-1').first).map((d) => d.id), ['a']);
  });

  testWidgets('W6-19: deleteAll failing is reported, the "Not now" record is '
      'still forgotten and the final page still shows', (tester) async {
    drafts = _FailingDeleteAllDrafts();
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(reported, hasLength(1));
    expect(optIn.forgotten, ['uid-1']);
    expect(find.text('Your account is being deleted'), findsOneWidget);
    verify(
      () => authBloc.add(
        const AuthSignOutRequested(
          reason: SessionEnd.accountDeleted,
          uid: 'uid-1',
        ),
      ),
    ).called(1);
  });

  testWidgets('a storage failure is reported and never blocks the final page', (
    tester,
  ) async {
    optIn.failForget = true;
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(reported, hasLength(1));
    expect(find.text('Your account is being deleted'), findsOneWidget);
    verify(
      () => authBloc.add(
        const AuthSignOutRequested(
          reason: SessionEnd.accountDeleted,
          uid: 'uid-1',
        ),
      ),
    ).called(1);
  });

  testWidgets('the client sign-out racing the cubit still forgets the uid', (
    tester,
  ) async {
    final signedOut = StreamController<AuthState>();
    addTearDown(signedOut.close);
    whenListen(
      authBloc,
      signedOut.stream,
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'uid-1',
          email: 'a@example.com',
          emailVerified: true,
          isPasswordProvider: false,
        ),
      ),
    );
    final gate = Completer<DateTime?>();
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer((_) => gate.future);
    await pump(tester);
    await typeHandle(tester, 'kaif');
    await tapDelete(tester);
    await tester.pump();

    signedOut.add(const AuthState(status: AuthStatus.unauthenticated));
    await tester.pumpAndSettle();

    expect(optIn.forgotten, ['uid-1']);
    expect(find.text('Your account is being deleted'), findsOneWidget);
  });

  testWidgets('cancelled re-auth sends nothing and says so', (tester) async {
    when(
      () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
    ).thenThrow(const AuthFailure.cancelled());
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    verifyNever(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    );
    expect(find.textContaining('Nothing was changed'), findsOneWidget);
    expect(enabled(tester), isTrue);
  });

  testWidgets('REAUTH_REQUIRED after re-auth shows an error, no loop', (
    tester,
  ) async {
    when(() => auth.reauthNeedsGesture).thenReturn(true);
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenThrow(const ReauthRequiredException('stale'));
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining("couldn't confirm it's you"), findsOneWidget);
    verify(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).called(1);
    verifyNever(() => authBloc.add(any()));
  });

  testWidgets('a network error is friendly and keeps the screen', (
    tester,
  ) async {
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenThrow(const NetworkException('boom'));
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('No connection'), findsOneWidget);
    expect(find.text('Delete account'), findsOneWidget);
  });

  testWidgets('shows progress and blocks a second tap while working', (
    tester,
  ) async {
    final gate = Completer<DateTime?>();
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer((_) => gate.future);
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(enabled(tester), isFalse);
    gate.complete(null);
    await tester.pumpAndSettle();
  });

  for (final size in const [Size(360, 640), Size(800, 1024), Size(1400, 900)]) {
    testWidgets('no overflow at ${size.width.toInt()}dp', (tester) async {
      await pump(tester, size: size);
      expect(tester.takeException(), isNull);
    });
  }

  for (final path in const [
    AppRouter.deleteAccountPath,
    AppRouter.accountDeletedPath,
  ]) {
    testWidgets('no overflow at 2x text on 360x640 ($path)', (tester) async {
      await pump(
        tester,
        size: const Size(360, 640),
        textScale: 2,
        initial: path,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ACCOUNT_RESTRICTED shows the in-progress deletion message', (
    tester,
  ) async {
    when(
      () =>
          accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
    ).thenThrow(const AccountRestrictedException('restricted'));
    await pump(tester);
    await typeHandle(tester, 'kaif');

    await tapDelete(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('deletion is in progress'), findsOneWidget);
    verifyNever(() => authBloc.add(any()));
  });

  /// [reauthUses] is what the re-auth would ask for (defaults to
  /// [password]): false for an account with Google or Apple linked next to
  /// its password.
  void signInAs({required bool password, bool? reauthUses}) {
    when(() => auth.reauthUsesPassword).thenReturn(reauthUses ?? password);
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'uid-1',
          email: 'a@example.com',
          emailVerified: true,
          isPasswordProvider: password,
        ),
      ),
    );
  }

  Future<void> typePassword(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const ValueKey('delete-account-password')),
      text,
    );
    await tester.pump();
  }

  /// The re-auth reads the inline field through the prompt, like Firebase
  /// would; [wrong] makes it fail the way a bad password does.
  void stubPasswordReauth({String? wrong}) {
    when(
      () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
    ).thenAnswer((invocation) async {
      final prompt =
          invocation.namedArguments[#promptPassword]
              as Future<String?> Function();
      final password = await prompt();
      passwordSeen = password;
      if (password == wrong) throw const AuthFailure.invalidCredentials();
      return const ReauthResult();
    });
  }

  void verifyDeletes(int n) => verify(
    () => accounts.deleteAccount(idempotencyKey: any(named: 'idempotencyKey')),
  ).called(n);

  group('Google or Apple linked next to a password', () {
    setUp(() => signInAs(password: true, reauthUses: false));

    testWidgets('shows no password field and re-confirms through the '
        'provider, like the re-auth does', (tester) async {
      await pump(tester, size: const Size(800, 1400));
      expect(find.text('Enter your password to confirm'), findsNothing);
      expect(
        find.byKey(const ValueKey('delete-account-password')),
        findsNothing,
      );
      await typeHandle(tester, 'kaif');
      expect(enabled(tester), isTrue);

      await tapDelete(tester);
      await tester.pumpAndSettle();

      verify(
        () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
      ).called(1);
      verifyDeletes(1);
      expect(find.text('Your account is being deleted'), findsOneWidget);
    });
  });

  group('inline password (password accounts)', () {
    setUp(() => signInAs(password: true));

    testWidgets('no dialog: the field is on the page and Delete needs it', (
      tester,
    ) async {
      stubPasswordReauth();
      await pump(tester, size: const Size(800, 1400));
      expect(find.text('Enter your password to confirm'), findsOneWidget);
      await typeHandle(tester, 'kaif');
      expect(enabled(tester), isFalse);
      await typePassword(tester, 's3cret');
      expect(enabled(tester), isTrue);

      await tapDelete(tester);
      await tester.pumpAndSettle();

      expect(find.byType(AppDialog), findsNothing);
      expect(passwordSeen, 's3cret');
      verifyDeletes(1);
      verifyNever(() => auth.canSkipDeleteReauth);
      expect(find.text('Your account is being deleted'), findsOneWidget);
    });

    testWidgets('the password can be shown while it is typed', (tester) async {
      stubPasswordReauth();
      await pump(tester, size: const Size(800, 1400));
      await typePassword(tester, 's3cret');
      bool hidden() => tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('delete-account-password')),
              matching: find.byType(TextField),
            ),
          )
          .obscureText;
      expect(hidden(), isTrue);
      expect(find.byTooltip('Show password'), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(hidden(), isFalse);
    });

    testWidgets('a wrong password shows the error under the field and '
        'deletes nothing; fixing it retries with the same key', (tester) async {
      stubPasswordReauth(wrong: 'bad');
      final keys = <String>[];
      when(
        () => accounts.deleteAccount(
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((i) async {
        keys.add(i.namedArguments[#idempotencyKey] as String);
        return DateTime(2026);
      });
      await pump(tester, size: const Size(800, 1400));
      await typeHandle(tester, 'kaif');
      await typePassword(tester, 'bad');

      await tapDelete(tester);
      await tester.pumpAndSettle();

      expect(find.text('Incorrect password. Try again.'), findsOneWidget);
      // Shown once, inline: not repeated as the generic status line.
      expect(find.text('Incorrect email or password.'), findsNothing);
      expect(keys, isEmpty);
      verifyNever(() => authBloc.add(any()));

      await typePassword(tester, 'good');
      expect(find.text('Incorrect password. Try again.'), findsNothing);
      await tapDelete(tester);
      await tester.pumpAndSettle();
      expect(keys, hasLength(1));
      expect(find.text('Your account is being deleted'), findsOneWidget);
    });
  });

  group('federated accounts (Google / Apple)', () {
    setUp(() => signInAs(password: false));

    testWidgets('no password field; the handle gate tolerates case and @', (
      tester,
    ) async {
      await pump(tester);
      expect(
        find.byKey(const ValueKey('delete-account-password')),
        findsNothing,
      );
      expect(enabled(tester), isFalse);
      await typeHandle(tester, 'someone-else');
      expect(enabled(tester), isFalse);
      await typeHandle(tester, '@KAIF');
      expect(enabled(tester), isTrue);
      await typeHandle(tester, ' kaif ');
      expect(enabled(tester), isTrue);
      await typeHandle(tester, 'kaif2');
      expect(enabled(tester), isFalse);
    });

    testWidgets('the provider re-auth runs once, then the delete', (
      tester,
    ) async {
      await pump(tester);
      await typeHandle(tester, '@kaif');
      await tapDelete(tester);
      await tester.pumpAndSettle();
      verify(
        () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
      ).called(1);
      verifyDeletes(1);
    });

    testWidgets('a recent Google sign-in skips the picker', (tester) async {
      when(() => auth.canSkipDeleteReauth).thenReturn(true);
      await pump(tester);
      await typeHandle(tester, 'kaif');
      await tapDelete(tester);
      await tester.pumpAndSettle();
      verifyNever(
        () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
      );
      verifyDeletes(1);
    });

    testWidgets('Apple: the fresh code is revoked once the delete is '
        'accepted', (tester) async {
      when(
        () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
      ).thenAnswer(
        (_) async => const ReauthResult(appleAuthorizationCode: 'c'),
      );
      when(() => auth.revokeAppleToken(any())).thenAnswer((_) async {});
      await pump(tester);
      await typeHandle(tester, 'kaif');
      await tapDelete(tester);
      await tester.pumpAndSettle();
      verifyInOrder([
        () => accounts.deleteAccount(
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
        () => auth.revokeAppleToken('c'),
      ]);
    });

    testWidgets('cancelling the provider sheet sends nothing', (tester) async {
      when(
        () => auth.reauthenticate(promptPassword: any(named: 'promptPassword')),
      ).thenThrow(const AuthFailure.cancelled());
      await pump(tester);
      await typeHandle(tester, 'kaif');
      await tapDelete(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing was changed'), findsOneWidget);
      verifyNever(
        () => accounts.deleteAccount(
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
    });
  });

  testWidgets('m9: a deletion screen that captured no uid sends a sign-out '
      'that arms nothing', (tester) async {
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
    await pump(tester);
    await typeHandle(tester, 'kaif');
    await tapDelete(tester);
    await tester.pumpAndSettle();
    verify(() => authBloc.add(const AuthSignOutRequested(arm: false)))
        .called(1);
    verifyNever(
      () => authBloc.add(
        any(
          that: isA<AuthSignOutRequested>().having((e) => e.arm, 'arm', true),
        ),
      ),
    );
  });

  testWidgets('Back to the start signs out again while still authenticated', (
    tester,
  ) async {
    await pump(tester, initial: AppRouter.accountDeletedPath);

    await tester.tap(find.text('Back to the start'));
    await tester.pumpAndSettle();

    // N3: reached without the deleted uid (a reload or a typed URL): the
    // sign-out arms nothing, so the signed-in user's vault is kept (a real
    // deletion's wipe is already journalled).
    verify(() => authBloc.add(const AuthSignOutRequested(arm: false)))
        .called(1);
    verifyNever(
      () => authBloc.add(
        any(
          that: isA<AuthSignOutRequested>().having((e) => e.arm, 'arm', true),
        ),
      ),
    );
    expect(find.text('welcome stub'), findsOneWidget);
  });

  testWidgets(
    'Back to the start does not sign out again when already unauthenticated',
    (tester) async {
      whenListen(
        authBloc,
        const Stream<AuthState>.empty(),
        initialState: const AuthState(status: AuthStatus.unauthenticated),
      );
      await pump(tester, initial: AppRouter.accountDeletedPath);

      await tester.tap(find.text('Back to the start'));
      await tester.pumpAndSettle();

      verifyNever(() => authBloc.add(any()));
      expect(find.text('welcome stub'), findsOneWidget);
    },
  );

  group('for a suspended account', () {
    // AccountRestrictedView opens it over itself, not by its route.
    Future<void> openOver(WidgetTester tester) async {
      await pump(
        tester,
        wrapScreen: (_) => Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DeleteAccountScreen(suspended: true),
              ),
            ),
            child: const Text('restricted stub'),
          ),
        ),
      );
      await tester.tap(find.text('restricted stub'));
      await tester.pumpAndSettle();
    }

    testWidgets('its profile not loaded, DELETE confirms and the account goes', (
      tester,
    ) async {
      // GetMe is refused, so a device without the cached profile has no handle.
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          status: OnboardingStatus.loading,
          accountRestricted: true,
        ),
      );
      await openOver(tester);
      expect(find.textContaining("haven't made a profile"), findsNothing);
      expect(find.text('Keep setting up'), findsNothing);
      expect(find.text('Your profile and handle'), findsOneWidget);
      expect(enabled(tester), isFalse);

      await typeHandle(tester, 'delete');
      expect(enabled(tester), isTrue);
      await tapDelete(tester);
      await tester.pumpAndSettle();
      verify(
        () => accounts.deleteAccount(
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(find.text('Your account is being deleted'), findsOneWidget);
    });

    testWidgets('its handle known, it is asked for as usual', (tester) async {
      await openOver(tester);
      await typeHandle(tester, 'delete');
      expect(enabled(tester), isFalse);
      await typeHandle(tester, 'kaif');
      expect(enabled(tester), isTrue);
      // The export route is behind the restricted view, which offers its own.
      expect(find.text('Download my data first'), findsNothing);
    });
  });

  group('during setup (no profile yet)', () {
    setUp(() {
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          status: OnboardingStatus.profileRequired,
        ),
      );
      when(() => auth.linkedSignInProviders).thenReturn(['google.com']);
      when(() => auth.deleteCurrentUser()).thenAnswer((_) async {});
      when(
        () => accounts.deleteAccount(
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenThrow(const ProfileRequiredException('x', fromServerReason: true));
    });

    testWidgets('lists the email and the sign-in method, no export and '
        'nothing to type; client delete after PROFILE_REQUIRED', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Delete this account?'), findsOneWidget);
      expect(find.text('a@example.com'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
      expect(find.text('Download my data first'), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await tapDelete(tester);
      await tester.pumpAndSettle();
      verify(() => auth.deleteCurrentUser()).called(1);
      expect(find.text('Your account is being deleted'), findsOneWidget);
    });

    testWidgets('a password account still types it first', (tester) async {
      when(() => auth.reauthUsesPassword).thenReturn(true);
      await pump(tester);
      expect(enabled(tester), isFalse);
      await tester.enterText(
        find.byKey(const ValueKey('delete-account-password')),
        's3cret',
      );
      await tester.pump();
      expect(enabled(tester), isTrue);
    });

    for (final size in const [Size(390, 844), Size(1024, 768)]) {
      testWidgets('${size.width.toInt()}: Keep setting up goes back to the '
          'steps', (tester) async {
        await pump(tester, size: size);
        expect(tester.takeException(), isNull);
        await tester.tap(find.widgetWithText(AppPillButton, 'Keep setting up'));
        await tester.pumpAndSettle();
        expect(find.text('setup stub'), findsOneWidget);
        verifyNever(() => auth.deleteCurrentUser());
      });
    }
  });

  testWidgets('says how many posts and plans go', (tester) async {
    final plans = _MockPlans();
    // The id the server knows the account by, never the Firebase uid: with
    // public_ids on it refuses that one.
    when(() => plans.listHosted('u1'))
        .thenAnswer((_) async => const HostedPlans(views: [], hosted: 9));
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: const {kFeatureBeacons},
        profile: identity.Profile(
          userId: 'u1',
          handle: 'Kaif',
          postsCount: Int64(1284),
        ),
      ),
    );
    Widget withPlans(Widget screen) =>
        RepositoryProvider<BeaconsRepository>.value(
          value: plans,
          child: screen,
        );
    await pump(tester, wrapScreen: withPlans);
    expect(find.text('1,284 posts and your articles'), findsOneWidget);
    expect(find.text('9 plans you hosted'), findsOneWidget);

    // Without an answer the line stands without the number.
    when(() => plans.listHosted('u1'))
        .thenThrow(const NetworkException('offline'));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, wrapScreen: withPlans);
    expect(find.text('The plans you host'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('handleMatches ignores case, @ and spaces', () {
    expect(handleMatches(' @KAIF ', 'kaif'), isTrue);
    expect(handleMatches('@Kaif', 'kAIF'), isTrue);
    expect(handleMatches('', ''), isFalse);
    expect(handleMatches('kai', 'kaif'), isFalse);
  });

  testWidgets('the onboarding route (outside the shell) ends above a 34 dp '
      'home indicator', (tester) async {
    // A caller with no profile yet reaches the page from onboarding, through
    // the real router: a root route, no bottom bar.
    final noProfile = _MockOnboardingBloc();
    whenListen(
      noProfile,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.profileRequired,
      ),
    );
    when(() => auth.linkedSignInProviders).thenReturn(['google.com']);
    final appRouter = AppRouter(authBloc: authBloc, onboardingBloc: noProfile);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AccountRepository>.value(value: accounts),
          RepositoryProvider<AuthRepository>.value(value: auth),
          RepositoryProvider<PushOptInStore>.value(value: optIn),
          RepositoryProvider<DraftsRepository>.value(value: drafts),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, _) => reported.add(error),
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<OnboardingBloc>.value(value: noProfile),
          ],
          child: TelemetryForgetScope(
            forget: const TelemetryDeviceForget.none(),
            child: MaterialApp.router(routerConfig: appRouter.router),
          ),
        ),
      ),
    );
    appRouter.router.go(AppRouter.onboardingDeletePath);
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    expect(
      tester
          .getRect(find.widgetWithText(AppPillButton, 'Keep setting up'))
          .bottom,
      lessThanOrEqualTo(800 - 34),
    );
  });

  group('under the shell bar (bottom inset)', () {
    const size = Size(360, 640);

    testWidgets('"Delete my account" ends above the pill', (tester) async {
      await pump(tester, size: size, floatingBar: true);

      expect(_barOpacity(tester), 1);
      final pill = _pillRect(tester);
      expect(pill.top, size.height - 76);
      expect(tester.getRect(button()).bottom, lessThanOrEqualTo(pill.top));
    });
  });
  group('the column', () {
    for (final width in [360.0, 600.0, 1024.0, 1440.0]) {
      testWidgets('${width.toInt()}: at most 640, centred', (tester) async {
        await pump(tester, size: Size(width, 900));
        final column = tester.getRect(findFormColumn());
        expect(column.width, width < 640 ? width : 640);
        expect(column.center.dx, width / 2);
      });
    }
  });

  group('the page', () {
    testWidgets('a phone pins the actions; the rest scrolls behind them', (
      tester,
    ) async {
      signInAs(password: true);
      await pump(tester, size: const Size(390, 844));
      final pill = tester.widget<AppPillButton>(button());
      expect(pill.variant, AppButtonVariant.danger);
      expect(enabled(tester), isFalse);
      expect(tester.getSize(button()), const Size(358, 52));
      final pinned = tester.getRect(button());
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(button()), pinned);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('delete-account-password')))
            .bottom,
        lessThan(pinned.top),
      );
    });

    testWidgets(
      'then the deleted page: what happens next and Back to the start',
      (tester) async {
        await pump(tester);
        await typeHandle(tester, 'kaif');
        await tapDelete(tester);
        await tester.pumpAndSettle();
        expect(find.text('Your account is being deleted'), findsOneWidget);
        expect(
          tester
              .widget<AppPillButton>(
                find.widgetWithText(AppPillButton, 'Back to the start'),
              )
              .variant,
          AppButtonVariant.primary,
        );
      },
    );
  });
}

/// A drafts store whose wipe throws (a locked or corrupt database).
class _FailingDeleteAllDrafts extends FakeDraftsRepository {
  @override
  Future<void> deleteAll(String uid) async => throw StateError('disk');
}
