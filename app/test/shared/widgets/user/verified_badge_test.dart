import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

/// A Free account that can buy Plus here (so `subscriptionCanUpsell` is true
/// once the cubit holds the signed-in account).
class _Repository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  @override
  bool get hasStoreUi => true;

  @override
  Future<SubscriptionAccess> getAccess(String uid) async => SubscriptionAccess(
    uid: uid,
    tier: SubscriptionTier.free,
    verification: SubscriptionVerification.noSubscription,
    purchasesAvailable: true,
  );

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async => [
    const SubscriptionOffering(
      packageIdentifier: 'plus-monthly',
      productIdentifier: 'test-plus',
      tier: SubscriptionTier.plus,
      localizedPrice: 'localized-store-price',
      billingPeriod: 'monthly',
    ),
  ];

  @override
  void clearSession() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('verifiedKindOf', () {
    test('brand wins', () {
      expect(verifiedKindOf(brand: true, subscriber: true), VerifiedKind.brand);
      expect(
        verifiedKindOf(brand: true, subscriber: false),
        VerifiedKind.brand,
      );
      expect(
        verifiedKindOf(brand: false, subscriber: true),
        VerifiedKind.person,
      );
      expect(verifiedKindOf(brand: false, subscriber: false), isNull);
    });

    test('the labels', () {
      expect(VerifiedKind.person.label, 'Verified subscriber');
      expect(VerifiedKind.brand.label, 'Verified brand');
    });
  });

  Future<void> pumpBadge(
    WidgetTester tester,
    VerifiedKind kind, {
    Brightness brightness = Brightness.light,
    double size = AppIconSize.sm,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: brightness),
        home: Scaffold(
          body: Center(
            child: VerifiedBadge(kind: kind, size: size),
          ),
        ),
      ),
    );
  }

  Icon icon(WidgetTester tester) => tester.widget<Icon>(
    find.descendant(
      of: find.byType(VerifiedBadge),
      matching: find.byIcon(Icons.verified),
    ),
  );

  for (final brightness in Brightness.values) {
    testWidgets('person badge is blue with label Verified subscriber '
        '(${brightness.name})', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpBadge(tester, VerifiedKind.person, brightness: brightness);
      final glyph = icon(tester);
      expect(glyph.color, AppPhotoPanel.verified);
      expect(glyph.color, const Color(0xFF1D9BF0));
      expect(glyph.shadows ?? const <Shadow>[], isEmpty);
      expect(glyph.size, AppIconSize.sm);
      expect(
        tester.getSemantics(find.byType(VerifiedBadge)),
        matchesSemantics(
          label: 'Verified subscriber',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('brand badge is teal with a glow and label Verified brand '
        '(${brightness.name})', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpBadge(tester, VerifiedKind.brand, brightness: brightness);
      final glyph = icon(tester);
      final context = tester.element(find.byType(VerifiedBadge));
      expect(glyph.color, Theme.of(context).colorScheme.primary);
      expect(
        glyph.color,
        brightness == Brightness.dark
            ? AppPalette.tealElectric
            : AppPalette.tealText,
      );
      expect(glyph.shadows, hasLength(1));
      final glow = glyph.shadows!.single;
      expect(glow.color, AppShadows.primaryGlowColor);
      expect(glow.offset, Offset.zero);
      expect(glow.blurRadius, AppIconSize.sm / 2);
      expect(
        tester.getSemantics(find.byType(VerifiedBadge)),
        matchesSemantics(
          label: 'Verified brand',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });
  }

  testWidgets('the glyph keeps its size; the tap target is at least 32', (
    tester,
  ) async {
    await pumpBadge(tester, VerifiedKind.person);
    expect(tester.getSize(find.byType(VerifiedBadge)), const Size.square(16));
    final center = tester.getCenter(find.byType(VerifiedBadge));
    // 15 px off the centre is outside the 16 px glyph but inside 32 px.
    await tester.tapAt(center + const Offset(15, 15));
    await tester.pumpAndSettle();
    expect(find.text('Verified subscriber'), findsOneWidget);
  });

  testWidgets('on a dark band the brand tick is the bright teal; the person '
      'tick stays blue', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: const Scaffold(
          body: Row(
            children: [
              VerifiedBadge(kind: VerifiedKind.brand, onDark: true),
              VerifiedBadge(kind: VerifiedKind.person, onDark: true),
            ],
          ),
        ),
      ),
    );
    final glyphs = tester
        .widgetList<Icon>(find.byIcon(Icons.verified))
        .map((icon) => icon.color)
        .toList();
    expect(glyphs, [AppPalette.tealElectric, AppPhotoPanel.verified]);
  });

  testWidgets('a given size scales the glyph and the glow', (tester) async {
    await pumpBadge(tester, VerifiedKind.brand, size: 20);
    expect(tester.getSize(find.byType(VerifiedBadge)), const Size.square(20));
    expect(icon(tester).shadows!.single.blurRadius, 10);
  });

  group('tapping opens the sheet; Get Plus only when the viewer can upsell', () {
    late _MockAuth auth;
    late SubscriptionCubit cubit;

    setUp(() {
      auth = _MockAuth();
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
      cubit = SubscriptionCubit(
        repository: _Repository(),
        sessionEpoch: SessionEpoch(),
        now: () => DateTime.now().toUtc(),
      );
    });
    tearDown(() => cubit.close());

    Future<void> pumpRouted(
      WidgetTester tester,
      VerifiedKind kind, {
      required bool withCubit,
    }) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: Center(child: VerifiedBadge(kind: kind)),
            ),
          ),
          GoRoute(
            path: AppRouter.premiumPath,
            builder: (_, _) => const Scaffold(body: Text('PREMIUM')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            if (withCubit) BlocProvider<SubscriptionCubit>.value(value: cubit),
          ],
          child: MaterialApp.router(theme: appLightTheme, routerConfig: router),
        ),
      );
    }

    testWidgets('person, can upsell: Get Plus closes the sheet and opens '
        'the upsell', (tester) async {
      await cubit.setAccount('a');
      await pumpRouted(tester, VerifiedKind.person, withCubit: true);
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();

      expect(find.text('Verified subscriber'), findsOneWidget);
      expect(
        find.text('This account has an active Plus subscription.'),
        findsOneWidget,
      );
      expect(find.text('Get Plus'), findsOneWidget);

      await tester.tap(find.text('Get Plus'));
      await tester.pumpAndSettle();
      expect(find.text('Get Plus'), findsNothing);
      expect(find.text('PREMIUM'), findsOneWidget);
    });

    testWidgets('person, cannot upsell: no Get Plus', (tester) async {
      await pumpRouted(tester, VerifiedKind.person, withCubit: false);
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.text('Verified subscriber'), findsOneWidget);
      expect(find.text('Get Plus'), findsNothing);
    });

    testWidgets('brand: its own copy and never Get Plus', (tester) async {
      await cubit.setAccount('a');
      await pumpRouted(tester, VerifiedKind.brand, withCubit: true);
      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();
      expect(find.text('Verified brand'), findsOneWidget);
      expect(
        find.text(
          'Our team verified this account belongs to the brand it represents.',
        ),
        findsOneWidget,
      );
      expect(find.text('Get Plus'), findsNothing);
    });
  });
}
