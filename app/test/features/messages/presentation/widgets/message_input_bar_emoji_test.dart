import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/emoji_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/theme_harness.dart';

void main() {
  testWidgets('emoji go in at the caret and are said to the owner', (
    tester,
  ) async {
    final text = TextEditingController(text: 'see you');
    addTearDown(text.dispose);
    final said = <String>[];
    await pumpThemed(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: MessageInputBar(
          controller: text,
          draft: analyzePostDraft(''),
          onChanged: said.add,
          onSubmit: null,
        ),
      ),
    );
    final field = find.byKey(MessageInputBar.fieldKey);
    await tester.tap(field);
    await tester.pump();
    text.selection = const TextSelection.collapsed(offset: 3);

    await tester.tap(find.byTooltip('Add emoji'));
    await tester.pump();
    final panel = tester.widget<EmojiPanel>(find.byType(EmojiPanel));
    panel.onSelected('🎉');
    await tester.pump();
    expect(text.text, 'see🎉 you');
    expect(said, ['see🎉 you']);

    // Back to the words: the keyboard takes the panel's place.
    await tester.tap(find.byTooltip('Show keyboard'));
    await tester.pump();
    expect(find.byType(EmojiPanel), findsNothing);
    expect(find.byTooltip('Add emoji'), findsOneWidget);

    // So does Back.
    await tester.tap(find.byTooltip('Add emoji'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(EmojiPanel), findsNothing);
    await tester.pumpAndSettle();
  });
}
