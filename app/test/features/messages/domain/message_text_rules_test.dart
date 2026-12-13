import 'package:dzeroth/features/messages/domain/message_text_rules.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/posts/domain/post_text_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Audit PR 3.5: longer encrypted messages within the 4096-byte content cap.
void main() {
  test('a plaintext chat keeps the post grammar', () {
    expect(analyzeMessageDraft('a' * 280).canPost, isTrue);
    expect(analyzeMessageDraft('a' * 281).problem, PostDraftProblem.tooLong);
    expect(
      analyzeMessageDraft(List.filled(11, 'x').join('\n')).problem,
      PostDraftProblem.tooManyLines,
    );
  });

  test('an encrypted chat takes 4,000 characters and 100 lines', () {
    final long = analyzeMessageDraft('a' * 3900, encrypted: true);
    expect(long.canPost, isTrue);
    expect(long.remaining, 100);
    expect(
      analyzeMessageDraft('a' * 4001, encrypted: true).problem,
      PostDraftProblem.tooLong,
    );
    expect(
      analyzeMessageDraft(
        List.filled(100, 'x').join('\n'),
        encrypted: true,
      ).canPost,
      isTrue,
    );
    expect(
      analyzeMessageDraft(
        List.filled(101, 'x').join('\n'),
        encrypted: true,
      ).problem,
      PostDraftProblem.tooManyLines,
    );
  });

  test('many-byte characters stop at the byte budget', () {
    // 1,301 euro signs are 3,903 bytes: over the budget, under 4,000 chars.
    expect(analyzeMessageDraft('€' * 1300, encrypted: true).canPost, isTrue);
    expect(
      analyzeMessageDraft('€' * 1301, encrypted: true).problem,
      PostDraftProblem.tooLong,
    );
  });

  test('fitsPlaintextMessage', () {
    expect(fitsPlaintextMessage('hi'), isTrue);
    expect(fitsPlaintextMessage('a' * 281), isFalse);
  });

  test('collapsedMessageText cuts long bodies at a word', () {
    expect(collapsedMessageText('short'), isNull);
    expect(collapsedMessageText('a' * kMessageCollapseAt), isNull);
    final words = List.filled(200, 'word').join(' ');
    final cut = collapsedMessageText(words)!;
    expect(cut.length, lessThanOrEqualTo(kMessageCollapsedChars));
    expect(cut.endsWith('word'), isTrue);
    final solid = collapsedMessageText('b' * 1000)!;
    expect(solid.length, kMessageCollapsedChars);
  });

  testWidgets('a long body shows "Read more" and opens in place', (
    tester,
  ) async {
    final text = List.filled(300, 'word').join(' ');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageText(
              text: text,
              style: const TextStyle(fontSize: 14),
              linkColor: const Color(0xFF12B8A6),
              onOpenLink: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(MessageText.readMoreKey), findsOneWidget);
    expect(
      tester.getSize(find.byKey(MessageText.readMoreKey)).height,
      greaterThanOrEqualTo(44),
    );
    await tester.tap(find.byKey(MessageText.readMoreKey));
    await tester.pump();
    expect(find.byKey(MessageText.readMoreKey), findsNothing);
  });
}
