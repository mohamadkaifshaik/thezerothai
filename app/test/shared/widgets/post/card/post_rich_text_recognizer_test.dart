import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Audit L15: a rebuild must not replace the link's recognizer. One that was
// replaced mid-press dropped the tap.
void main() {
  testWidgets('a rebuild keeps the same recognizer for the same text', (
    tester,
  ) async {
    late StateSetter rebuild;
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return PostRichText(
                text: 'see https://example.com',
                mentions: const [],
                onOpenLink: (_) => opened++,
                onOpenMention: (_, _) {},
                onHashtagTap: (_) {},
              );
            },
          ),
        ),
      ),
    );

    TapGestureRecognizer? linkRecognizer() {
      TapGestureRecognizer? found;
      final rich = tester.widget<RichText>(
        find.descendant(
          of: find.byType(PostRichText),
          matching: find.byType(RichText),
        ),
      );
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
          found = span.recognizer! as TapGestureRecognizer;
          return false;
        }
        return true;
      });
      return found;
    }

    final before = linkRecognizer();
    expect(before, isNotNull);
    rebuild(() {});
    await tester.pump();
    expect(identical(linkRecognizer(), before), isTrue);
    before!.onTap!();
    expect(opened, 1);
  });
}
