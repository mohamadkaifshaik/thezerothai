import 'dart:async';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_fab.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/shared/widgets/post/menus/post_share_menu.dart';
import 'package:dzeroth/shared/widgets/primitives/overlays/app_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/communities_tablet_rig.dart';

// Phone shell: a snack bar rests above the floating bar and the button, a
// right swipe dismisses it, and bottom sheets open over the bar.

class _NoShare implements NativeShare {
  @override
  bool get isAvailable => false;

  @override
  Future<NativeShareStatus> shareUrl(String url, {Rect? anchor}) async =>
      NativeShareStatus.completed;
}

const _phone = 390.0;

Future<ScaffoldMessengerState> _pump(
  WidgetTester tester,
  String location, {
  bool hasFab = true,
}) async {
  final rig = CommunitiesTabletRig();
  await rig.pump(
    tester,
    width: _phone,
    location: location,
    flags: {...kCommunitiesTabletFlags}
      ..removeWhere((flag) => !hasFab && flag == 'posts'),
  );
  return ScaffoldMessenger.of(tester.element(find.byType(ResponsiveScaffold)));
}

void main() {
  for (final hasFab in [true, false]) {
    testWidgets('a snack bar covers the home bar (compose enabled: $hasFab)', (
      tester,
    ) async {
      final messenger = await _pump(tester, AppRouter.homePath, hasFab: hasFab);
      var undone = 0;
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Bookmarked'),
          duration: const Duration(days: 1),
          action: SnackBarAction(label: 'Undo', onPressed: () => undone++),
        ),
      );
      await tester.pumpAndSettle();

      final snack = tester.getRect(find.byType(SnackBar));
      final bar = tester.getRect(find.byType(AppFloatingBottomBar));
      // At the bottom edge, over the bar, not above it.
      expect(snack.bottom, 900);
      expect(snack.overlaps(bar), isTrue);
      final fab = find.descendant(
        of: find.byType(ResponsiveScaffold),
        matching: find.byType(AppFab),
      );
      expect(fab.evaluate().isNotEmpty, hasFab);

      // Painted above the bar: its action takes a tap that lands on the bar.
      final undo = tester.getCenter(find.text('Undo'));
      expect(bar.contains(undo), isTrue);
      await tester.tapAt(undo);
      expect(undone, 1);
    });
  }

  testWidgets('a snack bar keeps the bottom safe area clear', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final messenger = await _pump(tester, AppRouter.homePath);
    messenger.showSnackBar(const SnackBar(content: Text('Bookmarked')));
    await tester.pumpAndSettle();

    final snack = tester.getRect(find.byType(SnackBar));
    // The box carries the margin; its text stays above the safe area.
    expect(tester.getRect(find.text('Bookmarked')).bottom, lessThan(900 - 34));
    expect(
      snack.overlaps(tester.getRect(find.byType(AppFloatingBottomBar))),
      isTrue,
    );
  });

  testWidgets('a right swipe dismisses a snack bar; a down swipe does not', (
    tester,
  ) async {
    final messenger = await _pump(tester, AppRouter.homePath);
    messenger.showSnackBar(
      const SnackBar(content: Text('Bookmarked'), duration: Duration(days: 1)),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('Bookmarked'), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.text('Bookmarked'), findsOneWidget);

    await tester.drag(find.text('Bookmarked'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Bookmarked'), findsNothing);
  });

  testWidgets('the share sheet opens over the bar, which is then inert', (
    tester,
  ) async {
    await _pump(tester, AppRouter.homePath);
    final pageContext = tester.element(find.byType(Scaffold).last);
    unawaited(
      showPostShareMenu(
        pageContext,
        url: 'https://dzeroth.com/post/1',
        nativeShare: _NoShare(),
        anchor: Rect.zero,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Copy link'), findsOneWidget);
    expect(find.byType(AppFloatingBottomBar).hitTestable(), findsNothing);
  });

  testWidgets('a sheet with the default Material options is over the bar', (
    tester,
  ) async {
    await _pump(tester, AppRouter.homePath);
    final pageContext = tester.element(find.byType(Scaffold).last);
    unawaited(
      showAppSheet<void>(
        context: pageContext,
        material: const MaterialSheetOptions(),
        builder: (_) => const SizedBox(height: 80, child: Text('sheet body')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('sheet body'), findsOneWidget);
    expect(find.byType(AppFloatingBottomBar).hitTestable(), findsNothing);
  });
}
