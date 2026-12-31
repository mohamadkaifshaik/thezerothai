import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/states/deferred_page.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/emoji_panel.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart'
    show EmojiPicker;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const colors = EmojiPanelColors(
    background: Colors.white,
    accent: Colors.teal,
    icon: Colors.grey,
    skinTone: Colors.white,
    skinToneIndicator: Colors.grey,
  );

  Future<void> pump(WidgetTester tester, DeferredLibrary library) =>
      tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmojiPanel(
                onSelected: (_) {},
                colors: colors,
                library: library,
              ),
            ),
          ),
        ),
      );

  testWidgets('emoji that failed to load can be asked for again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The first download is cut off, as on a train.
    var loads = 0;
    final library = DeferredLibrary(() async {
      if (++loads == 1) throw StateError('failed to load emoji.part.js');
      await loadEmojiPicker();
    });
    await pump(tester, library);
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPicker), findsNothing);
    expect(tester.getSize(find.byType(EmojiPanel)).height, 280);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(find.byType(EmojiPicker), findsOneWidget);
  });
}
