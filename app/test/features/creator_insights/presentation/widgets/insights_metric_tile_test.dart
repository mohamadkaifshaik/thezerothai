import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/creator_insights/presentation/widgets/insights_metric_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Phase C, C4: the tile's worst cases. A 1.2B count in a two-column grid on a
// 320dp phone at text scale 2.0, a negative change, right-to-left and dark.
// Any overflow throws a FlutterError, which fails the test.

Future<void> _pump(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  TextDirection direction = TextDirection.ltr,
  double scale = 1,
  bool highlighted = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: brightness),
      home: Directionality(
        textDirection: direction,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(320, 640),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: InsightsMetricTile(
                      label: 'Impressions',
                      value: '1.2B',
                      change: formatChangePct(1234.5),
                      highlighted: highlighted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InsightsMetricTile(
                      label: 'Engagements',
                      value: '999.9M',
                      change: formatChangePct(-42.1),
                      decreased: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('1.2B at 320dp and text scale 2.0 fits without overflow', (
    tester,
  ) async {
    await _pump(tester, scale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('1.2B'), findsOneWidget);
    expect(find.text('+1235%'), findsOneWidget);
    final value = tester.getRect(find.text('1.2B'));
    final tile = tester.getRect(find.byType(InsightsMetricTile).first);
    expect(value.right, lessThanOrEqualTo(tile.right));
  });

  testWidgets('a negative change shows a minus and the error color', (
    tester,
  ) async {
    await _pump(tester);
    final change = tester.widget<Text>(find.text('-42%'));
    final context = tester.element(find.text('-42%'));
    expect(change.style?.color, Theme.of(context).colorScheme.error);
  });

  testWidgets('right-to-left starts the value at the right edge', (
    tester,
  ) async {
    await _pump(tester, direction: TextDirection.rtl, scale: 2);
    expect(tester.takeException(), isNull);
    final tile = tester.getRect(find.byType(InsightsMetricTile).first);
    final value = tester.getRect(find.text('1.2B'));
    expect(tile.right - value.right, lessThan(tile.width / 2));
    expect(value.right, lessThanOrEqualTo(tile.right));
  });

  testWidgets('dark theme, highlighted, at text scale 2.0', (tester) async {
    await _pump(
      tester,
      brightness: Brightness.dark,
      highlighted: true,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    final value = tester.widget<Text>(find.text('1.2B'));
    expect(value.style?.color, AppPalette.white);
  });
}
