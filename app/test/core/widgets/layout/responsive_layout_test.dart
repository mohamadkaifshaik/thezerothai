import 'package:dzeroth/core/widgets/layout/responsive_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('ResponsiveGrid', () {
    test('mediaColumns keeps mobile at 3 and scales up on tablet/desktop', () {
      expect(ResponsiveGrid.mediaColumns(360), 3);
      expect(ResponsiveGrid.mediaColumns(599), 3);
      expect(ResponsiveGrid.mediaColumns(600), 4);
      expect(ResponsiveGrid.mediaColumns(840), 4);
      expect(ResponsiveGrid.mediaColumns(1199), 4);
      expect(ResponsiveGrid.mediaColumns(1200), 5);
      expect(ResponsiveGrid.mediaColumns(1600), 5);
    });

    test('cardColumns keeps mobile at 1 and scales to 2 on wide screens', () {
      expect(ResponsiveGrid.cardColumns(390), 1);
      expect(ResponsiveGrid.cardColumns(600), 2);
      expect(ResponsiveGrid.cardColumns(1200), 2);
    });
  });

  group('ResponsiveContext & ResponsiveBuilder', () {
    Future<void> pumpAt(WidgetTester tester, double width, Widget child) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: child));
    }

    testWidgets('selects mobile, tablet, and desktop builders by band', (
      tester,
    ) async {
      final widget = ResponsiveBuilder(
        mobile: (context) => Text(
          'mobile:${context.isMobile}:${context.isWide}',
        ),
        tablet: (context) => Text(
          'tablet:${context.isTablet}:${context.isTabletExpanded}',
        ),
        desktop: (context) => Text(
          'desktop:${context.isDesktop}:${context.isWide}',
        ),
      );

      await pumpAt(tester, 390, widget);
      expect(find.text('mobile:true:false'), findsOneWidget);

      await pumpAt(tester, 744, widget);
      expect(find.text('tablet:true:false'), findsOneWidget);

      await pumpAt(tester, 1024, widget);
      expect(find.text('tablet:true:true'), findsOneWidget);

      await pumpAt(tester, 1280, widget);
      expect(find.text('desktop:true:true'), findsOneWidget);
    });

    testWidgets('falls back cleanly when tablet/desktop builders are omitted', (
      tester,
    ) async {
      final widget = ResponsiveBuilder(
        mobile: (_) => const Text('mobile'),
        tablet: (_) => const Text('tablet'),
      );

      await pumpAt(tester, 1440, widget);
      expect(find.text('tablet'), findsOneWidget);
    });
  });
}
