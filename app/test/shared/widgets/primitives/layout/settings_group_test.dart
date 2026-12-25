import 'package:dzeroth/core/icons/dz_icon.dart';
import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/contrast.dart';
import '../../../../support/rigs/theme_harness.dart';

void main() {
  forEachThemeAndWidth(
    'SettingsGroup look: card radius, muted icon and chevron, 48 dp rows, '
    'button semantics',
    (tester, env) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pumpThemed(
        tester,
        SingleChildScrollView(
          child: SettingsGroup(
            title: 'Account',
            rows: [
              SettingsRow(
                icon: Icons.person_outline,
                title: 'Account information and a long second clause',
                subtitle: 'Email, phone and birthday',
                onTap: () => taps++,
              ),
              SettingsRow(
                icon: Icons.logout,
                title: 'Sign out',
                showChevron: false,
                destructive: true,
                onTap: () {},
              ),
            ],
          ),
        ),
        brightness: env.brightness,
        size: env.size,
        textScale: env.textScale,
      );
      expect(tester.takeException(), isNull);

      final colors = env.isDark ? AppColors.dark : AppColors.light;
      final scheme = buildAppTheme(brightness: env.brightness).colorScheme;

      // The card, with a hairline around it.
      final card = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(SettingsGroup),
              matching: find.byType(Material),
            )
            .first,
      );
      final shape = card.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(AppRadius.card));
      expect(shape.side.color, colors.hairline);

      // Muted icon and chevron; what is destructive is red.
      Color? icon(IconData data) =>
          tester.widget<Icon>(find.byIcon(data)).color;
      expect(icon(Icons.person_outline), scheme.onSurfaceVariant);
      expect(icon(Icons.logout), scheme.error);
      expect(
        tester
            .widget<DzIcon>(
              find.byWidgetPredicate(
                (w) => w is DzIcon && w.data == DzIcons.chevronRight,
              ),
            )
            .color,
        scheme.onSurfaceVariant,
      );
      expect(
        contrast(scheme.onSurfaceVariant, colors.selectedRow),
        greaterThanOrEqualTo(4.5),
      );

      // Every tappable row is at least 48 dp tall and one button node.
      for (final row in find.byType(SettingsRow).evaluate()) {
        expect(
          tester.getSize(find.byWidget(row.widget)).height,
          greaterThanOrEqualTo(AppSpacing.minTapTarget),
        );
      }
      expect(
        tester.getSemantics(find.text('Sign out')),
        matchesSemantics(label: 'Sign out', isButton: true, hasTapAction: true),
      );
      await tester.tap(find.byIcon(Icons.person_outline));
      expect(taps, 1);
      handle.dispose();
    },
    widths: kRedesignWidths,
    textScales: kRedesignTextScales,
  );

  testWidgets('one choice of several: a ring, spoken as chosen or not; while '
      'it is saved it cannot be tapped', (tester) async {
    final handle = tester.ensureSemantics();
    final chosen = <String>[];
    Widget group({bool saving = false}) => MaterialApp(
      home: Scaffold(
        body: SettingsGroup(
          title: 'Who can message you',
          icons: false,
          rows: [
            for (final (title, on) in [('Everyone', true), ('Nobody', false)])
              SettingsRow(
                icon: null,
                title: title,
                chosen: on,
                busy: saving && !on,
                onTap: saving ? null : () => chosen.add(title),
              ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(group());
    expect(find.byType(SettingsRing), findsNWidgets(2));
    expect(
      tester.getSemantics(find.text('Everyone')),
      isSemantics(
        label: 'Everyone',
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        isButton: false,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.text('Nobody'));
    expect(chosen, ['Nobody']);

    // The spinner never settles.
    await tester.pumpWidget(group(saving: true));
    expect(find.byType(SettingsRing), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Nobody')),
      isSemantics(
        value: 'Saving',
        hasCheckedState: true,
        isChecked: false,
        hasEnabledState: true,
        isEnabled: false,
      ),
    );
    handle.dispose();
  });
}
