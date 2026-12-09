import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/helpers/verified_ticks.dart';

void main() {
  Widget column({List<Widget> sections = const []}) => AppSideColumn(
    profile: AppSideProfile(
      displayName: 'Alice A',
      handle: 'alice',
      avatarUrl: '',
      onTap: () {},
    ),
    sections: sections,
    links: [
      AppSideLink(
        icon: Icons.settings_outlined,
        label: 'Settings',
        onTap: () {},
      ),
    ],
  );

  testWidgets('sections sit between the profile card and the links, in '
      'order', (tester) async {
    await pumpThemed(
      tester,
      column(sections: const [Text('first'), Text('second')]),
      size: const Size(350, 800),
    );

    final profile = tester.getTopLeft(find.text('@alice')).dy;
    final first = tester.getTopLeft(find.text('first')).dy;
    final second = tester.getTopLeft(find.text('second')).dy;
    final links = tester.getTopLeft(find.text('Settings')).dy;
    expect(profile, lessThan(first));
    expect(first, lessThan(second));
    expect(second, lessThan(links));
  });

  testWidgets('without sections the column is as before', (tester) async {
    await pumpThemed(tester, column(), size: const Size(350, 800));

    expect(find.text('@alice'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('your own tick', () {
    AppSideProfile own({
      String name = 'Alice A',
      bool brand = false,
      bool subscriber = false,
      VoidCallback? onTap,
    }) => AppSideProfile(
      displayName: name,
      handle: 'alice',
      avatarUrl: '',
      onTap: onTap ?? () {},
      verified: brand,
      subscriptionVerified: subscriber,
    );

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets('the card: ${tickCaseName(brand, subscriber, kind)}, '
          'said once after the name', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpThemed(
          tester,
          AppSideProfileCard(
            profile: own(brand: brand, subscriber: subscriber),
          ),
          size: const Size(350, 800),
        );

        expect(shownTick(tester), kind);
        final label = kind == null
            ? 'Your profile, Alice A, @alice'
            : 'Your profile, Alice A, ${kind.label}, @alice';
        expect(find.bySemanticsLabel(label), findsOneWidget);
        if (kind != null) {
          expectTickAfterName(tester, find.text('Alice A'), 350);
        }
        semantics.dispose();
      });
    }

    testWidgets('without a display name the tick follows the handle', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpThemed(
        tester,
        AppSideProfileCard(profile: own(name: '', subscriber: true)),
        size: const Size(350, 800),
      );

      expect(shownTick(tester), VerifiedKind.person);
      expect(
        find.bySemanticsLabel('Your profile, @alice, Verified subscriber'),
        findsOneWidget,
      );
      expectTickAfterName(tester, find.text('@alice'), 350);
      semantics.dispose();
    });

    testWidgets('a tap on the tick opens its sheet, not the profile', (
      tester,
    ) async {
      var opened = 0;
      await pumpThemed(
        tester,
        AppSideProfileCard(profile: own(brand: true, onTap: () => opened++)),
        size: const Size(350, 800),
      );

      await tester.tap(find.byType(VerifiedBadge));
      await tester.pumpAndSettle();

      expect(opened, 0);
      expect(find.byType(VerifiedSheet), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a long name ellipsizes and the tick stays at 350dp, '
          'text x$scale', (tester) async {
        const long =
            'A very long display name that would fill the whole card and more';
        await pumpThemed(
          tester,
          AppSideColumn(
            profile: own(name: long, subscriber: true),
            links: const [],
          ),
          size: const Size(350, 800),
          textScale: scale,
        );

        expectNoOverflow(tester);
        expectTickAfterName(tester, find.text(long), 350);
      });
    }
  });
}
