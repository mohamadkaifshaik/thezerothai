import 'package:dzeroth/shared/widgets/primitives/buttons/app_text_action.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_section_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/geometry.dart';

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) => MaterialApp(
  theme: buildAppTheme(brightness: brightness),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  group('AppSectionHeader', () {
    testWidgets('announces the title as a header', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(const AppSectionHeader(title: 'Your posts')),
      );

      expect(
        tester.getSemantics(find.text('Your posts')),
        matchesSemantics(label: 'Your posts', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('action calls back and is at least 48 dp tall', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          AppSectionHeader(
            title: 'Your posts',
            actionLabel: 'View all',
            onAction: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('View all'));
      expect(taps, 1);
      expectMinTarget(tester, find.byType(AppTextAction));
    });

    testWidgets('has no action without one', (tester) async {
      await tester.pumpWidget(
        _host(const AppSectionHeader(title: 'Your posts')),
      );
      expect(find.byType(AppTextAction), findsNothing);
    });

    testWidgets('a long title and action at 2.0 scale and 320 dp '
        'do not overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _host(
            AppSectionHeader(
              title: 'A rather long section title that needs to wrap',
              actionLabel: 'View everything',
              onAction: () {},
            ),
            brightness: brightness,
            textScale: 2,
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('can be built with const', (tester) async {
      // Compiles only while the constructor stays const.
      const header = AppSectionHeader(title: 'const');
      await tester.pumpWidget(_host(header));
      expect(find.text('const'), findsOneWidget);
    });
  });
}
