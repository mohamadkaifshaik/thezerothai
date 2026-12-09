import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_gradient_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_list_row.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_round_action.dart';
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
          leading: const AppTileIcon.dz(dzIcon: DzIcons.list),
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
          leading: AppTileIcon.dz(dzIcon: DzIcons.list),
          trailing: Icon(Icons.chevron_right),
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

  group('AppTileIcon.dz', () {
    testWidgets('40 dp, radius 12, teal tint behind the stroke icon', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: AppTileIcon.dz(dzIcon: DzIcons.gear),
        ),
      );
      expect(tester.getSize(find.byType(AppTileIcon)), const Size.square(40));
      final box = tester.widget<Container>(find.byType(Container).first);
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(12));
      expect(
        decoration.color,
        AppColors.light.accentText.withValues(alpha: AppTileIcon.tintAlpha),
      );
      expect(findDz(DzIcons.gear), findsOneWidget);
    });

    testWidgets('the Material tile is unchanged (48 dp, radius 14)', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: AppTileIcon(icon: Icons.bookmark),
        ),
      );
      expect(tester.getSize(find.byType(AppTileIcon)), const Size.square(48));
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
    });
  });

  group('AppGradientFab', () {
    testWidgets('58 dp teal disc with the design shadow and a navy glyph', (
      tester,
    ) async {
      var taps = 0;
      await pumpThemed(
        tester,
        Align(
          alignment: Alignment.bottomRight,
          child: AppGradientFab(
            tooltip: 'New post',
            dzIcon: DzIcons.compose,
            onPressed: () => taps++,
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(AppGradientFab)),
        const Size.square(58),
      );
      final decorated = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppGradientFab),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final shape = decorated.decoration as ShapeDecoration;
      expect(shape.color, AppPalette.tealElectric);
      expect(shape.shadows, AppShadows.fab);
      expect(dzIconOf(tester, DzIcons.compose).color, AppPalette.navy);
      await tester.tap(find.byType(AppGradientFab));
      expect(taps, 1);
    });

    testWidgets(
      'named for assistive technology; a Material glyph still works',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpThemed(
          tester,
          AppGradientFab(
            tooltip: 'New message',
            icon: Icons.add,
            onPressed: () {},
          ),
        );
        expect(find.bySemanticsLabel('New message'), findsOneWidget);
        expect(find.byIcon(Icons.add), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets('pressing shrinks it, not under reduce motion', (tester) async {
      await pumpThemed(
        tester,
        AppGradientFab(
          tooltip: 'New post',
          dzIcon: DzIcons.compose,
          onPressed: () {},
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AppGradientFab)),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        tester.getSize(find.byType(DzIcon)).width,
        24,
        reason: 'layout size is stable',
      );
      expect(
        tester
            .widget<AnimatedScale>(
              find
                  .descendant(
                    of: find.byType(AppGradientFab),
                    matching: find.byType(AnimatedScale),
                  )
                  .first,
            )
            .scale,
        lessThan(1),
        reason: 'scaled down while pressed',
      );
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('AppRoundAction', () {
    testWidgets('named, 44 dp drawn with a 48 dp tap area and node, dims when '
        'disabled', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpThemed(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: AppRoundAction(
            icon: DzIcons.gear,
            tooltip: 'Settings',
            onPressed: null,
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(AppRoundAction)),
        const Size.square(44),
      );
      expect(
        tapAreaOf(tester, findDz(DzIcons.gear)).size,
        const Size.square(AppSpacing.minTapTarget),
      );
      expect(find.bySemanticsLabel('Settings'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Settings')).rect.size,
        const Size.square(AppSpacing.minTapTarget),
      );
      expect(dzIconOf(tester, DzIcons.gear).color!.a, lessThan(1));
      handle.dispose();
    });

    testWidgets('a tap 1.5 dp outside the disc still fires', (tester) async {
      var taps = 0;
      await pumpThemed(
        tester,
        // Centred: the ring above the disc must be on screen.
        Center(
          child: AppRoundAction(
            icon: DzIcons.gear,
            tooltip: 'Settings',
            onPressed: () => taps++,
          ),
        ),
      );
      final disc = tester.getRect(find.byType(AppRoundAction));
      await tester.tapAt(disc.topCenter - const Offset(0, 1.5));
      await tester.tapAt(disc.centerRight + const Offset(1.5, 0));
      expect(taps, 2);
    });

    testWidgets('dark mode: raised surface, no shadow', (tester) async {
      await pumpThemed(
        tester,
        AppRoundAction(
          icon: DzIcons.gear,
          tooltip: 'Settings',
          onPressed: () {},
        ),
        brightness: Brightness.dark,
      );
      final decorated = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppRoundAction),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((decorated.decoration as ShapeDecoration).shadows, isNull);
    });
  });
}
