import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/theme_harness.dart';

void main() {
  Widget column({List<Widget> sections = const [], Widget? header}) =>
      AppSideColumn(
        header: header,
        sections: sections,
        links: [
          AppSideLink(
            icon: Icons.settings_outlined,
            label: 'Settings',
            onTap: () {},
          ),
        ],
      );

  testWidgets('the header, then the sections in order, then the links', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      column(
        header: const Text('search'),
        sections: const [Text('first'), Text('second')],
      ),
      size: const Size(350, 800),
    );

    final header = tester.getTopLeft(find.text('search')).dy;
    final first = tester.getTopLeft(find.text('first')).dy;
    final second = tester.getTopLeft(find.text('second')).dy;
    final links = tester.getTopLeft(find.text('Settings')).dy;
    expect(header, lessThan(first));
    expect(first, lessThan(second));
    expect(second, lessThan(links));
  });

  // Roadmap P1-8 (W4): the rail's account chip is the viewer's entry; the
  // column no longer repeats it as a card.
  testWidgets('without sections only the links show', (tester) async {
    await pumpThemed(tester, column(), size: const Size(350, 800));

    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(InkWell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
