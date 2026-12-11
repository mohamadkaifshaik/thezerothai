// Opt-in screenshots of the entry screens (splash, welcome, sign-in, sign-up)
// at phone, tablet and desktop sizes, light and dark, LTR and RTL, with the
// real brand fonts. Skipped in normal runs:
//
//   flutter test test/features/auth/presentation/entry_screens_screenshots_test.dart \
//     --dart-define=ENTRY_SCREENSHOTS=true \
//     --dart-define=ENTRY_SCREENSHOTS_DIR=/tmp/entry-screens
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/splash_screen.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/sign_in_screen.dart';
import 'package:dzeroth/features/auth/presentation/sign_up_screen.dart';
import 'package:dzeroth/features/auth/presentation/welcome_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

const _enabled = bool.fromEnvironment('ENTRY_SCREENSHOTS');
const _dir = String.fromEnvironment(
  'ENTRY_SCREENSHOTS_DIR',
  defaultValue: '/tmp/entry-screens',
);
final _captureKey = GlobalKey();

void main() {
  const sizes = {
    'phone': Size(390, 844),
    'tablet-portrait': Size(768, 1024),
    'tablet-landscape': Size(1024, 768),
    'desktop': Size(1440, 900),
  };

  setUpAll(() async {
    registerFallbackValue(const AuthGoogleSignInRequested());
    if (!_enabled) return;
    for (final (family, file) in [
      ('Inter', 'Inter'),
      ('PlusJakartaSans', 'PlusJakartaSans'),
    ]) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
    var sdk = File(Platform.resolvedExecutable).parent;
    const icons = 'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
    while (!File('${sdk.path}/$icons').existsSync()) {
      sdk = sdk.parent;
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '${sdk.path}/$icons',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
    Directory(_dir).createSync(recursive: true);
  });

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required Size size,
    required String location,
    Brightness brightness = Brightness.light,
    TextDirection direction = TextDirection.ltr,
    AuthState state = const AuthState(),
    Stream<AuthState>? states,
    Future<void> Function()? interact,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bloc = _MockAuthBloc();
    when(() => bloc.add(any())).thenReturn(null);
    whenListen(
      bloc,
      states ?? const Stream<AuthState>.empty(),
      initialState: state,
    );
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SplashScreen()),
        GoRoute(
          path: AppRouter.welcomePath,
          builder: (_, _) => const WelcomeScreen(),
        ),
        GoRoute(
          path: AppRouter.signInPath,
          builder: (_, _) => const SignInScreen(),
        ),
        GoRoute(
          path: AppRouter.signUpPath,
          builder: (_, _) => const SignUpScreen(),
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
            builder: (context, child) => Directionality(
              textDirection: direction,
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: true),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await interact?.call();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final boundary =
          _captureKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  group('entry screen screenshots', skip: !_enabled, () {
    for (final MapEntry(key: label, value: size) in sizes.entries) {
      testWidgets('$label splash', (tester) async {
        await shoot(tester, '$label-splash', size: size, location: '/');
      });
      for (final brightness in Brightness.values) {
        testWidgets('$label ${brightness.name} welcome', (tester) async {
          await shoot(
            tester,
            '$label-${brightness.name}-welcome',
            size: size,
            location: AppRouter.welcomePath,
            brightness: brightness,
          );
        });
      }
      testWidgets('$label sign-in with an error', (tester) async {
        await shoot(
          tester,
          '$label-sign-in-error',
          size: size,
          location: AppRouter.signInPath,
          states: Stream.value(
            const AuthState(failure: AuthFailure.invalidCredentials()),
          ),
        );
      });
      testWidgets('$label sign-up typing', (tester) async {
        await shoot(
          tester,
          '$label-sign-up',
          size: size,
          location: AppRouter.signUpPath,
          interact: () async {
            final fields = find.byType(TextFormField);
            await tester.enterText(fields.at(0), 'asha@example.com');
            await tester.enterText(fields.at(1), 'plans4you!');
            FocusManager.instance.primaryFocus?.unfocus();
          },
        );
      });
    }
    testWidgets('desktop RTL sign-in', (tester) async {
      await shoot(
        tester,
        'desktop-rtl-sign-in',
        size: sizes['desktop']!,
        location: AppRouter.signInPath,
        direction: TextDirection.rtl,
      );
    });
    testWidgets('phone RTL welcome', (tester) async {
      await shoot(
        tester,
        'phone-rtl-welcome',
        size: sizes['phone']!,
        location: AppRouter.welcomePath,
        direction: TextDirection.rtl,
      );
    });
    testWidgets('desktop dark sign-up', (tester) async {
      await shoot(
        tester,
        'desktop-dark-sign-up',
        size: sizes['desktop']!,
        location: AppRouter.signUpPath,
        brightness: Brightness.dark,
      );
    });
  });

  // Keeps the file a valid test suite when screenshots are off.
  test('screenshots are opt-in', () => expect(kReleaseMode, isFalse));
}
