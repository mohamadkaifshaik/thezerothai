import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/shell_entries.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/advertise/presentation/advertise_screen.dart';
import 'package:dzeroth/features/calls/presentation/calls_screen.dart';
import 'package:dzeroth/features/creator_studio/presentation/creator_studio_screen.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/shells_harness.dart';
import '../../../support/rigs/theme_harness.dart';

/// What a screen reader finds on one page: its headers, its buttons, and
/// every node that can be tapped.
class _Reading {
  final headers = <String>[];
  final buttons = <String>[];
  final tappable = <String>[];
}

/// The node's own label, or the labels of what it wraps when it has none
/// (a button's text is often a child node).
String _spoken(SemanticsNode n) {
  final d = n.getSemanticsData();
  final own = (d.label.isNotEmpty ? d.label : d.tooltip)
      .replaceAll('\n', ' ')
      .trim();
  if (own.isNotEmpty) return own;
  final parts = <String>[];
  n.visitChildren((c) {
    final s = _spoken(c);
    if (s.isNotEmpty) parts.add(s);
    return true;
  });
  return parts.join(' ');
}

_Reading _read(WidgetTester tester, Finder page) {
  final out = _Reading();
  void walk(SemanticsNode n) {
    final data = n.getSemanticsData();
    final label = _spoken(n);
    if (data.flagsCollection.isHeader) out.headers.add(label);
    if (data.flagsCollection.isButton) out.buttons.add(label);
    if (data.hasAction(SemanticsAction.tap)) out.tappable.add(label);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.getSemantics(page));
  return out;
}

/// The accessibility contract of the four pages (plan "Non-functional
/// targets"): a header per page title and group title, static rows read once,
/// and the expected controls for each page.
void main() {
  // The build hides Calls and Advertise; these tests cover all four.
  setUp(useAllShells);

  for (final width in kMatrixWidths) {
    final size = Size(width, 1400);
    final dp = '${width.toInt()}dp';

    shellsTest('Creator Studio, $dp: headers, rows once, only Back', (
      tester,
    ) async {
      await pumpShellsApp(
        tester,
        location: AppRouter.creatorStudioPath,
        size: size,
      );
      final r = _read(tester, find.byType(CreatorStudioScreen));

      expect(
        r.headers,
        // From 600 dp the back header's subtitle is part of its label.
        containsAll([
          size.width >= AppBreakpoints.mobile
              ? 'Creator Studio Your account'
              : 'Creator Studio',
        ]),
      );
      expect(r.buttons, ['Back']);
      expect(r.tappable, ['Back']);
      // No placeholder rows: nothing announces "coming soon".
      // (On the desktop the Settings categories beside the page list every
      // shell this test turns on, so look inside the page.)
      expect(
        find.descendant(
          of: find.byType(CreatorStudioScreen),
          matching: find.bySemanticsLabel(
            RegExp('coming soon', caseSensitive: false),
          ),
        ),
        findsNothing,
      );
    });

    shellsTest('Advertise, $dp: header, Back and the off button', (
      tester,
    ) async {
      await pumpShellsApp(
        tester,
        location: AppRouter.advertisePath,
        size: size,
      );
      final r = _read(tester, find.byType(AdvertiseScreen));

      expect(r.headers, contains('Advertise'));
      expect(r.buttons, ['Back', 'Not available yet']);
      expect(r.tappable, ['Back']);
    });

    shellsTest('Advertise with the address set, $dp: Back and Email us', (
      tester,
    ) async {
      final before = kAdvertisingContactEmail;
      kAdvertisingContactEmail = 'comingsoon@dzeroth.com';
      addTearDown(() => kAdvertisingContactEmail = before);
      await pumpShellsApp(
        tester,
        location: AppRouter.advertisePath,
        size: size,
      );
      final r = _read(tester, find.byType(AdvertiseScreen));

      expect(r.buttons, unorderedEquals(['Back', 'Email us']));
      expect(r.tappable, unorderedEquals(['Back', 'Email us']));
    });

    shellsTest('Calls, $dp: headers, Back and the notification toggle', (
      tester,
    ) async {
      await pumpShellsApp(tester, location: AppRouter.callsPath, size: size);
      final r = _read(tester, find.byType(CallsScreen));

      expect(r.headers, containsAll(['Calls', 'Calls are on the way.']));
      expect(r.buttons, ['Back', 'Notify me when it’s ready']);
      expect(r.tappable, ['Back', 'Notify me when it’s ready']);
    });

    shellsTest('Premium pop-up, $dp: title header, cards once, only Close', (
      tester,
    ) async {
      final app = await pumpShellsApp(tester, size: size);
      app.router.router.push(AppRouter.premiumPath, extra: kShellPushExtra);
      await tester.pumpAndSettle();
      final r = _read(tester, find.byType(PremiumDialog));

      expect(
        r.headers.first,
        width < AppBreakpoints.mobile
            ? 'More plans. Less noise.'
            : 'Subscriptions',
      );
      expect(r.buttons, ['Close']);
      expect(r.tappable, ['Close']);
      for (final benefit
          in width < AppBreakpoints.mobile
              ? ['280 characters', 'Article publishing']
              : ['280 characters', 'article publishing']) {
        expect(find.bySemanticsLabel(RegExp(benefit)), findsOneWidget);
      }
    });
  }
}
