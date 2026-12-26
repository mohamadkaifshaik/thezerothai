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
                      label: 'Views',
                      value: '1.2B',
                      change: MetricChange.percent(1234.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InsightsMetricTile(
                      label: 'Likes and replies',
                      value: '999.9M',
                      change: MetricChange.percent(-42.1),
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
    expect(find.text('1235% more'), findsOneWidget);
    final value = tester.getRect(find.text('1.2B'));
    final tile = tester.getRect(find.byType(InsightsMetricTile).first);
    expect(value.right, lessThanOrEqualTo(tile.right));
  });

  testWidgets('a rise takes the accent only when more is good news', (
    tester,
  ) async {
    Color? inkOf(String words) =>
        tester.widget<Text>(find.text(words)).style?.color;
    await _pump(tester);
    final context = tester.element(find.text('1235% more'));
    final accent = context.appColors.accentText;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    expect(inkOf('1235% more'), accent);
    expect(inkOf('42% fewer'), muted);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: InsightsMetricTile(
            label: 'Unfollows',
            value: '4',
            change: MetricChange.count(2),
            goodUp: false,
          ),
        ),
      ),
    );
    expect(inkOf('2 more'), muted);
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

  testWidgets('dark theme at text scale 2.0', (tester) async {
    await _pump(tester, brightness: Brightness.dark, scale: 2);
    expect(tester.takeException(), isNull);
  });
}
