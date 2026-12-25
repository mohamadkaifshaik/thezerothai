import '../../../support/helpers/geometry.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/user/people_line.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('one button that says who is there and opens them', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: Scaffold(
          body: PeopleLine(
            faces: const [],
            counts: const [(1, 'person', 'people'), (1200, 'fan', 'fans')],
            audience: 'public',
            hint: 'Shows the people',
            onTap: () => opened++,
          ),
        ),
      ),
    );
    final line = find.bySemanticsLabel('1 person, 1.2K fans, public');
    expect(line, findsOneWidget);
    expectMinTarget(tester, line);
    await tester.tap(line);
    expect(opened, 1);
    handle.dispose();
  });
}
