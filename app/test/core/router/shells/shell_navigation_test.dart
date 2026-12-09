import 'package:dzeroth/core/feature_flags/ui_shell_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/app_account_chip.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/app_drawer.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:dzeroth/core/router/shell_entries.dart';
import 'package:dzeroth/core/feature_flags/shells_feature_flag.dart';
import 'package:dzeroth/features/calls/presentation/calls_screen.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_main_column.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_menu_item_row.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/helpers/geometry.dart';
import '../../../support/rigs/shells_harness.dart';
import '../../../support/rigs/theme_harness.dart';

const _labels = ['Creator Studio', 'Subscriptions', 'Advertise', 'Calls'];

/// The shell entry points. Under 600 dp four drawer rows; from 600 dp a
/// rail-only "More" item that opens a menu (the account chip menu is left
/// alone); `shells` and `ui_shell` both gate them; `kVisibleShells` chooses
/// which shells exist.
void main() {
  Future<void> openDrawer(WidgetTester tester) async {
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
  }

  Finder moreItem() => find.bySemanticsLabel(RegExp(r'^More, menu'));

  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(moreItem());
    await tester.pumpAndSettle();
  }

  Finder menuLabels() => find.descendant(
    of: find.byType(PopupMenuItem<ShellEntry>),
    matching: find.byType(AppMenuItemRow),
  );

  group('descriptors', () {
    test('the four entries, in order, with their icons and labels', () {
      expect(kShellEntries.map((e) => e.kind), ShellKind.values);
      expect(kShellEntries.map((e) => e.label), _labels);
      expect(kShellEntries.map((e) => e.icon), [
        Icons.insights_outlined,
        Icons.workspace_premium_outlined,
        Icons.campaign_outlined,
        Icons.call_outlined,
      ]);
      expect(kShellEntries.map((e) => e.path), [
        AppRouter.creatorStudioPath,
        AppRouter.premiumPath,
        AppRouter.advertisePath,
        AppRouter.callsPath,
      ]);
      expect(kShellEntries.where((e) => e.opensAsDialog).map((e) => e.kind), [
        ShellKind.premium,
      ]);
      expect(kVisibleShells, ShellKind.values.toSet());
    });
  });

  group('drawer rows (under 600 dp)', () {
    for (final brightness in Brightness.values) {
      for (final scale in kMatrixTextScalesLarge) {
        shellsTest('drawer rows follow the requested navigation order under a '
            'divider [${brightness.name} x$scale]', (tester) async {
          final open = await pumpBareDrawer(
            tester,
            flags: {
              ...kShellFlags,
              'posts',
              'bookmarks',
              'lists',
              'communities',
            },
            brightness: brightness,
            textScale: scale,
          );
          await open();

          double top(String label) =>
              tester.getTopLeft(find.text(label).last).dy;
          final order = [
            top('Articles'),
            top('Communities'),
            top('Profile'),
            top('Creator Studio'),
            top('Subscriptions'),
            top('Advertise'),
            top('Calls'),
            top('Settings and Privacy'),
          ];
          expect(order, orderedEquals([...order]..sort()));
          // Tiles share rows (Lists beside Articles, History beside
          // Communities). Dividers: tiles | Profile group, then Profile group |
          // shell entries, each 1dp thick.
          double cell(String label) => tester
              .getTopLeft(
                find
                    .ancestor(
                      of: find.text(label),
                      matching: find.byType(InkWell),
                    )
                    .first,
              )
              .dy;
          expect(cell('Lists'), cell('Articles'));
          expect(cell('History'), cell('Communities'));
          final dividers = find.descendant(
            of: find.byType(AppDrawer),
            matching: find.byType(Divider),
          );
          expect(dividers, findsNWidgets(2));
          final first = tester.getRect(dividers.first);
          final second = tester.getRect(dividers.last);
          expect(first.height, 1);
          expect(first.top, greaterThan(top('Communities')));
          expect(first.top, lessThan(top('Profile')));
          expect(second.top, greaterThan(top('Profile')));
          expect(second.top, lessThan(top('Creator Studio')));
          expectNoOverflow(tester);
        });
      }
    }

    shellsTest('the four shell entries appear in the drawer, in order', (
      tester,
    ) async {
      await pumpShellsApp(tester);
      await openDrawer(tester);
      final tops = <double>[];
      for (final label in _labels) {
        expect(find.text(label), findsOneWidget);
        tops.add(tester.getTopLeft(find.text(label)).dy);
      }
      expect(tops, orderedEquals([...tops]..sort()));
    });

    shellsTest('no shell entry appears in the drawer without the shells flag', (
      tester,
    ) async {
      await pumpShellsApp(tester, flags: {kFeatureUiShell});
      await openDrawer(tester);
      for (final label in _labels) {
        expect(find.text(label), findsNothing, reason: label);
      }
    });

    shellsTest('Premium closes the drawer and pushes the dialog over Home', (
      tester,
    ) async {
      final app = await pumpShellsApp(tester);
      await openDrawer(tester);
      await tester.tap(find.text('Subscriptions'));
      await tester.pumpAndSettle();

      expect(find.byType(AppDrawer), findsNothing);
      expect(find.byType(PremiumDialog), findsOneWidget);
      expect(app.path, AppRouter.premiumPath);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsNothing);
      expect(app.path, AppRouter.homePath);
    });

    shellsTest('a row announces its label once, as a button', (tester) async {
      await pumpShellsApp(tester);
      await openDrawer(tester);

      for (final label in _labels) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          matchesSemantics(label: label, isButton: true, hasTapAction: true),
        );
      }
    });

    shellsTest('rows are 48 dp targets at least', (tester) async {
      await pumpShellsApp(tester);
      await openDrawer(tester);
      for (final label in _labels) {
        expectMinTarget(
          tester,
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        );
      }
    });
  });

  group('flag matrix: shells x ui_shell x kVisibleShells', () {
    for (final shells in [false, true]) {
      for (final uiShell in [false, true]) {
        final flags = {
          if (shells) kFeatureShells,
          if (uiShell) kFeatureUiShell,
        };
        final expectEntries = shells && uiShell;

        shellsTest('drawer, flags $flags', (tester) async {
          // Without ui_shell there is no drawer at all.
          await pumpShellsApp(tester, flags: flags);
          if (!uiShell) {
            expect(find.byType(AppDrawer), findsNothing);
            return;
          }
          await openDrawer(tester);
          for (final label in _labels) {
            expect(
              find.text(label),
              expectEntries ? findsOneWidget : findsNothing,
              reason: label,
            );
          }
        });

        for (final width in [600.0, 1200.0]) {
          shellsTest('rail ${width.toInt()}dp, flags $flags', (tester) async {
            await pumpShellsApp(tester, flags: flags, size: Size(width, 800));

            expect(moreItem(), expectEntries ? findsOneWidget : findsNothing);
          });
        }
      }
    }

    for (final kind in ShellKind.values) {
      final label = kShellEntries.firstWhere((e) => e.kind == kind).label;
      shellsTest('only ${kind.name} visible: one drawer row', (tester) async {
        useVisibleShells({kind});
        await pumpShellsApp(tester);
        await openDrawer(tester);

        for (final other in _labels) {
          expect(
            find.text(other),
            other == label ? findsOneWidget : findsNothing,
            reason: other,
          );
        }
      });

      shellsTest('only ${kind.name} visible: one More menu item', (
        tester,
      ) async {
        useVisibleShells({kind});
        await pumpShellsApp(tester, size: const Size(1200, 800));
        await openMore(tester);

        expect(menuLabels(), findsOneWidget);
        expect(
          find.descendant(of: menuLabels(), matching: find.text(label)),
          findsOneWidget,
        );
      });
    }

    shellsTest('an empty kVisibleShells leaves no entry and no More item', (
      tester,
    ) async {
      useVisibleShells({});
      await pumpShellsApp(tester, size: const Size(1200, 800));
      expect(moreItem(), findsNothing);
    });

    shellsTest('with shells on and ui_shell off the routes still work', (
      tester,
    ) async {
      final app = await pumpShellsApp(
        tester,
        flags: {kFeatureShells},
        location: AppRouter.callsPath,
      );
      expect(app.path, AppRouter.callsPath);
      expect(find.byType(CallsScreen), findsOneWidget);
      expect(moreItem(), findsNothing);
    });
  });

  group('More item (600 dp and up)', () {
    for (final width in [600.0, 1200.0]) {
      for (final brightness in Brightness.values) {
        for (final scale in kMatrixTextScalesLarge) {
          shellsTest('last in the rail; menu lists the four entries '
              '[${width.toInt()}dp ${brightness.name} x$scale]', (
            tester,
          ) async {
            await pumpShellsApp(
              tester,
              size: Size(width, 900),
              brightness: brightness,
              textScale: scale,
            );
            if (width >= AppBreakpoints.desktop) {
              final rail = tester.widget<NavigationRail>(
                find.byType(NavigationRail),
              );
              // The last tab of the rail ("Tab 3 of 3").
              final spoken = tester.getSemantics(moreItem()).label;
              expect(RegExp(r'Tab (\d+) of \1$').hasMatch(spoken), isTrue);
              expect(rail.selectedIndex, 0, reason: 'Home is selected');
            } else {
              final rail = tester.widget<AppNavRail>(find.byType(AppNavRail));
              expect(rail.selectedIndex, 0, reason: 'Home is selected');
            }

            await openMore(tester);

            expect(menuLabels(), findsNWidgets(4));
            expect([
              for (final e in tester.widgetList<AppMenuItemRow>(menuLabels()))
                e.label,
            ], _labels);
            expectNoOverflow(tester);
            // Opening the menu does not navigate.
            expect(find.byType(CreatorStudioScreen), findsNothing);
          });
        }
      }
    }

    shellsTest('the phone bottom bar never shows More', (tester) async {
      await pumpShellsApp(tester);

      expect(find.byType(AppBottomBar), findsOneWidget);
      expect(moreItem(), findsNothing);
      expect(find.byIcon(Icons.more_horiz), findsNothing);
    });

    shellsTest('announces as "More, menu"', (tester) async {
      await pumpShellsApp(tester, size: const Size(1200, 800));

      expect(moreItem(), findsOneWidget);
      expect(find.bySemanticsLabel('More'), findsNothing);
    });

    shellsTest('announces as "More, menu" in the icon-only rail', (
      tester,
    ) async {
      await pumpShellsApp(tester, size: const Size(600, 800));

      expect(moreItem(), findsOneWidget);
    });

    shellsTest('choosing Creator Studio goes to its page; More is selected', (
      tester,
    ) async {
      final app = await pumpShellsApp(tester, size: const Size(1200, 800));
      await openMore(tester);
      await tester.tap(
        find.descendant(
          of: menuLabels(),
          matching: find.text('Creator Studio'),
        ),
      );
      await tester.pumpAndSettle();

      expect(app.path, AppRouter.creatorStudioPath);
      expect(find.byType(CreatorStudioScreen), findsOneWidget);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, rail.destinations.length - 1);

      // More stays interactive while selected (selectedIcon keeps an anchor)
      // and switches cleanly to Advertise and Calls.
      await openMore(tester);
      expect(menuLabels(), findsNWidgets(4));
      await tester.tap(
        find.descendant(of: menuLabels(), matching: find.text('Calls')),
      );
      await tester.pumpAndSettle();
      expect(app.path, AppRouter.callsPath);
      expect(find.byType(CallsScreen), findsOneWidget);
    });

    for (final entry in {
      AppRouter.creatorStudioPath: 'Creator Studio',
      AppRouter.advertisePath: 'Advertise',
      AppRouter.callsPath: 'Calls',
    }.entries) {
      for (final width in [600.0, 1200.0]) {
        shellsTest('${entry.key} at ${width.toInt()}dp selects only More', (
          tester,
        ) async {
          await pumpShellsApp(
            tester,
            location: entry.key,
            size: Size(width, 800),
          );
          if (width >= AppBreakpoints.desktop) {
            final rail = tester.widget<NavigationRail>(
              find.byType(NavigationRail),
            );
            expect(rail.selectedIndex, rail.destinations.length - 1);
          } else {
            final rail = tester.widget<AppNavRail>(find.byType(AppNavRail));
            expect(rail.selectedIndex, rail.destinations.length - 1);
          }
        });
      }
    }

    shellsTest('Premium opens as a dialog over Home and Home stays selected', (
      tester,
    ) async {
      final app = await pumpShellsApp(tester, size: const Size(1200, 800));
      await openMore(tester);
      await tester.tap(
        find.descendant(of: menuLabels(), matching: find.text('Subscriptions')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PremiumDialog), findsOneWidget);
      expect(app.path, AppRouter.premiumPath);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, 0);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsNothing);
      expect(app.path, AppRouter.homePath);
    });

    shellsTest('Escape closes the More menu without navigating', (
      tester,
    ) async {
      final app = await pumpShellsApp(tester, size: const Size(1200, 800));
      await openMore(tester);
      expect(menuLabels(), findsNWidgets(4));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(menuLabels(), findsNothing);
      expect(app.path, AppRouter.homePath);
    });

    shellsTest('the account chip menu stays Profile / Settings / Sign out', (
      tester,
    ) async {
      await pumpShellsApp(tester, size: const Size(1200, 800));
      await tester.tap(find.byType(AppAccountChip));
      await tester.pumpAndSettle();

      final items = find.byWidgetPredicate((w) => w is PopupMenuItem);
      expect(items, findsNWidgets(3));
      for (final label in ['Profile', 'Settings', 'Sign out']) {
        expect(
          find.descendant(of: items, matching: find.text(label)),
          findsOneWidget,
        );
      }
      for (final label in _labels) {
        expect(find.text(label), findsNothing);
      }
    });
  });

  group('Premium dialog', () {
    for (final brightness in Brightness.values) {
      for (final width in kMatrixWidths) {
        for (final scale in kMatrixTextScalesLarge) {
          shellsTest('title, Close and the body, no overflow '
              '[${brightness.name} ${width.toInt()}dp x$scale]', (
            tester,
          ) async {
            final app = await pumpShellsApp(
              tester,
              size: Size(width, 800),
              brightness: brightness,
              textScale: scale,
            );
            app.router.router.push(
              AppRouter.premiumPath,
              extra: kShellPushExtra,
            );
            await tester.pumpAndSettle();

            expect(find.byKey(PremiumDialog.titleKey), findsOneWidget);
            // Phone: the Plus page (screen 27); wider: the plan comparison.
            expect(
              find.text(
                width < 600 ? 'More plans.\nLess noise.' : 'Compare plans',
              ),
              findsOneWidget,
            );
            expect(find.byTooltip('Close'), findsOneWidget);
            // Close is the only button.
            expect(
              find.descendant(
                of: find.byType(PremiumDialog),
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is IconButton ||
                      w is TextButton ||
                      w is ElevatedButton ||
                      w is FilledButton ||
                      w is OutlinedButton,
                ),
              ),
              findsOneWidget,
            );
            final target = tester.getSemantics(find.byTooltip('Close')).rect;
            expect(target.width, greaterThanOrEqualTo(48));
            expect(target.height, greaterThanOrEqualTo(48));
            if (width < 600) {
              expect(
                tester.getSize(find.byType(Dialog)).width,
                width,
                reason: 'full screen',
              );
              expect(tester.getSize(find.byType(Dialog)).height, 800);
            } else {
              final dialog = tester.getRect(
                find.descendant(
                  of: find.byType(PremiumDialog),
                  matching: find.byType(Divider),
                ),
              );
              expect(dialog.width, lessThanOrEqualTo(600));
              final expectedCenter = width >= AppBreakpoints.desktop
                  ? ShellGeometry.desktopColumnFor(
                      Size(width, 800),
                      EdgeInsets.zero,
                      master: false,
                      side: true,
                      railWidth: tester.getRect(find.byType(NavigationRail)).width,
                    ).center.dx
                  : AppSize.railCompact + (width - AppSize.railCompact) / 2;
              expect(dialog.center.dx, closeTo(expectedCenter, 1));
            }
            expectNoOverflow(tester);
          });
        }
      }
    }

    shellsTest('the title is a header', (tester) async {
      final app = await pumpShellsApp(tester);
      app.router.router.push(AppRouter.premiumPath, extra: kShellPushExtra);
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byKey(PremiumDialog.titleKey)),
        matchesSemantics(
          // The phone Plus page's headline (screen 27) is the header.
          label: 'More plans.\nLess noise.',
          isHeader: true,
          // The screen-reader / keyboard focus starts on the title.
          isFocusable: true,
          isFocused: true,
          hasFocusAction: true,
        ),
      );
    });

    shellsTest('focus returns to the opener when it closes', (tester) async {
      final opener = FocusNode();
      addTearDown(opener.dispose);
      late BuildContext context;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return Scaffold(
                body: ElevatedButton(
                  focusNode: opener,
                  onPressed: () {},
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );
      opener.requestFocus();
      await tester.pump();
      expect(opener.hasFocus, isTrue);

      final route = const PremiumDialogPage().createRoute(context);
      Navigator.of(context).push(route);
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsOneWidget);
      expect(opener.hasFocus, isFalse);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      expect(find.byType(PremiumDialog), findsNothing);
      expect(opener.hasFocus, isTrue);
    });
  });

  group('shell pages', () {
    final pages = {
      // Creator Studio has its own screen test (creator_studio_screen_test).
      'Advertise': AppRouter.advertisePath,
      'Calls': AppRouter.callsPath,
    };
    for (final entry in pages.entries) {
      for (final brightness in Brightness.values) {
        for (final width in kMatrixWidths) {
          for (final scale in kMatrixTextScalesLarge) {
            shellsTest(
              '${entry.key}: header, Back and "Coming soon", no overflow '
              '[${brightness.name} ${width.toInt()}dp x$scale]',
              (tester) async {
                await pumpShellsApp(
                  tester,
                  location: entry.value,
                  size: Size(width, 800),
                  brightness: brightness,
                  textScale: scale,
                );

                expect(
                  find.descendant(
                    of: find.byType(AppMainColumn),
                    matching: find.text(entry.key),
                  ),
                  findsOneWidget,
                );
                expect(
                  find.textContaining(
                    RegExp('coming soon', caseSensitive: false),
                  ),
                  findsWidgets,
                );
                expect(find.byTooltip('Back'), findsOneWidget);
                expectNoOverflow(tester);
              },
            );
          }
        }
      }
    }
  });
}
