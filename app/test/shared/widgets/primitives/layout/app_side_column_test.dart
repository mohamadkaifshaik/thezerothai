import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/theme_harness.dart';

void main() {
  Widget column({List<Widget> sections = const []}) =>
      AppSideColumn(
        sections: sections,
        links: [AppSideLink(label: 'Settings', onTap: () {})],
      );

  testWidgets('the sections in order, then the links', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      column(
        sections: const [Text('first'), Text('second')],
      ),
      size: const Size(350, 800),
    );

    final first = tester.getTopLeft(find.text('first')).dy;
    final second = tester.getTopLeft(find.text('second')).dy;
    final links = tester.getTopLeft(find.text('Settings')).dy;
    expect(first, lessThan(second));
    expect(second, lessThan(links));
  });

  testWidgets('without sections only the links show', (tester) async {
    await pumpThemed(tester, column(), size: const Size(350, 800));

    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(InkWell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
