import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/moderation/presentation/account_status_screen.dart'
    show kAccountStatusSubtitle, kAccountStatusTitle;

import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/widgets/settings_choice_row.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_phone_style.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

const _accountStatus = '$kAccountStatusTitle ($kAccountStatusSubtitle)';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MemoryThemeStore implements ThemeModeStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

class _FakeUrlLauncherPlatform extends UrlLauncherPlatform {
  String? lastUrl;
  int launchCount = 0;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    lastUrl = url;
    launchCount++;
    return true;
  }
}

/// The visible rows (title, and the email in parentheses) of every flag
/// combination, captured from origin/main before the restyle (the old
/// `ListTile` screen). The phone list must show exactly the same rows; their
/// order is the new group order ([_phoneOrder]), the set is unchanged but for
/// the Settings cleanup: Blocked accounts and Muted accounts are one row
/// ([_merged]).
const _beforeRows = <(Set<String>, bool, List<String>)>[
  (
    <String>{},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (<String>{}, false, ['Community rules', 'Privacy Policy', 'Sign out']),
  (
    {'profile_snapshot'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Edit profile',
      'Change handle',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (
    {'profile_snapshot'},
    false,
    [
      'Edit profile',
      'Change handle',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (
    {'graph'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Blocked accounts',
      'Muted accounts',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (
    {'graph'},
    false,
    [
      'Blocked accounts',
      'Muted accounts',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (
    {'graph', 'profile_snapshot'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Edit profile',
      'Change handle',
      'Blocked accounts',
      'Muted accounts',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (
    {'graph', 'profile_snapshot'},
    false,
    [
      'Edit profile',
      'Change handle',
      'Blocked accounts',
      'Muted accounts',
      'Community rules',
      'Privacy Policy',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle'},
    false,
    [
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle', 'profile_snapshot'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Edit profile',
      'Change handle',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle', 'profile_snapshot'},
    false,
    [
      'Edit profile',
      'Change handle',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle', 'graph'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Blocked accounts',
      'Muted accounts',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle', 'graph'},
    false,
    [
      'Blocked accounts',
      'Muted accounts',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle', 'graph', 'profile_snapshot'},
    true,
    [
      'Email (maya.lindqvist@example.com)',
      'Edit profile',
      'Change handle',
      'Blocked accounts',
      'Muted accounts',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
  (
    {'account_lifecycle', 'graph', 'profile_snapshot'},
    false,
    [
      'Edit profile',
      'Change handle',
      'Blocked accounts',
      'Muted accounts',
      'Download my data',
      'Community rules',
      'Privacy Policy',
      'Delete account',
      'Sign out',
    ],
  ),
];

/// The one row that replaced Blocked accounts and Muted accounts; its page
/// has a Blocked and a Muted tab.
const _merged = 'Blocked & Muted Accounts';

const _email = 'maya.lindqvist@example.com';
const _maskedEmail = 'm•••••t@example.com';

/// The phone list's row order now: Your account, Privacy & safety, App,
/// Data, followed by the logout button.
const _phoneOrder = <String>[
  'Edit profile',
  'Change handle',
  'Email ($_email)',
  _merged,
  'Download my data',
  'Delete account',
  'Community rules',
  _accountStatus,
  'Privacy Policy',
  'Sign out',
];

/// [before] (an origin/main row list) in the phone list's new order.
List<String> _regrouped(List<String> origin) {
  // Blocked accounts and Muted accounts are now one row.
  final before = [
    for (final row in origin)
      if (row == 'Blocked accounts')
        _merged
      else if (row != 'Muted accounts')
        row,
    // New since origin/main: every signed-in account has Account status.
    _accountStatus,
  ];
  final out = [
    for (final row in _phoneOrder)
      if (before.contains(row)) row,
  ];
  // All existing entries remain reachable, with masked account data and a
  // separate button for ending the session.
  expect(out.length, before.length);
  return [
    for (final row in out)
      if (row == 'Email ($_email)')
        'Email ($_maskedEmail)'
      else if (row != 'Sign out')
        row,
  ];
}

void main() {
  setUpAll(() {
    registerFallbackValue(const AuthSignOutRequested());
  });

  late MockAuthBloc authBloc;
  late MockOnboardingBloc onboardingBloc;
  late _FakeUrlLauncherPlatform launcher;

  setUp(() {
    authBloc = MockAuthBloc();
    when(() => authBloc.add(any())).thenReturn(null);
    onboardingBloc = MockOnboardingBloc();
    launcher = _FakeUrlLauncherPlatform();
    UrlLauncherPlatform.instance = launcher;
  });

  Future<GoRouter> open(
    WidgetTester tester, {
    Set<String> flags = const {},
    String? email = _email,
    identity.Profile? profile,
    Brightness brightness = Brightness.dark,
    Size size = const Size(390, 1500),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PackageInfo.setMockInitialValues(
      appName: 'dzeroth',
      packageName: 'com.dzeroth',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: AuthState(
        status: AuthStatus.authenticated,
        user: email == null
            ? null
            : AppUser(
                uid: 'uid-1',
                email: email,
                emailVerified: true,
                isPasswordProvider: true,
              ),
      ),
    );
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(enabledFeatures: flags, profile: profile),
    );
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SettingsScreen()),
        GoRoute(
          path: AppRouter.homePath,
          builder: (_, _) => const Scaffold(body: Text('Home page')),
        ),
        for (final path in [
          AppRouter.editProfilePath,
          AppRouter.changeHandlePath,
          AppRouter.blockedAccountsPath,
          AppRouter.mutedAccountsPath,
          AppRouter.exportDataPath,
          AppRouter.deleteAccountPath,
        ])
          GoRoute(path: path, builder: (_, _) => Text('opened $path')),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<ThemeModeCubit>(
            create: (_) => ThemeModeCubit(_MemoryThemeStore()),
          ),
          BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
        ],
        child: MaterialApp.router(
          theme: buildAppTheme(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  /// The existing account and privacy rows covered by the parity table.
  List<String> rows(WidgetTester tester) => [
    for (final row in tester.widgetList<SettingsRow>(find.byType(SettingsRow)))
      if (row.title != 'Help & feedback')
        [row.title, if (row.subtitle != null) '(${row.subtitle})'].join(' '),
  ];

  // Phone card labels render in uppercase.
  const groupTitles = [
    'Your account',
    'Privacy & safety',
    'Preferences',
    'Data',
    'About & support',
  ];

  group('rows per flag combination (same as origin/main)', () {
    for (final (flags, withEmail, expected) in _beforeRows) {
      final name = '${flags.toList()..sort()} email=$withEmail';
      testWidgets(name, (tester) async {
        await open(tester, flags: flags, email: withEmail ? _email : null);

        expect(rows(tester), _regrouped(expected));
        expect(find.widgetWithText(AppPillButton, 'Sign out'), findsOneWidget);
        // A group header shows only with at least one row in its card.
        final headers = [
          for (final t in groupTitles)
            if (find.text(t.toUpperCase()).evaluate().isNotEmpty) t,
        ];
        expect(
          headers.length,
          tester.widgetList(find.byType(SettingsGroup)).length,
        );
      });
    }
  });

  testWidgets(
    'everything gated off: only Preferences and About & support cards show',
    (tester) async {
      await open(tester, email: null);

      for (final shown in ['PREFERENCES', 'ABOUT & SUPPORT']) {
        expect(find.text(shown), findsOneWidget);
      }
      for (final hidden in [
        'YOUR ACCOUNT',
        'PRIVACY & SAFETY',
        'POSTING & CONTENT',
        'DATA',
        'SESSION',
      ]) {
        expect(find.text(hidden), findsNothing);
      }
      expect(find.byType(SettingsGroup), findsNWidgets(2));
    },
  );

  testWidgets('everything on: the five cards, in order, with their rows', (
    tester,
  ) async {
    await open(
      tester,
      flags: {'profile_snapshot', 'graph', 'account_lifecycle'},
    );

    final tops = [
      for (final t in groupTitles)
        tester.getTopLeft(find.text(t.toUpperCase())).dy,
    ];
    expect([...tops]..sort(), tops);
    expect(find.byType(SettingsGroup), findsNWidgets(5));
  });

  testWidgets('phone follows the reference card, header, and footer styling', (
    tester,
  ) async {
    await open(
      tester,
      flags: {'profile_snapshot', 'graph'},
      brightness: Brightness.light,
      size: const Size(390, 844),
    );

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.toolbarHeight, 77);
    expect(
      appBar.shape,
      const Border(bottom: BorderSide(color: Color(0xffe6eaee))),
    );
    final title = find.text('Settings');
    expect(tester.getTopLeft(title).dx, 58);
    expect(tester.widget<Text>(title).style?.fontFamily, AppFonts.heading);

    final account = find.byWidgetPredicate(
      (widget) => widget is SettingsGroup && widget.title == 'Your account',
    );
    final card = find.descendant(
      of: account,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).borderRadius ==
                const BorderRadius.all(Radius.circular(22)),
      ),
    );
    expect(tester.getRect(card), const Rect.fromLTWH(16, 124, 358, 224));
    expect(
      (tester.widget<DecoratedBox>(card).decoration as BoxDecoration).color,
      Colors.white,
    );
    expect(
      tester.getRect(
        find.descendant(
          of: account,
          matching: find.byType(SettingsPhoneIconTile).first,
        ),
      ),
      const Rect.fromLTWH(30, 144, 40, 40),
    );

    final logout = find.widgetWithText(AppPillButton, 'Sign out');
    await tester.scrollUntilVisible(logout, 200);
    await tester.pumpAndSettle();
    final button = tester.widget<AppPillButton>(logout);
    expect(tester.getSize(logout), const Size(358, 52));
    expect(button.variant, AppButtonVariant.dangerText);
    expect(find.text('dzeroth · version 1.2.3'), findsOneWidget);
  });

  group('taps do what they did before', () {
    final navigation = {
      'Edit profile': AppRouter.editProfilePath,
      'Change handle': AppRouter.changeHandlePath,
      // The merged row opens Blocked; its page's Muted tab replaces it with
      // /settings/muted (settings_tablet_test.dart, real pages).
      _merged: AppRouter.blockedAccountsPath,
      'Download my data': AppRouter.exportDataPath,
      'Delete account': AppRouter.deleteAccountPath,
    };
    for (final entry in navigation.entries) {
      testWidgets('${entry.key} opens ${entry.value}', (tester) async {
        await open(
          tester,
          flags: {'profile_snapshot', 'graph', 'account_lifecycle'},
        );

        await tester.ensureVisible(find.text(entry.key));
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();

        expect(find.text('opened ${entry.value}'), findsOneWidget);
      });
    }

    testWidgets('Sign out dispatches AuthSignOutRequested', (tester) async {
      await open(tester);

      await tester.tap(find.text('Sign out'));
      await tester.pump();

      verify(() => authBloc.add(const AuthSignOutRequested(uid: 'uid-1')))
          .called(1);
    });

    testWidgets('the phone Back chevron pops a pushed Settings page', (
      tester,
    ) async {
      final router = await open(tester);
      router.go(AppRouter.homePath);
      await tester.pumpAndSettle();
      router.push<void>('/');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Home page'), findsOneWidget);
    });

    testWidgets(
      'the phone Back chevron goes to Home when Settings cannot pop',
      (tester) async {
        await open(tester, profile: identity.Profile(handle: 'maya'));

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        expect(find.text('Home page'), findsOneWidget);
      },
    );

    testWidgets('Privacy Policy still goes through the launcher', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.text('Privacy Policy'));
      await tester.pump();

      expect(launcher.launchCount, 1);
      expect(launcher.lastUrl, contains('privacy'));
      expect(
        find.byIcon(Icons.open_in_new),
        findsNWidgets(2),
      ); // Privacy Policy and Community rules
    });

    testWidgets('Help & feedback opens the existing help page', (tester) async {
      await open(tester);
      await tester.tap(find.text('Help & feedback'));
      await tester.pump();

      expect(launcher.launchCount, 1);
      expect(launcher.lastUrl, endsWith('/help.html'));
    });

    testWidgets('Appearance offers System, Light and Dark and applies the '
        'pick at once', (tester) async {
      await open(tester, brightness: Brightness.light);
      final row = find.byType(SettingsChoiceRow<ThemeMode>);
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('Appearance')),
        findsOneWidget,
      );
      Finder pill(String label) => find.descendant(
        of: row,
        matching: find.widgetWithText(AppFilterPill, label),
      );
      bool selected(String label) =>
          tester.widget<AppFilterPill>(pill(label)).selected;
      ThemeMode mode() => tester.element(row).read<ThemeModeCubit>().state;

      expect(selected('System'), isTrue);

      await tester.ensureVisible(pill('Dark'));
      await tester.pumpAndSettle();
      await tester.tap(pill('Dark'));
      await tester.pumpAndSettle();
      expect(mode(), ThemeMode.dark);
      expect(selected('Dark'), isTrue);
      expect(selected('System'), isFalse);

      await tester.tap(pill('Light'));
      await tester.pumpAndSettle();
      expect(mode(), ThemeMode.light);
      expect(selected('Light'), isTrue);

      await tester.tap(pill('System'));
      await tester.pumpAndSettle();
      expect(mode(), ThemeMode.system);
      expect(selected('System'), isTrue);
      // No dark mode switch is left beside the choice.
      expect(find.text('Dark mode'), findsNothing);
    });

    testWidgets('the Email row is not tappable and not a button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      expect(
        find.ancestor(of: find.text('Email'), matching: find.byType(InkWell)),
        findsNothing,
      );
      expect(
        tester.getSemantics(find.text('Email')),
        matchesSemantics(label: 'Email\n$_maskedEmail'),
      );
      expect(find.text(_email), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('the destructive row uses the error color, its icon pearl on '
      'the error tile', (tester) async {
    await open(tester, flags: {'account_lifecycle'});

    final error = Theme.of(tester.element(find.text('Settings')))
        .colorScheme
        .error;
    Color? colorOf(String label) =>
        tester.widget<Text>(find.text(label)).style?.color;
    expect(colorOf('Delete account'), error);
    final logout = tester.widget<AppPillButton>(
      find.widgetWithText(AppPillButton, 'Sign out'),
    );
    expect(logout.variant, AppButtonVariant.dangerText);
    expect(colorOf('Sign out'), error);
    final icon = tester.widget<DzIcon>(
      find.descendant(
        of: find.widgetWithText(InkWell, 'Delete account'),
        matching: find.byWidgetPredicate(
          (widget) => widget is DzIcon && widget.data == DzIcons.trash,
        ),
      ),
    );
    // The Settings cleanup: the trash glyph is pearl on the error tile.
    expect(icon.color, AppPalette.pearl);
    final tile = tester.widget<Container>(
      find
          .ancestor(of: find.byWidget(icon), matching: find.byType(Container))
          .first,
    );
    expect(
      (tile.decoration as BoxDecoration?)?.color,
      Theme.of(tester.element(find.text('Settings')))
          .colorScheme
          .errorContainer,
    );
    // Others keep their own ink.
    expect(colorOf('Privacy Policy'), isNot(error));
  });

  group('semantics', () {
    testWidgets('group titles are headers; each row is one button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        flags: {'profile_snapshot', 'graph', 'account_lifecycle'},
      );

      for (final title in groupTitles) {
        expect(
          tester.getSemantics(find.text(title.toUpperCase())),
          // The uppercase label is visual; the header reads the title.
          matchesSemantics(label: title, isHeader: true),
        );
      }
      for (final label in [
        'Edit profile',
        'Change handle',
        _merged,
        'Download my data',
        'Community rules',
        'Privacy Policy',
        'Delete account',
        'Help & feedback',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
        expect(
          tester.getSemantics(find.text(label)),
          matchesSemantics(
            label: label,
            isButton: true,
            hasEnabledState: false,
            hasTapAction: true,
          ),
          reason: label,
        );
      }
      handle.dispose();
    });
  });

  group('responsive matrix (W1-9)', () {
    for (final brightness in Brightness.values) {
      for (final width in const [360.0, 600.0, 1200.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          testWidgets(
            '${brightness.name} ${width.toInt()}dp x$scale: no overflow, '
            'column <= 600dp',
            (tester) async {
              await open(
                tester,
                flags: {'profile_snapshot', 'graph', 'account_lifecycle'},
                brightness: brightness,
                size: Size(width, 1600),
                textScale: scale,
              );

              expect(tester.takeException(), isNull);
              expect(
                tester.getSize(find.byType(ListView)).width,
                lessThanOrEqualTo(AppBreakpoints.mobile),
              );
            },
          );
        }
      }
    }
  });

  group('themes and widths', () {
    for (final brightness in Brightness.values) {
      for (final size in const [Size(390, 844), Size(1440, 900)]) {
        testWidgets(
          '${brightness.name} at ${size.width.toInt()}: renders, column '
          'capped on wide screens',
          (tester) async {
            await open(
              tester,
              flags: {'profile_snapshot', 'graph', 'account_lifecycle'},
              brightness: brightness,
              size: size,
            );

            expect(tester.takeException(), isNull);
            final width = tester.getSize(find.byType(ListView)).width;
            expect(
              width,
              size.width >= AppBreakpoints.mobile
                  ? AppBreakpoints.mobile
                  : size.width,
            );
            // Every row is at least the 48 dp target tall.
            for (final row in tester.widgetList(find.byType(SettingsRow))) {
              final height = tester.getSize(find.byWidget(row)).height;
              expect(height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
            }
          },
        );
      }
    }

    for (final brightness in Brightness.values) {
      testWidgets(
        '${brightness.name}: a long email at 2.0 text scale and 320 dp does '
        'not overflow',
        (tester) async {
          await open(
            tester,
            flags: {'profile_snapshot', 'graph', 'account_lifecycle'},
            email:
                'a.very.long.address.that.keeps.going.and.going.and.going@'
                'subdomain.example-company-name.example.com',
            brightness: brightness,
            size: const Size(320, 640),
            textScale: 2,
          );

          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
