import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_ink_well.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_avatar.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_list_row.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/readable_check.dart';
import '../../../../support/helpers/screen_golden.dart';

void main() {
  // The colours are read from the picture: the test font draws blocks.
  setUpAll(loadScreenFonts);

  Future<void> pump(WidgetTester tester, Widget child, {ThemeData? theme}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: theme ?? appLightTheme,
          home: Scaffold(body: Center(child: child)),
        ),
      );

  testWidgets('what can be pressed says that it is a button', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      Column(
        children: [
          AppInkWell(onTap: () {}, child: const Text('Row')),
          AppInkResponse(onTap: () {}, child: const Text('Round')),
          const AppInkWell(child: Text('Off')),
          AppInkWell(link: true, onTap: () {}, child: const Text('Terms')),
        ],
      ),
    );
    expect(
      tester.getSemantics(find.text('Row')),
      matchesSemantics(
        label: 'Row',
        isButton: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Round')).flagsCollection.isButton,
      isTrue,
    );
    expect(
      tester.getSemantics(find.text('Off')).flagsCollection.isButton,
      isFalse,
    );
    final link = tester.getSemantics(find.text('Terms')).flagsCollection;
    expect(link.isLink, isTrue);
    expect(link.isButton, isFalse);
    handle.dispose();
  });

  testWidgets('a row whose text is in pieces has a name', (tester) async {
    await pump(
      tester,
      AppInkWell(
        semanticsLabel: 'Post by Ira',
        onTap: () {},
        child: Text.rich(
          TextSpan(
            text: 'See ',
            children: [
              TextSpan(
                text: '#walks',
                recognizer: TapGestureRecognizer()..onTap = () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(await unspoken(tester), isEmpty);
    expect(find.bySemanticsLabel(RegExp('Post by Ira')), findsOneWidget);
  });

  testWidgets('a list row is one stop, with or without a label of its own', (
    tester,
  ) async {
    for (final label in [null, 'Follow requests, 3 waiting']) {
      await pump(
        tester,
        AppListRow(title: 'Requests', semanticsLabel: label, onTap: () {}),
      );
      expect(await unspoken(tester), isEmpty);
      expect(find.bySemanticsLabel(label ?? 'Requests'), findsOneWidget);
      if (label != null) {
        expect(find.bySemanticsLabel('Requests'), findsNothing);
      }
    }
  });

  testWidgets('initials can be read on any tint they are given', (
    tester,
  ) async {
    for (final tint in [
      ...AppPalette.groupSendersLight,
      ...AppPalette.groupSendersDark,
    ]) {
      await pump(
        tester,
        AppAvatar(url: '', name: 'Ira Menon', radius: 24, fallbackTint: tint),
      );
      await tester.pumpAndSettle();
      expect(await faintInk(tester), isEmpty, reason: '$tint');
    }
  });

  group('the checks themselves', () {
    testWidgets('find faint text and icons, not those that are off', (
      tester,
    ) async {
      await pump(
        tester,
        const Text('Faint', style: TextStyle(color: Color(0xFFBBBBBB))),
      );
      expect(await faintInk(tester), hasLength(1));
      await pump(
        tester,
        Semantics(
          enabled: false,
          child: const Text('Off', style: TextStyle(color: Color(0xFFBBBBBB))),
        ),
      );
      expect(await faintInk(tester), isEmpty);
      await pump(tester, const Text('Clear'));
      expect(await faintInk(tester), isEmpty);
    });

    testWidgets('find a control without a name and one without a role', (
      tester,
    ) async {
      await pump(
        tester,
        Column(
          children: [
            GestureDetector(
              onTap: () {},
              child: const SizedBox.square(dimension: 40),
            ),
            GestureDetector(onTap: () {}, child: const Text('Open')),
          ],
        ),
      );
      expect(await unspoken(tester), hasLength(2));
    });
  });
}
