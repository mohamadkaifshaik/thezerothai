import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Batch 4 (dark parity): the surface pairs that used to be light-only
/// literals with ad-hoc dark fallbacks now live on [AppColors]. Light values
/// must stay byte-identical (zero visual change); dark values must be the
/// Navy roles the screens previously fell back to.
void main() {
  test('light pairs keep the original Pearl literals', () {
    const c = AppColors.light;
    expect(c.rule, AppPalette.lightContainerHighest);
    expect(c.controlBorder, AppPostDetail.controlBorderLight);
    expect(c.tealTint, AppThread.highlight);
    expect(c.sunkenFill, AppPalette.lightContainerHigh);
  });

  test('dark pairs resolve to the Navy roles, never a light literal', () {
    const c = AppColors.dark;
    expect(c.rule, AppPalette.hairlineDark);
    expect(c.controlBorder, AppPalette.uiBorderOnDark);
    expect(c.tealTint, AppPalette.darkContainerHigh);
    expect(c.sunkenFill, AppPalette.darkContainer);
    expect(c.rule, isNot(AppColors.light.rule));
    expect(c.tealTint, isNot(AppColors.light.tealTint));
  });

  test('copyWith and lerp carry the new pairs', () {
    final swapped = AppColors.light.copyWith(rule: AppPalette.hairlineDark);
    expect(swapped.rule, AppPalette.hairlineDark);
    expect(swapped.sunkenFill, AppColors.light.sunkenFill);
    final mid = AppColors.light.lerp(AppColors.dark, 1) as AppColors;
    expect(mid.controlBorder, AppColors.dark.controlBorder);
    expect(mid.tealTint, AppColors.dark.tealTint);
  });

  const viewports = <String, Size>{
    '360x800': Size(360, 800),
    '390x844': Size(390, 844),
    '768x1024': Size(768, 1024),
    '1024x768': Size(1024, 768),
    '1440x900': Size(1440, 900),
  };
  for (final theme in {'light': appLightTheme, 'dark': appDarkTheme}.entries) {
    for (final vp in viewports.entries) {
      testWidgets('${theme.key} ${vp.key}: AppPostDetail helpers follow the '
          'theme', (tester) async {
        tester.view
          ..physicalSize = vp.value
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        late Color rule;
        late Color border;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme.value,
            home: Builder(
              builder: (context) {
                rule = AppPostDetail.rule(context);
                border = AppPostDetail.controlBorder(context);
                return const Scaffold(body: SizedBox.expand());
              },
            ),
          ),
        );
        final expected = theme.key == 'light'
            ? AppColors.light
            : AppColors.dark;
        expect(rule, expected.rule);
        expect(border, expected.controlBorder);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
