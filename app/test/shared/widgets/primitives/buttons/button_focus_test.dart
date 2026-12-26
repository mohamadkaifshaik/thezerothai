import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_icon_button.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_more_button.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_text_action.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/contrast.dart';

/// The keyboard focus of the shared buttons is seen: pixels that stand out
/// from what was there before by 3:1 (WCAG 1.4.11), in both themes. Measured
/// on the drawn picture, so an overlay that vanishes on its own fill fails.
void main() {
  final picture = GlobalKey();

  Future<ByteData> shoot(WidgetTester tester) async => (await tester.runAsync(
    () async {
      final boundary =
          picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return bytes;
    },
  ))!;

  Color pixel(ByteData d, int i) => Color.fromARGB(
    d.getUint8(i + 3),
    d.getUint8(i),
    d.getUint8(i + 1),
    d.getUint8(i + 2),
  );

  /// The pixels that changed by at least 3:1.
  int seen(ByteData a, ByteData b) {
    var count = 0;
    for (var i = 0; i < math.min(a.lengthInBytes, b.lengthInBytes); i += 4) {
      final before = pixel(a, i), after = pixel(b, i);
      if (before != after && contrast(before, after) >= 3) count++;
    }
    return count;
  }

  Widget host(ThemeData theme, Widget child) => MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Center(
        child: RepaintBoundary(
          key: picture,
          child: ColoredBox(
            color: theme.colorScheme.surface,
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ),
    ),
  );

  final buttons = <String, Widget>{
    for (final variant in AppButtonVariant.values)
      'a ${variant.name} pill': AppPillButton(
        label: 'Save',
        variant: variant,
        onPressed: () {},
      ),
    'an icon button': AppIconButton(
      icon: DzIcons.back,
      tooltip: 'Back',
      onPressed: () {},
    ),
    'a More button': AppMoreButton<int>(
      tooltip: 'More',
      onSelected: (_) {},
      itemBuilder: (_) => const [],
    ),
    'the floating button': AppFab(
      icon: DzIcons.plus,
      tooltip: 'New post',
      onPressed: () {},
    ),
    'a text action': AppTextAction(label: 'See all', onPressed: () {}),
  };

  for (final brightness in Brightness.values) {
    for (final MapEntry(key: name, value: button) in buttons.entries) {
      testWidgets('$name shows its keyboard focus (${brightness.name})', (
        tester,
      ) async {
        await tester.pumpWidget(
          host(buildAppTheme(brightness: brightness), button),
        );
        final size = tester.getSize(find.byKey(picture));
        final before = await shoot(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        // At least the outline of a small button, one pixel wide.
        expect(seen(before, await shoot(tester)), greaterThan(80));
        expect(tester.getSize(find.byKey(picture)), size);

        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        expect(seen(before, await shoot(tester)), 0);
      });
    }
  }

  testWidgets('a button that takes the focus on a touch screen shows no '
      'keyboard focus', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    Widget dialog({required bool autofocus}) => host(
      buildAppTheme(brightness: Brightness.light),
      AppPillButton(
        key: ValueKey(autofocus),
        label: 'Cancel',
        autofocus: autofocus,
        onPressed: () {},
      ),
    );
    await tester.pumpWidget(dialog(autofocus: false));
    final before = await shoot(tester);
    await tester.pumpWidget(dialog(autofocus: true));
    await tester.pumpAndSettle();
    expect(seen(before, await shoot(tester)), 0);
  });
}
