import 'package:dzeroth/shared/widgets/primitives/buttons/app_icon_button.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/core/widgets/shell/app_top_bar.dart';
import 'package:dzeroth/core/widgets/shell/shell_fab.dart';
import 'package:dzeroth/core/widgets/states/app_error_view.dart';
import 'package:dzeroth/core/widgets/states/splash_screen.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/join_note_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Batch 4 responsive overflow regressions', () {
    testWidgets(
      'H-12: desktop AppNavRail does not overflow vertically at 1280x600',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final destinations = [
          for (var i = 0; i < 11; i++)
            AppNavDestination(
              icon: DzIcons.hash,
              label: 'Tab $i',
              group: i < 5 ? AppNavGroup.bar : AppNavGroup.more,
            ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: appLightTheme,
            home: ResponsiveScaffold(
              destinations: destinations,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
              create: ShellFabAction(
                tooltip: 'New post',
                icon: DzIcons.compose,
                onPressed: () {},
              ),
              accountChipBuilder: (_) =>
                  const SizedBox(height: 52, child: Text('Account')),
              body: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('M-15: AppTopBar does not overflow at 320px with 2 actions', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                AppTopBar(
                  title: 'Settings',
                  actions: [
                    AppIconButton(
                      icon: Icons.search,
                      tooltip: 'Search',
                      onPressed: () {},
                    ),
                    AppIconButton(
                      icon: Icons.more_horiz,
                      tooltip: 'More',
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('M-15: AppErrorView scrolls cleanly in short viewport', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: SizedBox(
              height: 120,
              width: 320,
              child: AppErrorView(
                error: const NetworkException('Connection timed out.'),
                onRetry: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('M-16: JoinNoteSheet does not overflow with keyboard inset', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 480),
                viewInsets: EdgeInsets.only(bottom: 260),
              ),
              child: SizedBox(
                height: 300,
                child: JoinNoteSheet(
                  title: 'Coffee meetup',
                  noteRequired: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('L-5: SplashScreen hides tagline on short landscape viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(theme: appDarkTheme, home: const SplashScreen()),
      );
      await tester.pump();
      expect(find.text('DZEROTH'), findsOneWidget);
      expect(find.text('Zero distance.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
