import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show ReactionSummary;
import 'package:dzeroth/features/messages/domain/message_actions.dart';
import 'package:dzeroth/features/messages/presentation/thread/message_menu.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_reactions.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The one message menu, and the buttons beside a bubble under a mouse
// (messages plan P1.1b).

void main() {
  late List<Object?> chosen;
  setUp(() => chosen = []);

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    List<MessageAction> actions = MessageAction.values,
    bool react = true,
    bool canReply = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => MessageBubble.group(
                id: 'm1',
                own: false,
                text: 'hello',
                at: DateTime.now(),
                peerName: 'Ada',
                now: DateTime.now(),
                firstOfGroup: true,
                lastOfGroup: true,
                onOpenLink: (_) {},
                reactions: const [
                  ReactionSummary(emoji: '😂', count: 1, mine: true),
                ],
                onToggleReaction: react
                    ? (emoji) => chosen.add('chip $emoji')
                    : null,
                onReply: canReply ? () => chosen.add('reply button') : null,
                onActions: (anchor) async => chosen.add(
                  await showMessageMenu(
                    context,
                    anchor: anchor,
                    actions: actions,
                    react: react,
                    reacted: '😂',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  final bubble = find.byKey(const ValueKey('bubble-m1'));
  final sheet = find.byType(BottomSheet);

  TestGesture? pointer;
  setUp(() => pointer = null);

  Future<TestGesture> hover(WidgetTester tester) async {
    var mouse = pointer;
    if (mouse == null) {
      mouse = pointer = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
    }
    await mouse.moveTo(Offset.zero);
    await mouse.moveTo(tester.getCenter(bubble));
    await tester.pump();
    return mouse;
  }

  testWidgets(
    'a finger gets a sheet with every action; the choice is answered',
    (tester) async {
      await pump(tester);
      await tester.longPress(bubble);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      for (final action in MessageAction.values) {
        final row = find.byKey(messageActionKey(action));
        expect(row, findsOneWidget);
        expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byKey(messageActionKey(MessageAction.edit)));
      await tester.pumpAndSettle();
      expect(chosen, [MessageAction.edit]);

      await tester.longPress(bubble);
      await tester.pumpAndSettle();
      await tester.tap(find.text('🙏'));
      await tester.pumpAndSettle();
      expect(chosen.last, '🙏');
      expect(sheet, findsNothing);
    },
  );

  testWidgets('a mouse and the keyboard get a menu, also on a narrow window', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(bubble, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.byKey(messageActionKey(MessageAction.reply)), findsOneWidget);
    expect(find.byType(ReactionMenuEntry), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(chosen, [null]);

    // The focus is still on the bubble, or goes there with Tab.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.byKey(messageActionKey(MessageAction.reply)), findsOneWidget);
  });

  testWidgets('a long press where two panes fit opens the menu', (
    tester,
  ) async {
    await pump(tester, size: const Size(900, 900));
    await tester.longPress(bubble);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.byKey(messageActionKey(MessageAction.reply)), findsOneWidget);
  });

  testWidgets('nothing to offer: nothing opens', (tester) async {
    await pump(tester, actions: const [], react: false);
    await tester.longPress(bubble);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(chosen, [null]);
  });

  testWidgets('200% text on a small phone: every action can be reached', (
    tester,
  ) async {
    await pump(tester, size: const Size(320, 480), text: 2);
    await tester.longPress(bubble);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final last = find.byKey(messageActionKey(MessageAction.report));
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(chosen, [MessageAction.report]);
  });

  group('under a mouse', () {
    const wide = Size(1000, 800);
    final react = find.byKey(MessageBubble.reactKey);
    final reply = find.byKey(MessageBubble.replyKey);
    final more = find.byKey(MessageBubble.moreKey);

    testWidgets('react, reply and more come and go; nothing moves', (
      tester,
    ) async {
      await pump(tester, size: wide);
      final before = tester.getRect(bubble);
      expect(more, findsNothing);
      final mouse = await hover(tester);
      expect(react, findsOneWidget);
      expect(reply, findsOneWidget);
      expect(more, findsOneWidget);
      expect(tester.getRect(bubble), before);
      expect(tester.getCenter(react).dx, lessThan(tester.getCenter(reply).dx));
      expect(tester.getCenter(reply).dx, lessThan(tester.getCenter(more).dx));
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(more, findsNothing);
      expect(tester.getRect(bubble), before);
    });

    testWidgets('react opens the quick reactions, more the menu', (
      tester,
    ) async {
      await pump(tester, size: wide);
      await hover(tester);
      await tester.tap(react);
      await tester.pumpAndSettle();
      expect(find.byKey(ReactionQuickBar.barKey), findsOneWidget);
      expect(find.byKey(messageActionKey(MessageAction.reply)), findsNothing);
      await tester.tap(find.text('🙏'));
      await tester.pumpAndSettle();
      expect(chosen, ['chip 🙏']);

      await hover(tester);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      await tester.tap(find.byKey(messageActionKey(MessageAction.copy)));
      await tester.pumpAndSettle();
      expect(chosen.last, MessageAction.copy);
    });

    testWidgets('only what the message offers; only the reply where three do '
        'not fit', (tester) async {
      await pump(tester, size: wide, react: false, canReply: false);
      await hover(tester);
      expect(react, findsNothing);
      expect(reply, findsNothing);
      expect(more, findsOneWidget);

      await pump(tester);
      await hover(tester);
      expect(react, findsNothing);
      expect(reply, findsOneWidget);
      expect(more, findsNothing);
    });
  });
}
