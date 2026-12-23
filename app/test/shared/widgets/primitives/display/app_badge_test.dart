import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/theme_harness.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget _row() => const Align(
  alignment: Alignment.topLeft,
  child: Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      AppUnreadDot(semanticsLabel: 'Unread'),
      AppTintBadge(label: 'Verified creator'),
      AppTintBadge(label: 'Muted', tone: AppTintTone.neutral),
    ],
  ),
);

void main() {
  forEachThemeAndWidth(
    'badges fit, announce their labels and grow with text',
    (tester, env) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(
        tester,
        _row(),
        brightness: env.brightness,
        size: env.size,
        textScale: env.textScale,
      );
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Unread'), findsOneWidget);
      expect(find.bySemanticsLabel('Verified creator'), findsOneWidget);
      expect(
        tester.getSize(find.byType(AppTintBadge).first).height,
        greaterThanOrEqualTo(AppTintBadge.minHeight),
      );
      await expectGolden(tester, find.byType(Scaffold), 'badges', env);
      handle.dispose();
    },
    widths: kRedesignWidths,
    textScales: kRedesignTextScales,
    heights: kRedesignHeights,
  );

  for (final brightness in Brightness.values) {
    final theme = buildAppTheme(brightness: brightness);
    final colors = theme.extension<AppColors>()!;
    final page = theme.colorScheme.surface;
    final name = brightness.name;

    test('tint badge accent label >= 4.5:1 on its tint ($name)', () {
      expect(
        _contrast(colors.accentText, AppTintBadge.accentFill(page)),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('tint badge neutral label >= 4.5:1 ($name)', () {
      expect(
        _contrast(
          colors.secondaryOnRaised,
          theme.colorScheme.surfaceContainerHigh,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('unread dot is >= 3:1 against its ring ($name)', () {
      expect(_contrast(colors.accentText, page), greaterThanOrEqualTo(3));
    });
  }

  testWidgets('the tint badge can exclude its semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(
      tester,
      const AppTintBadge(label: 'Coming soon', excludeSemantics: true),
    );
    expect(find.bySemanticsLabel('Coming soon'), findsNothing);
    handle.dispose();
  });

  testWidgets('the unread dot is an 8dp core inside a 2dp ring', (
    tester,
  ) async {
    await pumpThemed(tester, const AppUnreadDot(semanticsLabel: 'Unread'));
    expect(tester.getSize(find.byType(AppUnreadDot)), const Size(12, 12));
  });
}
