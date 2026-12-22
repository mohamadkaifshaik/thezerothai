import 'dart:async';

import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show UnsentDiscard;
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/thread/unsent_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late UnsentActions actions;
  setUp(() => actions = UnsentActions());

  Future<BuildContext> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox.expand())),
    );
    return tester.element(find.byType(SizedBox).first);
  }

  test('a double tap retries once; another message does not wait; a failure '
      'frees the message', () async {
    final hold = Completer<void>();
    final ran = <String>[];
    Future<void> run(String id) {
      ran.add(id);
      return hold.future;
    }

    final first = actions.retry('a', () => run('a'));
    await actions.retry('a', () => run('a again'));
    final other = actions.retry('b', () => run('b'));
    expect(ran, ['a', 'b']);
    hold.complete();
    await Future.wait([first, other]);

    await expectLater(
      actions.retry('a', () async => throw StateError('x')),
      throwsStateError,
    );
    await actions.retry('a', () async => ran.add('a later'));
    expect(ran.last, 'a later');
  });

  testWidgets('a double tap discards once, and the answer that needs a line '
      'gets it', (tester) async {
    final context = await pump(tester);
    final hold = Completer<UnsentDiscard?>();
    var asked = 0;
    Future<UnsentDiscard?> run() {
      asked++;
      return hold.future;
    }

    final first = actions.discard(context, 'a', run);
    await actions.discard(context, 'a', run);
    expect(asked, 1);
    hold.complete(UnsentDiscard.held);
    await first;
    await tester.pump();
    expect(find.text(kInitDiscardHeldText), findsOneWidget);
  });

  testWidgets('nothing is said for a message that is gone, or with no '
      'answer', (tester) async {
    final context = await pump(tester);
    for (final answer in [
      UnsentDiscard.discarded,
      UnsentDiscard.delivered,
      null,
    ]) {
      await actions.discard(context, 'a', () async => answer);
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing, reason: '$answer');
    }
  });

  testWidgets('the screen closes before the answer: the page behind it says '
      'the line', (tester) async {
    final context = await pump(tester);
    final hold = Completer<UnsentDiscard?>();
    final result = actions.discard(context, 'a', () => hold.future);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('the inbox'))),
    );
    hold.complete(UnsentDiscard.held);
    await result;
    await tester.pump();
    expect(find.text(kInitDiscardHeldText), findsOneWidget);
  });
}
