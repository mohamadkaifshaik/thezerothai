import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/creator_insights/data/creator_insights_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/widgets/shell/app_drawer.dart';
import 'package:dzeroth/core/router/shell_entries.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/creator_insights_fixtures.dart';
import '../../../support/rigs/shells_harness.dart';
import '../../../support/rigs/theme_harness.dart';

/// The flag-off and visibility matrix at 360 / 600 / 1200 dp on the real
/// router. Complements the per-ticket tests (`shell_navigation_test`,
/// `app_router_shells_test`), which run one width for the redirects.
void main() {
  // The build hides Calls and Advertise; these tests cover all four.
  setUp(useAllShells);

  // Full Story has a flag of its own (full_story_screen_test.dart).
  final labels = [
    for (final e in kShellEntries)
      if (e.kind != ShellKind.fullStory) e.label,
  ];
  final routes = {
    ShellKind.creatorStudio: (
      AppRouter.creatorStudioPath,
      find.byType(CreatorStudioScreen),
    ),
    ShellKind.premium: (AppRouter.premiumPath, find.byType(PremiumDialog)),
  };
  Finder moreItem() => find.bySemanticsLabel(RegExp(r'^More, menu'));

  Future<void> openDrawer(WidgetTester tester) async {
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
  }

  /// No shell label anywhere: the rail, the bar, the drawer, the menu.
  void expectNoEntries(double width) {
    for (final label in labels) {
      expect(find.text(label), findsNothing, reason: '$label at $width');
    }
    // A tablet's More also holds the pages off its rail.
    expect(
      moreItem(),
      width >= 600 && width < 1200 ? findsOneWidget : findsNothing,
    );
  }

  for (final width in kMatrixWidths) {
    final size = Size(width, 900);
    final dp = '${width.toInt()}dp';

    group('shells off, $dp', () {
      {
        final flags = <String>{};

        shellsTest('no entry anywhere', (tester) async {
          await pumpShellsApp(tester, flags: flags, size: size);
          if (width < 600) {
            await openDrawer(tester);
            expect(find.byType(AppDrawer), findsOneWidget);
          }
          expectNoEntries(width);
        });

        for (final entry in routes.entries) {
          final (path, page) = entry.value;
          shellsTest('$path redirects to /home', (tester) async {
            final app = await pumpShellsApp(
              tester,
              flags: flags,
              size: size,
              location: path,
            );
            expect(app.path, AppRouter.homePath);
            expect(page, findsNothing);

            // A push (the way the Premium entry opens it) is redirected too.
            app.router.router.push(path, extra: kShellPushExtra);
            await tester.pumpAndSettle();
            expect(app.path, AppRouter.homePath);
            expect(page, findsNothing);
          });
        }
      }
    });

    shellsTest('insights without shells: Creator Studio alone, $dp', (
      tester,
    ) async {
      const flags = {'creator_insights'};
      final repo = MockCreatorInsightsRepository();
      when(
        () => repo.load(
          windowDays: any(named: 'windowDays'),
          refresh: any(named: 'refresh'),
        ),
      ).thenThrow(const NetworkException('offline'));
      final app = await pumpShellsApp(
        tester,
        flags: flags,
        size: size,
        wrap: (app) => RepositoryProvider<CreatorInsightsRepository>.value(
          value: repo,
          child: app,
        ),
      );
      if (width < 600) {
        await openDrawer(tester);
      } else {
        await tester.tap(moreItem());
        await tester.pumpAndSettle();
      }
      expect(find.text('Creator Studio'), findsOneWidget);
      expect(find.text('Subscriptions'), findsNothing);
      await tester.tap(find.text('Creator Studio'));
      await tester.pumpAndSettle();
      expect(app.path, AppRouter.creatorStudioPath);
      expect(find.byType(CreatorStudioScreen), findsOneWidget);
    });

    shellsTest('both flags on: entries per layout, $dp', (tester) async {
      await pumpShellsApp(tester, size: size);
      if (width < 600) {
        await openDrawer(tester);
      } else {
        await tester.tap(moreItem());
        await tester.pumpAndSettle();
      }
      for (final label in labels) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });
  }
}
