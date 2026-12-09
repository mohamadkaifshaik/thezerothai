import 'dart:math' as math;

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/rigs/theme_harness.dart';

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) => MaterialApp(
  theme: buildAppTheme(brightness: brightness),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: Center(child: child)),
  ),
);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  // Real font metrics only when baselines are being checked or made.
  setUpAll(() async {
    if (goldensEnabled) await loadAppFonts();
  });

  group('AppPillButton', () {
    testWidgets('renders in dark and light', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _host(
            AppPillButton(label: 'Post', onPressed: () {}),
            brightness: brightness,
          ),
        );
        expect(find.text('Post'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('taps work when enabled', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(AppPillButton(label: 'Post', onPressed: () => taps++)),
      );

      await tester.tap(find.byType(AppPillButton));
      expect(taps, 1);
    });

    testWidgets('ignores taps when busy, and shows progress', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          AppPillButton(label: 'Post', busy: true, onPressed: () => taps++),
        ),
      );

      await tester.tap(find.byType(AppPillButton));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('ignores taps when onPressed is null', (tester) async {
      await tester.pumpWidget(
        _host(const AppPillButton(label: 'Post', onPressed: null)),
      );

      await tester.tap(find.byType(AppPillButton));
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('announces its label exactly once, as a button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(AppPillButton(label: 'Post', onPressed: () {})),
      );

      final node = tester.getSemantics(find.byType(AppPillButton));
      expect(node.label, 'Post');
      expect(
        node,
        matchesSemantics(
          label: 'Post',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      expect(find.bySemanticsLabel('Post'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('is announced as a disabled button when busy or null', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final button in [
        const AppPillButton(label: 'Post', onPressed: null),
        AppPillButton(label: 'Post', busy: true, onPressed: () {}),
      ]) {
        await tester.pumpWidget(_host(button));

        expect(
          tester.getSemantics(find.byType(AppPillButton)),
          matchesSemantics(
            label: 'Post',
            isButton: true,
            hasEnabledState: true,
          ),
        );
        expect(find.bySemanticsLabel('Post'), findsOneWidget);
      }
      handle.dispose();
    });

    testWidgets('busySemanticsLabel is announced, as a live region, only '
        'while busy; the visible text stays', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          AppPillButton(
            label: 'Reply',
            busySemanticsLabel: 'Sending reply',
            onPressed: () {},
          ),
        ),
      );
      expect(find.bySemanticsLabel('Reply'), findsOneWidget);
      expect(find.bySemanticsLabel('Sending reply'), findsNothing);

      await tester.pumpWidget(
        _host(
          AppPillButton(
            label: 'Reply',
            busy: true,
            busySemanticsLabel: 'Sending reply',
            onPressed: () {},
          ),
        ),
      );
      expect(find.bySemanticsLabel('Sending reply'), findsOneWidget);
      expect(find.bySemanticsLabel('Reply'), findsNothing);
      expect(
        tester.getSemantics(find.byType(AppPillButton)),
        isSemantics(label: 'Sending reply', isButton: true, isLiveRegion: true),
      );
      expect(find.text('Reply'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without busySemanticsLabel a busy button is not a live '
        'region', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(AppPillButton(label: 'Post', busy: true, onPressed: () {})),
      );
      expect(
        tester.getSemantics(find.byType(AppPillButton)),
        isNot(isSemantics(isLiveRegion: true)),
      );
      handle.dispose();
    });

    testWidgets('meets the minimum tap target, even with a short label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(AppPillButton(label: 'Go', onPressed: () {})),
      );

      final size = tester.getSize(find.byType(AppPillButton));
      expect(size.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
      expect(size.width, greaterThanOrEqualTo(AppSpacing.minTapTarget));
    });

    testWidgets('the strong pill label is readable on its fill (>= 4.5:1), '
        'enabled in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        final colors = buildAppTheme(brightness: brightness)
            .extension<AppColors>()!;
        expect(
          _contrast(colors.strongPillLabel, colors.strongPillFill),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness strong pill',
        );
      }
    });

    testWidgets('is the inverse pill: light on dark, dark on light, flat '
        '(no gradient)', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _host(
            AppPillButton(
              label: 'Post',
              variant: AppButtonVariant.navy,
              onPressed: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle(); // the theme change animates
        final ink = tester.widget<Ink>(find.byType(Ink));
        final decoration = ink.decoration! as BoxDecoration;
        expect(decoration.gradient, isNull, reason: '$brightness');
        expect(
          decoration.color,
          brightness == Brightness.dark ? AppPalette.pearl : AppPalette.navy,
        );
      }
    });

    testWidgets('disabled and busy show the flat disabled fill', (
      tester,
    ) async {
      final colors = buildAppTheme(brightness: Brightness.dark)
          .extension<AppColors>()!;
      for (final button in [
        const AppPillButton(label: 'Post', onPressed: null),
        AppPillButton(label: 'Post', busy: true, onPressed: () {}),
      ]) {
        await tester.pumpWidget(_host(button));
        final ink = tester.widget<Ink>(find.byType(Ink));
        expect(
          (ink.decoration! as BoxDecoration).color,
          colors.disabledPillFill,
        );
      }
    });

    testWidgets('compact draws a 36dp pill inside a 48dp tap target', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(AppPillButton(label: 'Post', compact: true, onPressed: () {})),
      );

      expect(
        tester.getSize(find.byType(AppPillButton)).height,
        AppSpacing.minTapTarget,
      );
      expect(tester.getSize(find.byType(Ink)).height, AppSize.pillCompact);
    });

    testWidgets('the regular pill fills the width a form gives it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: AppPillButton(label: 'Continue', onPressed: () {}),
          ),
        ),
      );

      expect(tester.getSize(find.byType(Ink)).width, 300);
      expect(tester.getSize(find.byType(Ink)).height, AppSpacing.minTapTarget);
    });

    testWidgets('long label with icon at 2.0 scale and 320 dp does not '
        'overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final brightness in Brightness.values) {
        for (final busy in [false, true]) {
          await tester.pumpWidget(
            _host(
              SizedBox(
                width: 280,
                child: AppPillButton(
                  label: 'Post to everyone who follows you',
                  icon: Icons.send,
                  busy: busy,
                  onPressed: () {},
                ),
              ),
              brightness: brightness,
              textScale: 2,
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('can be built with const', (tester) async {
      // Compiles only while the constructor stays const.
      const button = AppPillButton(
        label: 'const',
        icon: Icons.send,
        onPressed: null,
      );
      await tester.pumpWidget(_host(button));
      expect(find.text('const'), findsOneWidget);
    });

    testWidgets('the glow is static: it stays under reduced motion', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        AppPillButton(label: 'Post', onPressed: () {}),
        disableAnimations: true,
      );
      final d =
          tester.widget<Ink>(find.byType(Ink)).decoration! as BoxDecoration;
      expect(d.boxShadow, AppShadows.primaryGlow);
      expect(d.gradient, AppGradients.primaryButton);
    });

    testWidgets('singleLine ellipsizes (the form header caps the width)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 120,
            child: AppPillButton(
              label: 'Schedule everything',
              singleLine: true,
              onPressed: () {},
            ),
          ),
          textScale: 2,
        ),
      );
      final text = tester.widget<Text>(find.text('Schedule everything'));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    test('default variant is primary and size is regular', () {
      const b = AppPillButton(label: 'x', onPressed: null);
      expect(b.variant, AppButtonVariant.primary);
      expect(b.size, AppButtonSize.regular);
    });

    testWidgets('primary paints the gradient and glow; disabled is flat', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(AppPillButton(label: 'Post', onPressed: () {})),
      );
      var d = tester.widget<Ink>(find.byType(Ink)).decoration! as BoxDecoration;
      expect(d.gradient, AppGradients.primaryButton);
      expect(d.boxShadow, AppShadows.primaryGlow);

      await tester.pumpWidget(
        _host(const AppPillButton(label: 'Post', onPressed: null)),
      );
      d = tester.widget<Ink>(find.byType(Ink)).decoration! as BoxDecoration;
      expect(d.gradient, isNull);
      expect(d.color, isNotNull);
    });

    testWidgets('large is 52dp tall', (tester) async {
      await tester.pumpWidget(
        _host(
          AppPillButton(
            label: 'Go',
            size: AppButtonSize.large,
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(Ink)).height, 52);
    });

    test('every variant label pair is >= 4.5:1 in both themes', () {
      for (final brightness in Brightness.values) {
        final theme = buildAppTheme(brightness: brightness);
        final c = theme.extension<AppColors>()!;
        final page = theme.scaffoldBackgroundColor;
        final pairs = <String, double>{
          // Gradient: check the label against both stops.
          for (final (i, stop) in AppGradients.primaryButton.colors.indexed)
            'primary stop $i': _contrast(c.primaryFillLabel, stop),
          'navy': _contrast(c.strongPillLabel, c.strongPillFill),
          'danger': _contrast(c.onDangerFill, c.dangerFill),
          'white': _contrast(AppPalette.navy, AppPalette.white),
          'outline': _contrast(theme.colorScheme.onSurface, page),
          'text': _contrast(c.accentText, page),
          'disabled': _contrast(c.disabledPillLabel, c.disabledPillFill),
        };
        pairs.forEach((name, ratio) {
          expect(ratio, greaterThanOrEqualTo(4.5), reason: '$brightness $name');
        });
        expect(
          _contrast(c.uiBorder, page),
          greaterThanOrEqualTo(3),
          reason: '$brightness outline border',
        );
      }
    });

    testWidgets('danger is the #B42318 fill with a white label', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _host(
            AppPillButton(
              label: 'Delete',
              variant: AppButtonVariant.danger,
              onPressed: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        final d =
            tester.widget<Ink>(find.byType(Ink)).decoration! as BoxDecoration;
        expect(d.color, AppPalette.danger);
        expect(
          tester.widget<Text>(find.text('Delete')).style?.color,
          AppPalette.white,
        );
      }
    });

    testWidgets('busy under reduced motion shows a still arc', (tester) async {
      await pumpThemed(
        tester,
        AppPillButton(label: 'Post', busy: true, onPressed: () {}),
        disableAnimations: true,
      );
      final p = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(p.value, isNotNull);
    });

    for (final variant in AppButtonVariant.values) {
      forEachThemeAndWidth(
        'AppPillButton ${variant.name}: no overflow, 48dp target, label '
        'wraps in a 320dp row',
        (tester, env) async {
          await pumpThemed(
            tester,
            Center(
              child: SizedBox(
                width: 320,
                child: Row(
                  children: [
                    Expanded(
                      child: AppPillButton(
                        label: 'Post to everyone who follows you',
                        icon: Icons.send,
                        variant: variant,
                        onPressed: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
            brightness: env.brightness,
            size: env.size,
            textScale: env.textScale,
          );
          expect(tester.takeException(), isNull);
          final box = tester.getSize(find.byType(AppPillButton));
          expect(box.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
          final label = tester.widget<Text>(
            find.text('Post to everyone who follows you'),
          );
          expect(label.maxLines, isNull);
          expect(label.overflow, isNot(TextOverflow.ellipsis));
          final para = tester.renderObject<RenderParagraph>(
            find.text('Post to everyone who follows you'),
          );
          expect(para.didExceedMaxLines, isFalse);
          if (env.textScale == 2) {
            // It really wrapped: it is taller than one line of text.
            expect(
              para.size.height,
              greaterThan(para.text.style!.fontSize! * 3),
            );
          }
          await expectGolden(
            tester,
            find.byType(AppPillButton),
            'pill_button_${variant.name}',
            env,
          );
        },
        widths: kRedesignWidths,
        textScales: kRedesignTextScales,
        heights: kRedesignHeights,
      );
    }

    forEachThemeAndWidth(
      'AppPillButton compact meets androidTapTargetGuideline',
      (tester, env) async {
        final handle = tester.ensureSemantics();
        await pumpThemed(
          tester,
          Center(
            child: AppPillButton(
              label: 'Save',
              compact: true,
              onPressed: () {},
            ),
          ),
          brightness: env.brightness,
          size: env.size,
          textScale: env.textScale,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        handle.dispose();
      },
      widths: kRedesignWidths,
      textScales: kRedesignTextScales,
      heights: kRedesignHeights,
    );
  });

  group('AppPillButton compact takes a tap anywhere in its 48dp box', () {
    /// Pumps one compact pill and returns its 48dp box and its 36dp pill.
    Future<({Rect box, Rect pill})> pumpPill(
      WidgetTester tester, {
      required VoidCallback? onPressed,
      bool busy = false,
      Widget Function(Widget pill)? around,
    }) async {
      final pill = AppPillButton(
        label: 'Post',
        compact: true,
        busy: busy,
        onPressed: onPressed,
      );
      await tester.pumpWidget(_host(around?.call(pill) ?? pill));
      final box = tester.getRect(find.byType(AppPillButton));
      final ink = tester.getRect(find.byType(Ink));
      // The 36dp pill sits 6dp inside the 48dp box, above and below, and
      // fills its width: the box only adds height.
      expect(box.height, AppSpacing.minTapTarget);
      expect(ink.height, AppSize.pillCompact);
      expect(ink.top - box.top, closeTo(6, 0.01));
      expect(box.bottom - ink.bottom, closeTo(6, 0.01));
      expect(ink.width, box.width);
      return (box: box, pill: ink);
    }

    final inside = <(String, Offset Function(Rect pill))>[
      ('5dp above the top edge', (p) => Offset(p.center.dx, p.top - 5)),
      ('1dp above the top edge', (p) => Offset(p.center.dx, p.top - 1)),
      ('5dp inside the top edge', (p) => Offset(p.center.dx, p.top + 5)),
      ('5dp inside the bottom edge', (p) => Offset(p.center.dx, p.bottom - 5)),
      ('1dp below the bottom edge', (p) => Offset(p.center.dx, p.bottom + 1)),
      ('5dp below the bottom edge', (p) => Offset(p.center.dx, p.bottom + 5)),
      ('the corner of the box', (p) => Offset(p.left + 1, p.top - 5)),
    ];
    for (final (name, at) in inside) {
      testWidgets('a tap $name fires once', (tester) async {
        var taps = 0;
        final r = await pumpPill(tester, onPressed: () => taps++);
        await tester.tapAt(at(r.pill));
        await tester.pumpAndSettle();
        expect(taps, 1);
      });
    }

    final outside = <(String, Offset Function(Rect box))>[
      ('1dp above the box', (b) => Offset(b.center.dx, b.top - 1)),
      ('1dp below the box', (b) => Offset(b.center.dx, b.bottom + 1)),
      ('1dp before the box', (b) => Offset(b.left - 1, b.center.dy)),
      ('1dp after the box', (b) => Offset(b.right + 1, b.center.dy)),
    ];
    for (final (name, at) in outside) {
      testWidgets('a tap $name does nothing', (tester) async {
        var taps = 0;
        final r = await pumpPill(tester, onPressed: () => taps++);
        await tester.tapAt(at(r.box));
        await tester.pumpAndSettle();
        expect(taps, 0);
      });
    }

    testWidgets('a busy pill ignores taps on the pill and in the box', (
      tester,
    ) async {
      var taps = 0;
      final r = await pumpPill(tester, busy: true, onPressed: () => taps++);
      for (final at in [
        r.pill.center,
        Offset(r.pill.center.dx, r.pill.top - 5),
        Offset(r.pill.center.dx, r.pill.bottom + 5),
      ]) {
        await tester.tapAt(at);
        await tester.pump();
      }
      expect(taps, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a disabled pill takes no tap in the box, and leaves it to '
        'nothing around it, as before', (tester) async {
      var outer = 0;
      final r = await pumpPill(
        tester,
        onPressed: null,
        around: (pill) => GestureDetector(onTap: () => outer++, child: pill),
      );
      for (final dy in [r.pill.top - 5, r.pill.bottom + 5]) {
        await tester.tapAt(Offset(r.pill.center.dx, dy));
        await tester.pump();
      }
      expect(outer, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a press in the box lights the pill (pressed highlight)', (
      tester,
    ) async {
      final r = await pumpPill(tester, onPressed: () {});
      List<InkFeature> ink() {
        final controller = Material.of(tester.element(find.byType(InkWell)));
        return ((controller as dynamic).debugInkFeatures
                as List<InkFeature>?) ??
            const <InkFeature>[];
      }

      expect(ink().whereType<InkHighlight>(), isEmpty);
      final gesture = await tester.startGesture(
        Offset(r.pill.center.dx, r.pill.top - 5),
      );
      await tester.pump(const Duration(milliseconds: 100));
      // The highlight is the pill's own InkWell's: its rect is the pill.
      expect(ink().whereType<InkHighlight>(), isNotEmpty);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('semantics: one button node, same label, the 48dp box', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final r = await pumpPill(tester, onPressed: () {});
      expect(find.bySemanticsLabel('Post'), findsOneWidget);
      final node = tester.getSemantics(find.byType(AppPillButton));
      expect(
        node,
        matchesSemantics(
          label: 'Post',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      expect(node.rect.size, r.box.size);
      handle.dispose();
    });

    testWidgets('neighbours in a Wrap keep their own taps (a pill beside and '
        'above a 48dp TextButton, as in the consent cards)', (tester) async {
      var pill = 0;
      var other = 0;
      for (final width in <double>[400, 120]) {
        pill = 0;
        other = 0;
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: width,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppPillButton(
                    label: 'Save',
                    compact: true,
                    onPressed: () => pill++,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, AppSpacing.minTapTarget),
                    ),
                    onPressed: () => other++,
                    child: const Text('Not now'),
                  ),
                ],
              ),
            ),
          ),
        );
        final box = tester.getRect(find.byType(AppPillButton));
        final ink = tester.getRect(find.byType(Ink));
        final next = tester.getRect(find.byType(TextButton));
        final stacked = next.top >= box.bottom;
        expect(stacked, width == 120, reason: 'width $width');
        expect(box.overlaps(next), isFalse);
        // Inside the pill's box, outside the pill: the pill.
        await tester.tapAt(
          stacked
              ? Offset(ink.center.dx, ink.bottom + 5)
              : Offset(ink.right - 1, ink.top - 5),
        );
        await tester.pumpAndSettle();
        expect((pill, other), (1, 0), reason: 'width $width');
        // Just inside the neighbour: the neighbour.
        await tester.tapAt(
          stacked
              ? Offset(next.center.dx, next.top + 1)
              : Offset(next.left + 1, next.center.dy),
        );
        await tester.pumpAndSettle();
        expect((pill, other), (1, 1), reason: 'width $width');
        // The gap between them: neither.
        await tester.tapAt(
          stacked
              ? Offset(ink.center.dx, (box.bottom + next.top) / 2)
              : Offset((box.right + next.left) / 2, ink.top - 5),
        );
        await tester.pumpAndSettle();
        expect((pill, other), (1, 1), reason: 'width $width');
      }
    });
  });
}
