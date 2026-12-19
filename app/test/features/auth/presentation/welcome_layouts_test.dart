import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart'
    show SessionEndedException;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart'
    show kSignedOutAfterOwnRemovalNotice;
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/privacy_policy_link.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/sign_in_screen.dart';
import 'package:dzeroth/features/auth/presentation/sign_up_screen.dart';
import 'package:dzeroth/features/auth/presentation/welcome_screen.dart';
import 'package:dzeroth/features/auth/presentation/widgets/session_ended_notice.dart';
import 'package:dzeroth/features/auth/presentation/widgets/auth_page_layout.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_brand_mark.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _FakeLauncher extends UrlLauncherPlatform {
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

class _Stub extends StatelessWidget {
  const _Stub(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Scaffold(body: Text(text));
}

const _screenshots = bool.fromEnvironment('WELCOME_SCREENSHOTS');
final _captureKey = GlobalKey();

/// Welcome (Main) at phone, tablet and desktop widths: the same actions at
/// each, the desktop's brand hero beside the panel.
void main() {
  const phone = Size(390, 844);
  // Portrait tablet: the centred column (the split starts at 840 dp).
  const tablet = Size(768, 1024);
  const desktop = Size(1440, 900);

  late _MockAuthBloc bloc;
  late _FakeLauncher launcher;
  late GoRouter router;

  setUpAll(() async {
    registerFallbackValue(const AuthGoogleSignInRequested());
    if (!_screenshots) return;
    for (final family in ['Inter']) {
      const font = 'Inter';
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
    var sdk = File(Platform.resolvedExecutable).parent;
    while (!File(
      '${sdk.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).existsSync()) {
      sdk = sdk.parent;
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '${sdk.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });

  setUp(() {
    bloc = _MockAuthBloc();
    launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
    when(() => bloc.add(any())).thenReturn(null);
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = phone,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    AuthState state = const AuthState(),
    bool realForms = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(bloc, const Stream<AuthState>.empty(), initialState: state);
    router = GoRouter(
      initialLocation: AppRouter.welcomePath,
      routes: [
        GoRoute(
          path: AppRouter.welcomePath,
          builder: (_, _) => const WelcomeScreen(),
        ),
        GoRoute(
          path: AppRouter.signInPath,
          builder: (_, _) =>
              realForms ? const SignInScreen() : const _Stub('sign in stub'),
        ),
        GoRoute(
          path: AppRouter.signUpPath,
          builder: (_, _) =>
              realForms ? const SignUpScreen() : const _Stub('sign up stub'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: bloc,
        child: RepaintBoundary(
          key: _captureKey,
          child: MaterialApp.router(
            routerConfig: router,
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: true,
              ),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The Apple pill shows on macOS (and iOS, web) only, as on the forms.
  Future<void> asMac(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Finder heroHeadline() =>
      find.text('Your plans\ndeserve company.', findRichText: true);
  Finder panelHeadline() =>
      find.text('Make nearby happen.', findRichText: true);

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('the three looks', () {
    testWidgets('phone: brand, sample plans, then sign-in actions', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('DZEROTH'), findsOneWidget);
      expect(find.text('ZERO DISTANCE'), findsOneWidget);
      expect(heroHeadline(), findsOneWidget);
      expect(find.text('Founder coffee & teardown'), findsOneWidget);
      expect(find.text('Weekend build sprint'), findsOneWidget);
      expect(
        find.text(
          'Meet builders, founders, and thoughtful people nearby. Calm feeds, real plans, encrypted chat.',
        ),
        findsOneWidget,
      );
      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.bySemanticsLabel('Continue with Google'), findsOneWidget);
      expect(
        find.text('Private messages are end-to-end encrypted.'),
        findsOneWidget,
      );
      expect(find.text('Privacy Policy'), findsOneWidget);

      expect(find.text('D0'), findsNothing);
      final wordmark = tester.getRect(find.text('DZEROTH'));
      final headline = tester.getRect(heroHeadline());
      expect(wordmark.left, greaterThanOrEqualTo(24));
      expect(wordmark.bottom, lessThan(headline.top));
      // The actions are pinned to the bottom of the page.
      final last = tester.getRect(find.text('Privacy Policy'));
      expect(last.bottom, greaterThan(phone.height - 100));
    });

    testWidgets('tablet: one centred column with the feature chips', (
      tester,
    ) async {
      await pump(tester, size: tablet);
      expect(heroHeadline(), findsNothing);
      expect(panelHeadline(), findsOneWidget);
      final mark = tester.getRect(find.byType(AppBrandMark));
      expect(mark.size.width, AppWelcomeLayout.markWide);
      final create = tester.getRect(
        find.widgetWithText(AppPillButton, 'Create account'),
      );
      expect(create.width, AppAuthLayout.tabletFormWidth);
      expect(create.center.dx, closeTo(tablet.width / 2, 1));
      for (final (_, title, _) in AuthShowcase.items) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('Help'), findsOneWidget);
    });

    testWidgets('landscape tablet: the brand panel beside the actions', (
      tester,
    ) async {
      const landscape = Size(1024, 768);
      await pump(tester, size: landscape);
      expect(heroHeadline(), findsOneWidget);
      final create = tester.getRect(
        find.widgetWithText(AppPillButton, 'Create account'),
      );
      // The even split keeps the form panel wide enough.
      expect(create.left, greaterThanOrEqualTo(landscape.width / 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('desktop: the hero holds the mark, the panel the actions', (
      tester,
    ) async {
      await pump(tester, size: desktop);
      expect(heroHeadline(), findsOneWidget);
      expect(find.text('WELCOME TO DZEROTH'), findsOneWidget);
      expect(find.text('ZERO DISTANCE'), findsOneWidget);
      // The hero names the real features, encryption included.
      for (final (_, title, _) in AuthShowcase.items) {
        expect(find.text(title), findsOneWidget);
      }
      final mark = tester.getRect(find.byType(AppBrandMark));
      final panel = tester.getRect(panelHeadline());
      expect(mark.right, lessThan(panel.left));
      final create = tester.getRect(
        find.widgetWithText(AppPillButton, 'Create account'),
      );
      expect(create.left, greaterThan(desktop.width / 2));
      // Create account leads; Sign in follows.
      final signIn = tester.getRect(
        find.widgetWithText(AppPillButton, 'Sign in'),
      );
      expect(signIn.top, greaterThan(create.bottom));
    });
  });

  group('the same actions at every width', () {
    for (final size in [phone, tablet, desktop]) {
      final at = '${size.width.toInt()}';

      testWidgets('$at: Continue with Google signs in with Google', (
        tester,
      ) async {
        await pump(tester, size: size);
        await tapVisible(tester, find.bySemanticsLabel('Continue with Google'));
        verify(() => bloc.add(const AuthGoogleSignInRequested())).called(1);
      });

      testWidgets('$at: Continue with Apple signs in with Apple', (
        tester,
      ) async {
        await asMac(() async {
          await pump(tester, size: size);
          await tapVisible(
            tester,
            find.bySemanticsLabel('Continue with Apple'),
          );
          verify(() => bloc.add(const AuthAppleSignInRequested())).called(1);
        });
      });

      testWidgets('$at: Sign in opens sign-in', (tester) async {
        await pump(tester, size: size);
        await tapVisible(tester, find.text('Sign in'));
        expect(find.text('sign in stub'), findsOneWidget);
      });

      testWidgets('$at: Create account opens sign-up', (tester) async {
        await pump(tester, size: size);
        await tapVisible(tester, find.text('Create account'));
        expect(find.text('sign up stub'), findsOneWidget);
      });

      testWidgets('$at: Privacy Policy opens the policy page', (tester) async {
        await pump(tester, size: size);
        await tapVisible(tester, find.text('Privacy Policy').first);
        expect(launcher.launched, [privacyPolicyUrl]);
      });
    }

    testWidgets('Apple is not offered where sign-in does not offer it', (
      tester,
    ) async {
      await pump(tester, size: desktop);
      expect(find.bySemanticsLabel('Continue with Apple'), findsNothing);
    });

    testWidgets('while a request is in flight no action fires', (tester) async {
      await pump(tester, state: const AuthState(isSubmitting: true));
      await tapVisible(tester, find.bySemanticsLabel('Continue with Google'));
      for (final label in ['Create account', 'Sign in']) {
        await tapVisible(tester, find.text(label));
      }
      verifyNever(() => bloc.add(any()));
      expect(find.text('sign in stub'), findsNothing);
      expect(find.text('sign up stub'), findsNothing);
    });
  });

  group('the way back from the forms', () {
    testWidgets('phone: the back button returns to welcome', (tester) async {
      await pump(tester, realForms: true);
      await tapVisible(tester, find.text('Sign in'));
      expect(find.text('Good to see you again.'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('All sign-in options'));
      expect(heroHeadline(), findsOneWidget);
    });

    testWidgets('desktop: "All sign-in options" returns to welcome', (
      tester,
    ) async {
      await pump(tester, size: desktop, realForms: true);
      await tapVisible(tester, find.text('Create account'));
      await tapVisible(tester, find.text('All sign-in options'));
      expect(panelHeadline(), findsOneWidget);
    });
  });

  // Ruling 2 (lane D PR 4): after a SESSION_ENDED sign-out, and only then,
  // Welcome and the sign-in form say why.
  group('signed out because a device was removed', () {
    const removed = AuthState(
      status: AuthStatus.unauthenticated,
      lastSessionEnd: SessionEnd.sessionLost,
      signedOutByDeviceRemoval: true,
    );
    const lost = AuthState(
      status: AuthStatus.unauthenticated,
      lastSessionEnd: SessionEnd.sessionLost,
    );
    const copy =
        'You were signed out because a device was removed from your '
        'account. Sign in again to continue.';

    for (final (name, size) in [
      ('phone', phone),
      ('tablet', tablet),
      ('desktop', desktop),
    ]) {
      testWidgets('$name: Welcome shows the copy', (tester) async {
        await pump(tester, size: size, state: removed);
        expect(find.text(copy), findsOneWidget);
      });
    }

    testWidgets('the sign-in form shows it too', (tester) async {
      await pump(tester, state: removed, realForms: true);
      router.go(AppRouter.signInPath);
      await tester.pumpAndSettle();
      expect(find.text(copy), findsOneWidget);
    });

    testWidgets('the sign-up form does not', (tester) async {
      await pump(tester, state: removed, realForms: true);
      router.go(AppRouter.signUpPath);
      await tester.pumpAndSettle();
      expect(find.text(copy), findsNothing);
    });

    testWidgets('any other end shows nothing', (tester) async {
      await pump(tester, state: lost, realForms: true);
      expect(find.text(copy), findsNothing);
      router.go(AppRouter.signInPath);
      await tester.pumpAndSettle();
      expect(find.text(copy), findsNothing);
    });
  });

  // Audit P3-14: any other session that ended without the user asking (a
  // sign-in the server kept refusing, a revoked one) says so too.
  group('signed out without asking', () {
    const lost = AuthState(
      status: AuthStatus.unauthenticated,
      lastSessionEnd: SessionEnd.sessionLost,
    );
    const signedOut = AuthState(
      status: AuthStatus.unauthenticated,
      lastSessionEnd: SessionEnd.userSignedOut,
    );

    for (final (name, size) in [
      ('phone', phone),
      ('tablet', tablet),
      ('desktop', desktop),
    ]) {
      testWidgets('$name: Welcome shows the lost-session notice', (
        tester,
      ) async {
        await pump(tester, size: size, state: lost);
        expect(find.text(kSessionLostNotice), findsOneWidget);
      });
    }

    testWidgets('the sign-in form shows it, the sign-up form does not', (
      tester,
    ) async {
      await pump(tester, state: lost, realForms: true);
      router.go(AppRouter.signInPath);
      await tester.pumpAndSettle();
      expect(find.text(kSessionLostNotice), findsOneWidget);
      router.go(AppRouter.signUpPath);
      await tester.pumpAndSettle();
      expect(find.text(kSessionLostNotice), findsNothing);
    });

    testWidgets('a sign-out the user asked for shows nothing', (tester) async {
      await pump(tester, state: signedOut, realForms: true);
      expect(find.text(kSessionLostNotice), findsNothing);
      router.go(AppRouter.signInPath);
      await tester.pumpAndSettle();
      expect(find.text(kSessionLostNotice), findsNothing);
    });

    testWidgets('a device removal shows its own notice, not this one', (
      tester,
    ) async {
      await pump(
        tester,
        state: const AuthState(
          status: AuthStatus.unauthenticated,
          lastSessionEnd: SessionEnd.sessionLost,
          signedOutByDeviceRemoval: true,
        ),
      );
      expect(find.text(kSessionLostNotice), findsNothing);
      expect(find.text(SessionEndedException.userMessage), findsOneWidget);
    });
  });

  // Remover copy (controller ruling 2026-11-27, H1 option b): THIS device
  // removed another one and so signed itself out. Its notice is not the
  // removed device's.
  group('signed out after removing a device', () {
    const remover = AuthState(
      status: AuthStatus.unauthenticated,
      lastSessionEnd: SessionEnd.sessionLost,
      signedOutAfterOwnRemoval: true,
    );
    const copy =
        'You removed a device, so every device was signed out. Sign in again.';
    const removedCopy =
        'You were signed out because a device was removed from your '
        'account. Sign in again to continue.';

    test('the notice is the copy file\'s, and differs from the removed '
        'device\'s', () {
      expect(kSignedOutAfterOwnRemovalNotice, copy);
      expect(copy, isNot(SessionEndedException.userMessage));
    });

    for (final (name, size) in [
      ('phone', phone),
      ('tablet', tablet),
      ('desktop', desktop),
    ]) {
      testWidgets('$name: Welcome shows the remover notice only', (
        tester,
      ) async {
        await pump(tester, size: size, state: remover);
        expect(find.text(copy), findsOneWidget);
        expect(find.text(removedCopy), findsNothing);
      });
    }

    testWidgets('the sign-in form shows it too, the sign-up form does not', (
      tester,
    ) async {
      await pump(tester, state: remover, realForms: true);
      router.go(AppRouter.signInPath);
      await tester.pumpAndSettle();
      expect(find.text(copy), findsOneWidget);
      expect(find.text(removedCopy), findsNothing);
      router.go(AppRouter.signUpPath);
      await tester.pumpAndSettle();
      expect(find.text(copy), findsNothing);
    });
  });

  testWidgets('phone: nothing overflows at text scale 2.0', (tester) async {
    await asMac(() async {
      await pump(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      // The page scrolls to its last action.
      await tapVisible(tester, find.text('Sign in'));
      expect(find.text('sign in stub'), findsOneWidget);
    });
  });

  group('screenshots', () {
    for (final brightness in Brightness.values) {
      for (final (name, size) in [
        ('phone', phone),
        ('tablet', tablet),
        ('desktop', desktop),
      ]) {
        testWidgets(
          '${name}_${brightness.name}',
          (tester) => asMac(() async {
            await pump(tester, size: size, brightness: brightness);
            final boundary =
                _captureKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'build/artifacts/welcome/${name}_${brightness.name}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }),
        );
      }
    }
  }, skip: !_screenshots);
}
