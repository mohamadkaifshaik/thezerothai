import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/graph/presentation/managed_accounts_screen.dart';
import 'package:dzeroth/features/settings/presentation/bloc/data_usage_cubit.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/widgets/settings_choice_row.dart';
import 'package:dzeroth/core/theme/text_size_cubit.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dzeroth/features/moderation/presentation/account_status_screen.dart'
    show kAccountStatusTitle;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/rigs/settings_tablet_rig.dart';

/// How Settings is arranged: the home on phones and narrow tablets, the cards
/// of a category, the list beside an open page. Row parity per flag mode and
/// width lives in `settings_tablet_test.dart`.

const _categoryList = [
  'Your account',
  'Privacy and safety',
  'Display and data',
  'About and support',
];

const _privacyRows = ['Protect your posts', 'Blocked and muted accounts'];

class _MemoryDataUsage implements DataUsageStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _MemoryTextSize implements TextSizeStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

Finder _searchField(Finder scope) =>
    find.descendant(of: scope, matching: find.byType(TextField));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

List<String?> _cards(WidgetTester tester, Finder scope) => [
  for (final group in tester.widgetList<SettingsGroup>(
    find.descendant(of: scope, matching: find.byType(SettingsGroup)),
  ))
    group.title,
];

void main() {
  group('the home (phones and narrow tablets)', () {
    for (final width in [360.0, 744.0]) {
      testWidgets('${width.toInt()}: who is signed in, the categories, the '
          'quick settings, Sign out', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(tester, width: width, height: 1600);
        final page = find.byType(SettingsScreen);

        expect(find.text('Search settings'), findsOneWidget);
        expect(_cards(tester, page), [null, 'Quick settings']);
        expect(settingsRowTitles(tester, page), [
          ..._categoryList,
          'Protect your posts',
        ]);
        final tops = [
          for (final text in [
            'Search settings',
            '@alice',
            'Your account',
            'Quick settings',
            'Sign out',
          ])
            tester.getTopLeft(find.text(text)).dy,
        ];
        expect([...tops]..sort(), tops);
      });
    }

    testWidgets('a category says what is in it', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 390, height: 1600);

      String? summary(String title) => tester
          .widget<SettingsRow>(find.widgetWithText(SettingsRow, title))
          .subtitle;
      expect(summary('Your account'), 'Profile, handle, sign-in, data');
      expect(summary('Privacy and safety'), 'Blocks, who sees your posts');
      expect(summary('Display and data'), 'Theme');
      expect(summary('About and support'), 'Account status, help, rules');
    });

    testWidgets('Data saver is a quick setting', (tester) async {
      final dataUsage = DataUsageCubit(
        _MemoryDataUsage(),
        FakeNetworkTypeService(),
      );
      addTearDown(dataUsage.close);
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 390, height: 1600, dataUsage: dataUsage);

      await _tap(tester, find.text('Data saver'));

      expect(dataUsage.state.dataSaver, isTrue);
      expect(
        tester
            .widget<SettingsRow>(find.widgetWithText(SettingsRow, 'Data saver'))
            .toggled,
        isTrue,
      );
    });
  });

  group('the cards of a category', () {
    for (final width in [390.0, 700.0, 1024.0, 1440.0]) {
      testWidgets('${width.toInt()}: Your account, with Delete account on its '
          'own at the end', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: 1600,
          location: '/settings?c=account',
        );

        final page = width < 1200
            ? find.byType(SettingsScreen)
            : find.byType(SettingsDesktopDetail);
        expect(_cards(tester, page), [
          'Profile',
          'Sign-in',
          'Posts',
          'Plan and data',
          null,
        ]);
        expect(settingsRowTitles(tester, page), [
          'Edit profile',
          'Change handle',
          'Email',
          'Scheduled posts',
          'Download my data',
          'Delete account',
        ]);
        final last = tester
            .widgetList<SettingsGroup>(
              find.descendant(of: page, matching: find.byType(SettingsGroup)),
            )
            .last;
        expect(last.rows, hasLength(1));
      });
    }

    testWidgets('a card whose rows are all off is not drawn', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 700, location: '/settings?c=privacy');

      final page = find.byType(SettingsScreen);
      expect(_cards(tester, page), ['Who sees you']);
      expect(settingsRowTitles(tester, page), _privacyRows);
    });

    testWidgets('a card title is a header', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 390, location: '/settings?c=privacy');

      expect(
        tester.getSemantics(find.text('Who sees you')),
        matchesSemantics(label: 'Who sees you', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('a row shows what is set now', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 390, location: '/settings?c=account');

      expect(
        find.descendant(
          of: find.widgetWithText(SettingsRow, 'Change handle'),
          matching: find.text('@alice'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the pills of the choice rows are laid out in a Wrap', (
      tester,
    ) async {
      final textSize = TextSizeCubit(_MemoryTextSize());
      addTearDown(textSize.close);
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 390,
        location: '/settings?c=display',
        textSize: textSize,
      );

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(SettingsChoiceRow<AppTextSize>),
          matching: find.byType(Wrap),
        ),
        findsAtLeastNWidgets(1),
      );
    });
  });

  group('desktop (1440dp): master | detail', () {
    testWidgets('bare /settings: search, the categories, Your account '
        'selected, its page beside', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 1440, height: 1600);

      expect(inCategoriesPane(find.text('Search settings')), findsOneWidget);
      expect(settingsRowTitles(tester, findCategoriesPane()), _categoryList);
      expect(selectedInCategoriesPane(tester), 'Your account');
      expect(
        tester.getSemantics(
          inCategoriesPane(
            find.bySemanticsLabel(RegExp(r'^Your account(\n|$)')),
          ),
        ),
        isSemantics(isButton: true, isSelected: true),
      );
      final detail = find.byType(SettingsDesktopDetail);
      expect(
        find.descendant(of: detail, matching: find.text('Profile')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: detail, matching: find.text('Plan and data')),
        findsOneWidget,
      );
      expect(find.text('Select a setting'), findsNothing);
      handle.dispose();
    });

    testWidgets('a category in the master shows its rows in the detail', (
      tester,
    ) async {
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 1440, height: 1600);

      await _tap(tester, inCategoriesPane(find.text('Privacy and safety')));

      expect(rig.uri.toString(), '/settings?c=privacy');
      expect(selectedInCategoriesPane(tester), 'Privacy and safety');
      expect(
        settingsRowTitles(tester, find.byType(SettingsDesktopDetail)),
        _privacyRows,
      );
    });

    testWidgets('a detail row replaces the detail; the master and its '
        'selection stay', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 1440, height: 1600);
      await _tap(tester, inCategoriesPane(find.text('Privacy and safety')));

      await _tap(
        tester,
        find.descendant(
          of: find.byType(SettingsDesktopDetail),
          matching: find.text('Blocked and muted accounts'),
        ),
      );

      expect(rig.uri.path, AppRouter.blockedAccountsPath);
      expect(find.byType(SettingsDesktopDetail), findsNothing);
      expect(find.byType(BlockedAccountsScreen), findsOneWidget);
      expect(findCategoriesPane(), findsOneWidget);
      expect(selectedInCategoriesPane(tester), 'Privacy and safety');
      expect(settingsRowTitles(tester, findCategoriesPane()), _categoryList);
    });

    testWidgets('/settings?c=about deep link: About selected, its rows', (
      tester,
    ) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 1440,
        height: 1600,
        location: '/settings?c=about',
      );

      expect(selectedInCategoriesPane(tester), 'About and support');
      expect(settingsRowTitles(tester, find.byType(SettingsDesktopDetail)), [
        kAccountStatusTitle,
        'Help and feedback',
        'Community rules',
        'Privacy Policy',
      ]);
    });

    testWidgets('the Appearance choice sits with its heading in the '
        'detail', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(
        tester,
        width: 1440,
        height: 1600,
        location: '/settings?c=display',
      );

      expect(tester.takeException(), isNull);
      final row = find.descendant(
        of: find.byType(SettingsDesktopDetail),
        matching: find.byType(SettingsChoiceRow<ThemeMode>),
      );
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('Appearance')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.byType(Wrap)),
        findsAtLeastNWidgets(1),
      );
    });
  });

  group('search settings', () {
    // Band A: the categories list is the page. Desktop: the master pane.
    for (final (name, width) in const [
      ('tablet band A', 700.0),
      ('desktop', 1440.0),
    ]) {
      final list = width < 1200
          ? find.byType(SettingsScreen)
          : findCategoriesPane();

      testWidgets('$name: "muted" lists Blocked and muted accounts under '
          'Privacy and safety and opens that category', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(tester, width: width, height: 1600);

        await _type(tester, _searchField(list), 'muted');

        expect(settingsRowTitles(tester, list), ['Blocked and muted accounts']);
        expect(
          tester
              .widget<SettingsRow>(
                find.descendant(
                  of: list,
                  matching: find.widgetWithText(
                    SettingsRow,
                    'Blocked and muted accounts',
                  ),
                ),
              )
              .subtitle,
          'Privacy and safety',
        );
        await _tap(
          tester,
          find.descendant(
            of: list,
            matching: find.text('Blocked and muted accounts'),
          ),
        );

        expect(rig.uri.toString(), '/settings?c=privacy');
        final page = width < 1200
            ? find.byType(SettingsScreen)
            : find.byType(SettingsDesktopDetail);
        expect(settingsRowTitles(tester, page), _privacyRows);
      });

      testWidgets('$name: no match says so', (tester) async {
        final rig = SettingsTabletRig();
        await rig.pump(tester, width: width, height: 1600);

        await _type(tester, _searchField(list), 'zzz');

        expect(find.text('No settings match your search'), findsOneWidget);
        expect(settingsRowTitles(tester, list), isEmpty);
      });

      testWidgets('$name: clearing the search brings the categories back', (
        tester,
      ) async {
        final rig = SettingsTabletRig();
        await rig.pump(tester, width: width, height: 1600);
        await _type(tester, _searchField(list), 'zzz');

        await _type(tester, _searchField(list), '');

        expect(find.text('No settings match your search'), findsNothing);
        expect(settingsRowTitles(tester, list), [
          ..._categoryList,
          // The home shows its quick settings too, the list pane does not.
          if (width < 1200) 'Protect your posts',
        ]);
      });
    }

    testWidgets('a category name matches the category itself', (tester) async {
      final rig = SettingsTabletRig();
      await rig.pump(tester, width: 700, height: 1600);

      await _type(tester, _searchField(find.byType(SettingsScreen)), 'about');

      expect(settingsRowTitles(tester, find.byType(SettingsScreen)), [
        'About and support',
      ]);
    });
  });
}
