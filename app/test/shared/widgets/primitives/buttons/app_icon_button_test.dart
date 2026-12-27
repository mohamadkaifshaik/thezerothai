import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_icon_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/theme_harness.dart';

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) => MaterialApp(
  theme: buildAppTheme(brightness: brightness),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: Center(child: child)),
  ),
);

Color? _fill(WidgetTester tester) => tester
    .widget<IconButton>(find.byType(IconButton))
    .style
    ?.backgroundColor
    ?.resolve(<WidgetState>{});

void main() {
  group('AppIconButton', () {
    testWidgets('44 with a 22 glyph and nothing behind it; the 48 around it '
        'takes taps and is its node', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            height: 60,
            child: Center(
              child: AppIconButton(
                icon: DzIcons.plus,
                tooltip: 'Add',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );
      final button = tester.getRect(find.byType(IconButton));
      expect(button.size, const Size.square(44));
      expect(tester.getSize(find.byType(DzIcon)), const Size.square(22));
      expect(_fill(tester), isNull);
      final node = tester.getSemantics(find.byTooltip('Add'));
      expect(node.getSemanticsData().tooltip, 'Add');
      expect(node.rect.size.shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(find.byType(IconButton));
      await tester.tapAt(button.topCenter - const Offset(0, 1.5));
      expect(taps, 2);
      handle.dispose();
    });

    testWidgets('on a cover it has a disc of the page colour; over media it '
        'is 48 with a 24 glyph', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _host(
            AppIconButton(
              icon: DzIcons.share,
              tooltip: 'Share',
              onCover: true,
              onPressed: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          _fill(tester),
          buildAppTheme(brightness: brightness).colorScheme.surface,
        );
      }
      await tester.pumpWidget(
        _host(
          AppIconButton(
            icon: DzIcons.plus,
            tooltip: 'Add',
            overMedia: true,
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(IconButton)), const Size.square(48));
      expect(tester.getSize(find.byType(DzIcon)), const Size.square(24));
    });

    testWidgets('a disc of its own colour stays when the button is off', (
      tester,
    ) async {
      const disc = Color(0xFF123456);
      for (final onPressed in <VoidCallback?>[() {}, null]) {
        await pumpThemed(
          tester,
          Center(
            child: AppIconButton(
              icon: DzIcons.more,
              tooltip: 'More',
              background: disc,
              onPressed: onPressed,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final material = tester.widget<Material>(
          find.descendant(
            of: find.byType(IconButton),
            matching: find.byType(Material),
          ),
        );
        expect(material.color, disc);
      }
    });

    forEachThemeAndWidth(
      'AppIconButton meets androidTapTargetGuideline',
      (tester, env) async {
        final handle = tester.ensureSemantics();
        await pumpThemed(
          tester,
          Center(
            child: AppIconButton(
              icon: DzIcons.plus,
              tooltip: 'Add',
              onPressed: () {},
            ),
          ),
          brightness: env.brightness,
          size: env.size,
          textScale: env.textScale,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        expect(tester.takeException(), isNull);
        handle.dispose();
      },
      widths: kRedesignWidths,
      textScales: kRedesignTextScales,
      heights: kRedesignHeights,
    );
  });
}
