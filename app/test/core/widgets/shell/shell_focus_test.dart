import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/layout/app_focus_reveal.dart';
import 'package:dzeroth/core/widgets/layout/responsive_scaffold.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/shell_fab.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_ink_well.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A phone with a keyboard: what Tab moves to must not be under the floating
// bar, nor under the round button beside it.

const _rows = 14;

void main() {
  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        builder: (_, child) => AppFocusReveal(child: child!),
        home: ResponsiveScaffold(
          selectedIndex: 0,
          onDestinationSelected: (_) {},
          destinations: const [
            AppNavDestination(icon: DzIcons.home, label: 'Home'),
            AppNavDestination(icon: DzIcons.search, label: 'Explore'),
          ],
          fab: ShellFabAction(
            tooltip: 'New thing',
            icon: DzIcons.plus,
            onPressed: () {},
          ),
          // The shell's pages are in a navigator of their own.
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => Material(
                child: ListView(
                  children: [
                    for (var i = 0; i < _rows; i++)
                      SizedBox(
                        height: 80,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: AppInkWell(
                            onTap: () {},
                            child: SizedBox.square(
                              dimension: 44,
                              child: Text('$i'),
                            ),
                          ),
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
    await tester.pump();
  }

  Future<void> tab(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
  }

  double barOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byType(AppFloatingBottomBar),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  Rect focused() => FocusManager.instance.primaryFocus!.rect;

  testWidgets('no control in the page ends under the button', (tester) async {
    await pump(tester);
    for (var i = 0; i < _rows; i++) {
      await tab(tester);
      expect(focused().size, const Size.square(44), reason: 'row $i');
      expect(
        focused().overlaps(tester.getRect(find.byTooltip('New thing'))),
        isFalse,
        reason: 'row $i',
      );
    }
  });

  testWidgets('the bar is back when Tab gets to it', (tester) async {
    await pump(tester);
    for (var i = 0; i < _rows; i++) {
      await tab(tester);
    }
    expect(barOpacity(tester), 0, reason: 'away for the last row');
    await tab(tester);
    expect(focused().size, isNot(const Size.square(44)));
    expect(barOpacity(tester), 1);
  });
}
