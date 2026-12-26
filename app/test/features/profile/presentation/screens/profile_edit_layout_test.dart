import '../../../../support/helpers/dz_finders.dart';

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/profile/domain/profile_edit_feature_flag.dart';
import 'package:dzeroth/features/profile/presentation/change_handle_screen.dart';
import 'package:dzeroth/features/profile/presentation/edit_profile_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements IdentityRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

identity.Profile _profile() => identity.Profile(
  userId: 'me',
  handle: 'kaif',
  displayName: 'Kaif',
  bio: 'hello there',
);

/// Layout and state coverage of the restyled Edit profile and Change handle
/// (UI slice profile + onboarding). What they DO is owned by
/// profile_edit_screens_test.dart; the Save-disabled and validation cases are
/// repeated here against the new header so a layout change cannot loosen them.
void main() {
  setUpAll(() {
    registerFallbackValue(const OnboardingRefreshRequested());
  });

  late _MockRepo repo;
  late _MockOnboarding onboarding;

  setUp(() {
    repo = _MockRepo();
    onboarding = _MockOnboarding();
    when(() => onboarding.add(any())).thenReturn(null);
  });

  Future<void> open(
    WidgetTester tester,
    String path, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    identity.Profile? profile,
    bool withProfile = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: withProfile ? (profile ?? _profile()) : null,
        enabledFeatures: const {kFeatureProfileSnapshot},
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('settings')),
        ),
        GoRoute(
          path: '/settings/profile',
          builder: (context, state) => const EditProfileScreen(),
        ),
        GoRoute(
          path: '/settings/handle',
          builder: (context, state) => const ChangeHandleScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<IdentityRepository>.value(value: repo),
          RepositoryProvider<UnexpectedErrorReporter>.value(
            value: (error, _) {},
          ),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildAppTheme(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    unawaited(router.push(path));
    await tester.pumpAndSettle();
  }

  AppPillButton gradient(WidgetTester tester) =>
      tester.widget(find.widgetWithText(AppPillButton, 'Save'));

  IconButton close(WidgetTester tester) => tester.widget(
    find.ancestor(
      of: find.byTooltip('Close'),
      matching: find.byType(IconButton),
    ),
  );

  void stubUpdate(Future<identity.Profile> Function() answer) {
    when(
      () => repo.updateProfile(
        idempotencyKey: any(named: 'idempotencyKey'),
        displayName: any(named: 'displayName'),
        bio: any(named: 'bio'),
      ),
    ).thenAnswer((_) => answer());
  }

  void stubCheck(bool available) {
    when(() => repo.checkHandleAvailability(any())).thenAnswer(
      (_) async =>
          identity.CheckHandleAvailabilityResponse(available: available),
    );
  }

  group('Edit profile', () {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      for (final brightness in Brightness.values) {
        for (final textScale in const [1.0, 2.0]) {
          testWidgets(
            '${size.width.toInt()}x${size.height.toInt()} ${brightness.name} '
            'text x$textScale: no overflow, header, fields',
            (tester) async {
              await open(
                tester,
                '/settings/profile',
                size: size,
                brightness: brightness,
                textScale: textScale,
                profile: identity.Profile(
                  userId: 'me',
                  handle: 'kaif',
                  displayName: 'A long display name for the layout',
                  bio: 'A long bio ' * 12,
                ),
              );
              expect(tester.takeException(), isNull);
              expect(find.text('Edit profile'), findsOneWidget);
              expect(find.byTooltip('Close'), findsOneWidget);
              expect(find.text('Save'), findsOneWidget);
              expect(find.text('Display name'), findsOneWidget);
              expect(find.text('Bio'), findsOneWidget);
            },
          );
        }
      }
    }

    testWidgets('wide: the fields stay in a column of 640', (tester) async {
      await open(tester, '/settings/profile', size: const Size(1440, 900));
      final column = tester.getRect(find.byType(ListView));
      expect(column.width, 640);
      expect(column.center.dx, 720);
    });

    testWidgets(
      'unchanged form: Save is off and Close leaves without writing',
      (tester) async {
        await open(tester, '/settings/profile');
        expect(gradient(tester).onPressed, isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('settings'), findsOneWidget);
        verifyNever(
          () =>
              repo.updateProfile(idempotencyKey: any(named: 'idempotencyKey')),
        );
      },
    );

    testWidgets('a changed name enables Save; Close then asks to discard', (
      tester,
    ) async {
      await open(tester, '/settings/profile');
      await tester.enterText(find.widgetWithText(TextField, 'Kaif'), 'Kaif S');
      await tester.pump();
      expect(gradient(tester).onPressed, isNotNull);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Edit profile'), findsOneWidget);
    });

    testWidgets('error text and disabled Save are unchanged: empty and '
        '51-character names, 161-character bio', (tester) async {
      await open(tester, '/settings/profile');

      await tester.enterText(find.widgetWithText(TextField, 'Kaif'), '  ');
      await tester.pump();
      expect(find.text('Your name cannot be empty.'), findsOneWidget);
      expect(gradient(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField).first, 'a' * 51);
      await tester.pump();
      expect(find.text('At most 50 characters.'), findsOneWidget);
      expect(find.text('51 / 50'), findsOneWidget);
      expect(gradient(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField).first, 'Kaif');
      await tester.enterText(
        find.byKey(const ValueKey('field-Bio')),
        'b' * 161,
      );
      await tester.pump();
      expect(find.text('At most 160 characters.'), findsOneWidget);
      expect(gradient(tester).onPressed, isNull);
    });

    testWidgets('saving: Save busy and announced, Close and fields off', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final done = Completer<identity.Profile>();
      stubUpdate(() => done.future);
      await open(tester, '/settings/profile');
      await tester.enterText(find.widgetWithText(TextField, 'Kaif'), 'Kaif S');
      await tester.pump();
      await tester.tap(find.byType(AppPillButton));
      await tester.pump();

      expect(gradient(tester).busy, isTrue);
      expect(gradient(tester).onPressed, isNull);
      expect(close(tester).onPressed, isNull);
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .map((f) => f.enabled),
        everyElement(isFalse),
      );
      expect(find.bySemanticsLabel('Saving'), findsOneWidget);
      expect(tester.takeException(), isNull);

      done.complete(_profile());
      await tester.pumpAndSettle();
      expect(find.text('settings'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('error: a snackbar explains and Save is back', (tester) async {
      stubUpdate(() async => throw const NetworkException('offline'));
      await open(tester, '/settings/profile');
      await tester.enterText(find.widgetWithText(TextField, 'Kaif'), 'Kaif S');
      await tester.pump();
      await tester.tap(find.byType(AppPillButton));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(gradient(tester).onPressed, isNotNull);
      expect(gradient(tester).busy, isFalse);
      expect(close(tester).onPressed, isNotNull);
      expect(find.text('Kaif S'), findsOneWidget);
    });

    testWidgets('no profile: the friendly unavailable state', (tester) async {
      await open(tester, '/settings/profile', withProfile: false);
      expect(
        find.text("Your profile isn't available right now."),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('semantics: Close and Save are buttons, the title a header, '
        'the avatar a labelled image', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, '/settings/profile');
      expect(
        tester.getSemantics(find.byTooltip('Close')),
        isSemantics(tooltip: 'Close', isButton: true, isEnabled: true),
      );
      expect(
        tester.getSemantics(find.widgetWithText(AppPillButton, 'Save')),
        isSemantics(label: 'Save', isButton: true, isEnabled: false),
      );
      expect(
        tester.getSemantics(find.text('Edit profile')),
        isSemantics(label: 'Edit profile', isHeader: true),
      );
      expect(find.bySemanticsLabel('Profile photo'), findsOneWidget);
      handle.dispose();
    });
  });

  group('Change handle', () {
    Finder pill(String label) => find.widgetWithText(AppPillButton, label);
    // "Change to @new_one" once it can be, "Change handle" till then.
    Finder change() => find.byWidgetPredicate(
      (w) => w is AppPillButton && w.label.startsWith('Change '),
    );
    AppPillButton action(WidgetTester tester) => tester.widget(change().first);
    IconButton back(WidgetTester tester) => tester.widget(
      find.ancestor(
        of: find.byTooltip('Back'),
        matching: find.byType(IconButton),
      ),
    );

    testWidgets('idle: the format hint, the rules under the field, the action '
        'pinned and off', (tester) async {
      await open(tester, '/settings/handle');
      expect(find.text('3–15 letters, numbers or underscores'), findsOneWidget);
      expect(find.text('0 / 15'), findsOneWidget);
      expect(find.text('@kaif'), findsOneWidget);
      final field = tester.getTopLeft(find.byType(TextField)).dy;
      for (final rule in [
        'You can change it again in 7 days',
        '@kaif is kept for you for 14 days',
        'Links to your old handle stop working',
      ]) {
        expect(tester.getTopLeft(find.text(rule)).dy, greaterThan(field));
      }
      expect(tester.getBottomRight(change()), const Offset(374, 830));
      expect(tester.getSize(change()), const Size(358, 52));
      expect(action(tester).onPressed, isNull);
    });

    testWidgets('the old and the new handle side by side', (tester) async {
      final handle = tester.ensureSemantics();
      stubCheck(true);
      await open(tester, '/settings/handle');
      await tester.enterText(find.byType(TextField), 'new_one');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('@kaif')).style?.decoration,
        TextDecoration.lineThrough,
      );
      expect(find.text('@new_one'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Kaif, @kaif becomes @new_one'),
        findsOneWidget,
      );
      expect(find.text('Change to @new_one'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('too short is rejected locally '
        'with the format message and no request', (tester) async {
      await open(tester, '/settings/handle');
      await tester.enterText(find.byType(TextField), 'ab');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('3–15 letters, numbers or underscores'), findsOneWidget);
      expect(action(tester).onPressed, isNull);
      verifyNever(() => repo.checkHandleAvailability(any()));
    });

    testWidgets('available enables the action; taken explains and keeps it '
        'off', (tester) async {
      final handle = tester.ensureSemantics();
      stubCheck(true);
      await open(tester, '/settings/handle');
      await tester.enterText(find.byType(TextField), 'new_one');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Handle is available'), findsOneWidget);
      expect(find.text('Handle is available'), findsOneWidget);
      expect(findDz(DzIcons.check), findsOneWidget);
      expect(action(tester).onPressed, isNotNull);

      stubCheck(false);
      await tester.enterText(find.byType(TextField), 'taken_one');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text(kHandleTakenMessage), findsOneWidget);
      expect(action(tester).onPressed, isNull);
      handle.dispose();
    });

    testWidgets('saving: the action is busy and announced, Back and the '
        'field are off', (tester) async {
      final handle = tester.ensureSemantics();
      stubCheck(true);
      final done = Completer<identity.Profile>();
      when(
        () => repo.changeHandle(
          idempotencyKey: any(named: 'idempotencyKey'),
          newHandle: any(named: 'newHandle'),
        ),
      ).thenAnswer((_) => done.future);
      await open(tester, '/settings/handle');
      await tester.enterText(find.byType(TextField), 'new_one');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(change());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Change handle'));
      // Let the confirmation close; the spinner never settles, so frames
      // are pumped by hand instead of pumpAndSettle.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(action(tester).busy, isTrue);
      expect(back(tester).onPressed, isNull);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.bySemanticsLabel('Saving'), findsOneWidget);

      done.complete(
        identity.Profile(userId: 'me', handle: 'new_one', displayName: 'Kaif'),
      );
      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('error: a snackbar explains and the action is back', (
      tester,
    ) async {
      stubCheck(true);
      when(
        () => repo.changeHandle(
          idempotencyKey: any(named: 'idempotencyKey'),
          newHandle: any(named: 'newHandle'),
        ),
      ).thenAnswer((_) async => throw const NetworkException('offline'));
      await open(tester, '/settings/handle');
      await tester.enterText(find.byType(TextField), 'new_one');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(change());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Change handle'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(action(tester).busy, isFalse);
      expect(back(tester).onPressed, isNotNull);
    });

    testWidgets('Cancel and Back leave; no profile shows the unavailable '
        'state', (tester) async {
      // Beside the action from 600 dp; phones have Back.
      await open(tester, '/settings/handle', size: const Size(744, 900));
      await tester.tap(pill('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('settings'), findsOneWidget);

      await open(tester, '/settings/handle');
      expect(pill('Cancel'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('settings'), findsOneWidget);

      await open(tester, '/settings/handle', withProfile: false);
      expect(
        find.text("Your profile isn't available right now."),
        findsOneWidget,
      );
    });
  });
}
