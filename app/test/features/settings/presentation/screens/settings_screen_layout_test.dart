import '../../../../support/helpers/form_column.dart';
import '../../../../support/helpers/dz_finders.dart';

import 'dart:math' as math;

import 'package:bloc_test/bloc_test.dart';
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

import 'package:dzeroth/features/settings/domain/settings_categories.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/widgets/settings_choice_row.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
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
/// `ListTile` screen). The category pages must show exactly the same rows;
/// their order is the new one ([_pagesOrder]), the set is unchanged but for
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
const _merged = 'Blocked and muted accounts';

const _email = 'maya.lindqvist@example.com';
const _maskedEmail = 'm•••••t@example.com';

/// The rows of the categories, in order: Your account, Privacy and safety,
/// About and support. Sign out is a button of the home.
const _pagesOrder = <String>[
  'Edit profile',
  'Change handle',
  'Email ($_email)',
  'Download my data',
  'Delete account',
  _merged,
  _accountStatus,
  'Community rules',
  'Privacy Policy',
  'Sign out',
];

/// [before] (an origin/main row list) in the order of the category pages.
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
    for (final row in _pagesOrder)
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
    String location = '/',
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
      initialLocation: location,
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SettingsScreen()),
        GoRoute(
          path: AppRouter.settingsPath,
          builder: (_, state) =>
              SettingsScreen(categoryId: state.uri.queryParameters['c']),
        ),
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

  /// The rows of every category page, one after the other, without the ones
  /// the table does not have.
  Future<List<String>> rows(WidgetTester tester, GoRouter router) async {
    final out = <String>[];
    for (final category in SettingsCategory.values) {
      router.go(settingsCategoryLocation(category));
      await tester.pumpAndSettle();
      final home = find.text('Search settings').evaluate().isNotEmpty;
      // A category with no rows is the home: nothing to collect.
      if (home) continue;
      for (final row in tester.widgetList<SettingsRow>(
        find.byType(SettingsRow),
      )) {
        if (row.title == 'Help and feedback') continue;
        final detail = switch (row) {
          SettingsRow(title: 'Email', value: Text(:final data)) => data,
          SettingsRow(title: 'Edit profile') => null,
          _ => row.subtitle,
        };
        out.add([row.title, if (detail != null) '($detail)'].join(' '));
      }
      // A card shows only with at least one row in it.
      for (final group in tester.widgetList<SettingsGroup>(
        find.byType(SettingsGroup),
      )) {
        expect(group.rows, isNotEmpty);
      }
    }
    return out;
  }

  group('rows per flag combination (same as origin/main)', () {
    for (final (flags, withEmail, expected) in _beforeRows) {
      final name = '${flags.toList()..sort()} email=$withEmail';
      testWidgets(name, (tester) async {
        final router = await open(
          tester,
          flags: flags,
          email: withEmail ? _email : null,
        );
        expect(find.widgetWithText(AppPillButton, 'Sign out'), findsOneWidget);

        expect(await rows(tester, router), _regrouped(expected));
      });
    }
  });

  testWidgets('everything gated off: only Display and About show', (
    tester,
  ) async {
    await open(tester, email: null);

    expect(
      [
        for (final row in tester.widgetList<SettingsRow>(
          find.byType(SettingsRow),
        ))
          row.title,
      ],
      ['Display and data', 'About and support'],
    );
  });

  testWidgets('the home ends with Sign out and the version', (tester) async {
    await open(
      tester,
      flags: {'profile_snapshot', 'graph'},
      size: const Size(390, 844),
    );

    final signOut = find.widgetWithText(AppPillButton, 'Sign out');
    await tester.scrollUntilVisible(
      find.text('Version 1.2.3'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(signOut).width, 358);
    expect(
      tester.widget<AppPillButton>(signOut).variant,
      AppButtonVariant.outline,
    );
    expect(
      tester.getTopLeft(find.text('Version 1.2.3')).dy,
      greaterThan(tester.getBottomLeft(signOut).dy),
    );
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
          location: entry.key == _merged
              ? '/settings?c=privacy'
              : '/settings?c=account',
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
      await open(tester, location: '/settings?c=about');

      await tester.tap(find.text('Privacy Policy'));
      await tester.pump();

      expect(launcher.launchCount, 1);
      expect(launcher.lastUrl, contains('privacy'));
      expect(
        findDz(DzIcons.open),
        findsNWidgets(3),
      ); // Help, Community rules, Privacy Policy
    });

    testWidgets('Help and feedback opens the existing help page', (
      tester,
    ) async {
      await open(tester, location: '/settings?c=about');
      await tester.tap(find.text('Help and feedback'));
      await tester.pump();

      expect(launcher.launchCount, 1);
      expect(launcher.lastUrl, endsWith('/help.html'));
    });

    testWidgets('Appearance offers System, Light and Dark and applies the '
        'pick at once', (tester) async {
      await open(
        tester,
        brightness: Brightness.light,
        location: '/settings?c=display',
      );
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
      await open(tester, location: '/settings?c=account');

      expect(
        find.ancestor(of: find.text('Email'), matching: find.byType(InkWell)),
        findsNothing,
      );
      expect(
        tester.getSemantics(find.text('Email')),
        matchesSemantics(label: 'Email, $_maskedEmail'),
      );
      expect(find.text(_email), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('Delete account is red, icon and all, and nothing else is', (
    tester,
  ) async {
    await open(
      tester,
      flags: {'account_lifecycle'},
      location: '/settings?c=account',
    );

    final scheme = Theme.of(tester.element(find.text('Delete account')))
        .colorScheme;
    Color? colorOf(String label) =>
        tester.widget<Text>(find.text(label)).style?.color;
    expect(colorOf('Delete account'), scheme.error);
    expect(colorOf('Download my data'), isNot(scheme.error));
    final icon = tester.widget<SettingsRowIcon>(
      find.descendant(
        of: find.widgetWithText(SettingsRow, 'Delete account'),
        matching: find.byType(SettingsRowIcon),
      ),
    );
    expect(icon.destructive, isTrue);
  });

  group('semantics', () {
    testWidgets('group titles are headers; each row is one button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        flags: {'profile_snapshot', 'account_lifecycle'},
        location: '/settings?c=account',
      );

      expect(
        tester.getSemantics(find.text('Plan and data')),
        matchesSemantics(label: 'Plan and data', isHeader: true),
      );
      for (final (label, spoken) in [
        ('Edit profile', 'Edit profile\nName, photo, bio, links'),
        ('Change handle', 'Change handle'),
        ('Download my data', 'Download my data'),
        ('Delete account', 'Delete account'),
      ]) {
        expect(
          tester.getSemantics(find.text(label)),
          matchesSemantics(label: spoken, isButton: true, hasTapAction: true),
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
            'column <= 640dp',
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
                lessThanOrEqualTo(640),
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
            final width = tester.getSize(findFormColumn()).width;
            expect(width, math.min(size.width, 640));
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
