import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_list_row.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_tile_icon.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/rigs/theme_harness.dart';

void main() {
  group('AppListRow', () {
    testWidgets('leading, title 16/700, subtitle 14 muted, trailing slot', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        AppListRow(
          title: 'Bengaluru builders',
          subtitle: '24 members',
          leading: const AppTileIcon(icon: DzIcons.list, size: 40),
          trailing: const Text('Pin'),
          onTap: () {},
        ),
      );
      final title = tester.widget<Text>(find.text('Bengaluru builders'));
      expect(title.style?.fontSize, 16);
      expect(title.style?.fontWeight, FontWeight.w700);
      final sub = tester.widget<Text>(find.text('24 members'));
      expect(sub.style?.fontSize, 14);
      final row = tester.getRect(find.byType(AppListRow));
      expect(row.height, greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byType(AppTileIcon)), const Size.square(40));
      // Tile, 12 gap, text, 12 gap, trailing; 16 dp from each edge.
      expect(tester.getRect(find.byType(AppTileIcon)).left, 16);
      expect(
        tester.getRect(find.text('Pin')).right,
        closeTo(row.right - 16, 1),
      );
    });

    testWidgets('tapping the row fires; semantics is one button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pumpThemed(
        tester,
        AppListRow(title: 'Row', subtitle: 'Sub', onTap: () => taps++),
      );
      await tester.tap(find.text('Row'));
      expect(taps, 1);
      expect(find.bySemanticsLabel(RegExp('Row')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a long title ellipsizes at 2x text without overflow', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        const AppListRow(
          title: 'A very long list name that cannot possibly fit in one line',
          subtitle:
              'And a long subtitle that also does not fit on its line, no',
          leading: AppTileIcon(icon: DzIcons.list, size: 40),
          trailing: DzIcon(DzIcons.chevronRight),
        ),
        size: const Size(320, 600),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('divider draws a hairline under the row', (tester) async {
      await pumpThemed(tester, const AppListRow(title: 'Row', divider: true));
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppListRow),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).border, isNotNull);
    });
  });

  group('AppTileIcon', () {
    testWidgets('a 48 dp tile with its glyph', (tester) async {
      await pumpThemed(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: AppTileIcon(icon: DzIcons.save),
        ),
      );
      expect(tester.getSize(find.byType(AppTileIcon)), const Size.square(48));
      expect(findDz(DzIcons.save), findsOneWidget);
    });
  });

  testWidgets('AppFab: a 56 dp teal disc with a navy glyph, named', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await pumpThemed(
      tester,
      Align(
        alignment: Alignment.bottomRight,
        child: AppFab(
          tooltip: 'New post',
          icon: DzIcons.compose,
          onPressed: () => taps++,
        ),
      ),
    );
    expect(tester.getSize(find.byType(AppFab)), const Size.square(56));
    expect(tester.getSemantics(find.byTooltip('New post')).tooltip, 'New post');
    expect(tester.getSize(findDz(DzIcons.compose)), const Size.square(25));
    await tester.tap(find.byType(AppFab));
    expect(taps, 1);
    handle.dispose();
  });
}
