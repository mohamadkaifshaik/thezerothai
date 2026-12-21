import 'dart:io';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/rigs/composer_tablet_rig.dart';

/// The verified tick follows the name it sits after (2026-12-21): as tall
/// as the name's font size (never below 16 dp), growing with the reader's
/// text size, and centred on the name's line, also in rows aligned on the
/// text baseline (the reply screen).
void main() {
  // The real icon font: its glyph's baseline is what sat the tick high
  // (the test font's placeholder glyph has another).
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT'];
    final bytes = await File(
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytes();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  const viewports = <String, Size>{
    '360x800': Size(360, 800),
    '390x844': Size(390, 844),
    '768x1024': Size(768, 1024),
    '1024x768': Size(1024, 768),
    '1440x900': Size(1440, 900),
  };

  Rect tickOf(WidgetTester tester, Finder badge) => tester.getRect(
    find.descendant(of: badge, matching: find.byIcon(Icons.verified)),
  );

  Future<void> pumpIn(
    WidgetTester tester,
    Widget child, {
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );
  }

  group('size follows the name', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final fontSize in [15.0, 17.0, 20.0, 22.0, 26.0, 30.0]) {
        testWidgets('a $fontSize sp name in a row at x$scale', (tester) async {
          final style = TextStyle(fontSize: fontSize);
          await pumpIn(
            tester,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Kaif Shaik', style: style),
                VerifiedBadge(kind: VerifiedKind.person, nameStyle: style),
              ],
            ),
            textScale: scale,
          );
          // A row's tick stops growing past 1.5x (the name does not).
          final rowScale = scale > VerifiedBadge.maxTextScale
              ? VerifiedBadge.maxTextScale
              : scale;
          final shown = fontSize * rowScale;
          expect(
            tickOf(tester, find.byType(VerifiedBadge)).height,
            moreOrLessEquals(shown < 16 ? 16 : shown, epsilon: 0.01),
          );
        });

        testWidgets('a $fontSize sp name with the tick in its text at '
            'x$scale', (tester) async {
          final style = TextStyle(fontSize: fontSize);
          await pumpIn(
            tester,
            Text.rich(
              TextSpan(
                style: style,
                children: [
                  const TextSpan(text: 'Kaif Shaik '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: VerifiedBadge(
                      kind: VerifiedKind.brand,
                      nameStyle: style,
                      inTextSpan: true,
                    ),
                  ),
                ],
              ),
            ),
            textScale: scale,
          );
          // The span scales its child once, with the text.
          final base = fontSize < 16 ? 16 : fontSize;
          expect(
            tickOf(tester, find.byType(VerifiedBadge)).height,
            moreOrLessEquals(base * scale, epsilon: 0.01),
          );
        });
      }
    }

    testWidgets('without a name style the tick keeps 16 dp', (tester) async {
      await pumpIn(
        tester,
        const VerifiedBadge(kind: VerifiedKind.person),
        textScale: 1.3,
      );
      expect(tickOf(tester, find.byType(VerifiedBadge)).height, 16);
    });
  });

  group('centred on a baseline row', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('onBaseline centres the tick on the line at x$scale', (
        tester,
      ) async {
        const style = TextStyle(fontSize: 15, height: 1.4);
        await pumpIn(
          tester,
          const Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Kaif Shaik', style: style),
              VerifiedBadge(
                kind: VerifiedKind.person,
                nameStyle: style,
                onBaseline: true,
              ),
            ],
          ),
          textScale: scale,
        );
        final name = tester.getRect(find.text('Kaif Shaik'));
        final tick = tickOf(tester, find.byType(VerifiedBadge));
        expect(tick.center.dy, moreOrLessEquals(name.center.dy, epsilon: 1));
      });
    }
  });

  group('the reply screen', () {
    for (final vp in viewports.entries) {
      for (final scale in [1.0, 1.3]) {
        for (final brand in [false, true]) {
          testWidgets('${vp.key} x$scale ${brand ? 'brand' : 'Plus'}: the '
              "tick sits on the name's line at the name's size", (
            tester,
          ) async {
            final rig = ComposerTabletRig();
            rig.parent.post.author = common.AuthorSnapshot(
              userId: 'u2',
              handle: 'bob',
              displayName: 'Bob Builder',
              verified: brand,
              subscriptionVerified: !brand,
            );
            await rig.pump(
              tester,
              width: vp.value.width,
              height: vp.value.height,
              textScale: scale,
            );
            await rig.push(
              tester,
              AppRouter.composeReplyPath(rig.parent.post.postId),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final badges = find.byType(VerifiedBadge);
            expect(badges, findsWidgets);
            var checked = 0;
            for (final element in badges.evaluate()) {
              final badge = find.byWidget(element.widget);
              final row = find.ancestor(of: badge, matching: find.byType(Row));
              final name = find.descendant(
                of: row.first,
                matching: find.text('Bob Builder'),
              );
              if (name.evaluate().isEmpty) continue;
              final nameRect = tester.getRect(name.first);
              final tick = tickOf(tester, badge.first);
              expect(
                tick.center.dy,
                moreOrLessEquals(nameRect.center.dy, epsilon: 1),
                reason: 'tick centred on the name',
              );
              final text = tester.widget<Text>(name.first);
              final fontSize = DefaultTextStyle.of(tester.element(name.first))
                  .style
                  .merge(text.style)
                  .fontSize!;
              final shown = fontSize * scale;
              expect(
                tick.height,
                moreOrLessEquals(shown < 16 ? 16 : shown, epsilon: 0.01),
              );
              checked++;
            }
            expect(checked, greaterThan(0));
          });
        }
      }
    }
  });
}
