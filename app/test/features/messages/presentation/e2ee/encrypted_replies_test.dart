import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/message_controls.dart';
import 'package:dzeroth/features/messages/domain/message_replies.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/bloc/message_composer_cubit.dart';
import 'package:dzeroth/features/messages/presentation/widgets/composer_banner.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_composer.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fakes/fake_send_repository.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';

// Replies in encrypted one-to-one chats (messages plan P1.1a): writing one,
// the quote, the jump, and every way to start one.

const _peer = 'Sam Rivera';

String _id(int n) => n.toRadixString(16).padLeft(32, '0');

SendOutcome _refused(SendProblem problem) =>
    SendOutcome(SendOutcomeKind.refused, problem: problem);

void main() {
  final base = DateTime.now().toUtc().subtract(const Duration(days: 1));
  final ref = ThreadRef.conversation(kThreadId);

  DecryptedMessage message(
    int n, {
    String? text,
    bool mine = false,
    ReplyQuote? quote,
    EncryptedMessageState state = EncryptedMessageState.visible,
    SendProgress progress = SendProgress.delivered,
    String? id,
  }) => DecryptedMessage(
    id: id ?? _id(n),
    at: base.add(Duration(minutes: n)),
    mine: mine,
    state: state,
    text: state == EncryptedMessageState.visible ? text ?? 'text $n' : '',
    progress: progress,
    replyToMessageId: quote?.messageId ?? '',
    quote: quote,
  );
  ReplyQuote quoting(int n, String text, {bool mine = false}) => ReplyQuote(
    messageId: _id(n),
    kind: ReplyQuoteKind.text,
    mine: mine,
    text: text,
  );
  EncryptedThread thread(
    List<ThreadEntry> newestFirst, {
    bool more = false,
    ConversationSecurity security = const ConversationSecurity(
      state: ConversationEncryptionState.ready,
    ),
  }) => EncryptedThread(
    conversationId: kThreadId,
    hasMore: more,
    entries: newestFirst,
    security: security,
  );

  group('the composer cubit', () {
    late FakeSendRepository repo;
    late FakeEncryptedMessaging port;
    late Set<String> there;

    setUp(() {
      repo = FakeSendRepository();
      port = FakeEncryptedMessaging();
      there = {_id(1), _id(2)};
    });
    tearDown(() => port.dispose());

    MessageComposerCubit make({bool withPort = true}) {
      final c = MessageComposerCubit(
        repository: repo,
        encryptionRequired: () => false,
        outbox: repo.outbox,
        conversationId: kThreadId,
        encrypted: withPort ? port : null,
        encryptedChat: () => true,
        replyable: there.contains,
      );
      addTearDown(c.close);
      return c;
    }

    test('a send takes the reply with it, and the next one has none', () async {
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('first');
      await cubit.send();
      expect(cubit.state.replyToMessageId, '');
      cubit.textChanged('second');
      await cubit.send();
      expect(port.sent.map((s) => s.text), ['first', 'second']);
      expect(port.sentReplies, {port.sent.first.localId: _id(1)});
    });

    test('the row on its way knows what it replies to', () async {
      final hold = port.holdSend = Completer<void>();
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('first');
      final sending = cubit.send();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.outgoing.single.replyToMessageId, _id(1));
      hold.complete();
      await sending;
    });

    test('a refused send gives back the text and the reply, but not over a '
        'reply begun meanwhile', () async {
      port.queueSendOutcomes([
        _refused(SendProblem.retryable),
        _refused(SendProblem.retryable),
      ]);
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('hello');
      await cubit.send();
      expect(cubit.state.draft.text, 'hello');
      expect(cubit.state.replyToMessageId, _id(1));

      final hold = port.holdSend = Completer<void>();
      final sending = cubit.send();
      await Future<void>.delayed(Duration.zero);
      cubit.startReply(_id(2));
      hold.complete();
      await sending;
      expect(cubit.state.replyToMessageId, _id(2));
    });

    test('a send that throws gives both back too', () async {
      port.failNextOn('send', StateError('x'));
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('hello');
      await cubit.send();
      expect(cubit.state.draft.text, 'hello');
      expect(cubit.state.replyToMessageId, _id(1));
    });

    test('left while it was sent and not delivered: tap to retry sends the '
        'same reply', () async {
      repo.outbox.lease().save(
        kThreadId,
        draft: '',
        rows: [
          OutgoingMessage(
            localId: 'l1',
            text: 'hello',
            status: OutgoingStatus.sending,
            replyToMessageId: _id(1),
          ),
        ],
      );
      final cubit = make();
      expect(cubit.state.outgoing.single.status, OutgoingStatus.failed);
      await cubit.retry('l1');
      expect(port.sentReplies, {'l1': _id(1)});
      expect(cubit.state.replyToMessageId, '');
    });

    test('a photo goes out as the reply, with its caption; a refused one keeps '
        'the reply', () async {
      port.queueSendOutcomes([_refused(SendProblem.retryable)]);
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('look');
      await cubit.sendPhoto(pb.MessageMedia(objectId: 'o'));
      expect(cubit.state.replyToMessageId, _id(1));
      await cubit.sendPhoto(pb.MessageMedia(objectId: 'o'));
      expect(port.sent.last.text, 'look');
      expect(port.sentReplies[port.sent.last.localId], _id(1));
      expect(cubit.state.replyToMessageId, '');
    });

    test('the chat turns out not to be encrypted: nothing goes out, and the '
        'text and the reply come back', () async {
      port.nextSendOutcome = const SendOutcome(SendOutcomeKind.notEncrypted);
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('hello');
      await cubit.send();
      expect(repo.sendKeys, isEmpty);
      expect(cubit.state.outgoing, isEmpty);
      expect(cubit.state.draft.text, 'hello');
      expect(cubit.state.replyToMessageId, _id(1));
      expect(
        (cubit.state.error as ValidationException?)?.message,
        kRepliesEncryptedOnly,
      );
    });

    test('the original is gone by the time it is sent: an ordinary '
        'message', () async {
      final cubit = make()
        ..startReply(_id(1))
        ..textChanged('hello');
      there.clear();
      await cubit.send();
      expect(port.sent.single.text, 'hello');
      expect(port.sentReplies, isEmpty);
    });

    test('without the encrypted port there is no reply', () {
      final cubit = make(withPort: false)..startReply(_id(1));
      expect(cubit.state.replyToMessageId, '');
    });
  });

  group('the screen', () {
    late FakeEncryptedMessaging port;

    setUp(() => port = FakeEncryptedMessaging());
    tearDown(() => port.dispose());

    Future<void> open(
      WidgetTester tester,
      EncryptedThread shown, {
      bool flag = true,
      double width = 390,
      double textScale = 1,
      Brightness brightness = Brightness.light,
      TextDirection direction = TextDirection.ltr,
      void Function(pb.Conversation)? tweak,
      FakeMessagingServer? server,
    }) async {
      final s = server ?? MessagingFlowRig.serverWithConversation();
      s.conversations[kThreadId]!.encryption =
          ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
      tweak?.call(s.conversations[kThreadId]!);
      port.setThread(ref, shown);
      final rig = MessagingFlowRig(
        server: s,
        flags: {
          'messaging',
          'graph',
          'reports',
          kFeatureE2eeDm,
          if (flag) kFeatureDmReplies,
        },
      );
      await rig.pump(
        tester,
        location: AppRouter.messagePath(kThreadId),
        size: Size(width, 844),
        textScale: textScale,
        brightness: brightness,
        textDirection: direction,
        encrypted: port,
        device: FakeEncryptionDevice(),
      );
    }

    Finder bubble(int n) => find.byKey(ValueKey('bubble-${_id(n)}'));
    Finder inBubble(int n, String text) =>
        find.descendant(of: bubble(n), matching: find.text(text));
    final field = find.descendant(
      of: find.byKey(MessageComposer.fieldKey),
      matching: find.byType(EditableText),
    );
    bool fieldFocused(WidgetTester tester) =>
        tester.widget<EditableText>(field).focusNode.hasFocus;
    MessageComposerCubit cubitOf(WidgetTester tester) =>
        tester.element(find.byType(MessageComposer)).read();

    /// The two everyone has: one of theirs, one of mine.
    EncryptedThread two() => thread([message(2, mine: true), message(1)]);

    testWidgets('the banner: whose message and what it says; the button and '
        'Escape leave it, the text stays', (tester) async {
      await open(tester, two());
      cubitOf(tester).startReply(_id(1));
      await tester.pumpAndSettle();
      final banner = find.byType(ComposerBanner);
      expect(find.text(replyingTo(_peer)), findsOneWidget);
      expect(
        find.descendant(of: banner, matching: find.text('text 1')),
        findsOneWidget,
      );
      expect(fieldFocused(tester), isTrue);

      await tester.enterText(field, 'half a thought');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(find.text('half a thought'), findsOneWidget);

      cubitOf(tester).startReply(_id(2));
      await tester.pumpAndSettle();
      expect(find.text(kReplyingToYourself), findsOneWidget);
      final close = find.descendant(
        of: banner,
        matching: find.byTooltip('Cancel'),
      );
      expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(find.text('half a thought'), findsOneWidget);
    });

    testWidgets('the original is deleted while the reply is written: the '
        'banner goes, and the message goes out as an ordinary one', (
      tester,
    ) async {
      await open(tester, two());
      cubitOf(tester).startReply(_id(1));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'hello');
      port.setThread(ref, thread([message(2, mine: true)]));
      await tester.pumpAndSettle();
      expect(find.byType(ComposerBanner), findsNothing);
      await tester.tap(find.byKey(MessageComposer.sendKey));
      await tester.pumpAndSettle();
      expect(port.sent.single.text, 'hello');
      expect(port.sentReplies, isEmpty);
    });

    testWidgets('sending a reply from the field', (tester) async {
      await open(tester, two());
      cubitOf(tester).startReply(_id(1));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'hello');
      await tester.pump();
      await tester.tap(find.byKey(MessageComposer.sendKey));
      await tester.pumpAndSettle();
      expect(port.sentReplies.values, [_id(1)]);
      expect(find.byType(ComposerBanner), findsNothing);
    });

    testWidgets('a quote says whose message it was and what it says; a gone '
        'one says so and does nothing', (tester) async {
      await open(
        tester,
        thread([
          message(
            6,
            quote: ReplyQuote(messageId: _id(9), kind: .gone),
          ),
          message(
            5,
            quote: ReplyQuote(messageId: _id(8), kind: .sharedPost),
          ),
          message(4, mine: true, quote: quoting(1, 'text 1')),
          message(3, quote: quoting(2, 'text 2', mine: true)),
          message(2, mine: true),
          message(1),
        ]),
      );
      expect(inBubble(3, 'You'), findsOneWidget);
      expect(inBubble(3, 'text 2'), findsOneWidget);
      expect(inBubble(4, _peer), findsOneWidget);
      expect(inBubble(4, 'text 1'), findsOneWidget);
      expect(inBubble(5, 'Shared a post'), findsOneWidget);
      expect(inBubble(6, kReplyOriginal), findsOneWidget);
      expect(inBubble(6, kReplyOriginalGone), findsOneWidget);
      expect(
        tester
            .widget<InkWell>(
              find.descendant(
                of: bubble(6),
                matching: find.byKey(MessageBubble.quoteKey),
              ),
            )
            .onTap,
        isNull,
      );
      expect(
        find.descendant(
          of: bubble(1),
          matching: find.byKey(MessageBubble.quoteKey),
        ),
        findsNothing,
      );
    });

    testWidgets('with the flag off a received reply still shows its quote, and '
        'nothing starts one', (tester) async {
      await open(
        tester,
        thread([
          message(3, quote: quoting(2, 'text 2', mine: true)),
          message(2, mine: true),
          message(1),
        ]),
        flag: false,
      );
      expect(inBubble(3, 'text 2'), findsOneWidget);
      await tester.longPress(bubble(1));
      await tester.pumpAndSettle();
      expect(find.text(kMessageDeleteForMeLabel), findsOneWidget);
      expect(find.text(kReplyLabel), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.drag(bubble(1), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(find.byType(ComposerBanner), findsNothing);
    });

    testWidgets('a tap on the quote goes to the original and tints it, also '
        'far up', (tester) async {
      List<ThreadEntry> down(int to) => [
        message(400, quote: quoting(80, 'text 80')),
        for (var n = 399; n >= to; n--) message(n, mine: n.isEven),
      ];
      port.onLoadOlder = () => port.setThread(ref, thread(down(1)));
      await open(tester, thread(down(300), more: true));
      await tester.tap(find.byKey(MessageBubble.quoteKey));
      await tester.pumpAndSettle();
      expect(bubble(80).hitTestable(), findsOneWidget);
      expect(
        find.byKey(ValueKey('search-highlight-${_id(80)}')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(ValueKey('search-highlight-${_id(80)}')), findsNothing);
    });

    testWidgets('an original further up than a tap loads is said', (
      tester,
    ) async {
      await open(
        tester,
        thread([
          message(400, quote: quoting(1, 'text 1')),
          for (var n = 399; n >= 380; n--) message(n),
        ], more: true),
      );
      await tester.tap(find.byKey(MessageBubble.quoteKey));
      await tester.pumpAndSettle();
      expect(find.text(kReplyTooFarBack), findsOneWidget);
    });

    group('starting one', () {
      Future<void> expectReplyTo(WidgetTester tester, String title) async {
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(fieldFocused(tester), isTrue);
      }

      testWidgets('the menu: first in it, for theirs and for mine', (
        tester,
      ) async {
        await open(tester, two());
        for (final (n, title) in [
          (1, replyingTo(_peer)),
          (2, kReplyingToYourself),
        ]) {
          await tester.longPress(bubble(n));
          await tester.pumpAndSettle();
          final reply = find.text(kReplyLabel);
          expect(
            tester.getTopLeft(reply).dy,
            lessThan(tester.getTopLeft(find.text(kMessageDeleteForMeLabel)).dy),
          );
          await tester.tap(reply);
          await expectReplyTo(tester, title);
        }
      });

      for (final (direction, sign) in [
        (TextDirection.ltr, 1.0),
        (TextDirection.rtl, -1.0),
      ]) {
        testWidgets('a swipe toward the end side (${direction.name}); a short '
            'one, one the other way and a scroll do not', (tester) async {
          await open(tester, two(), direction: direction);
          for (final by in [
            Offset(40 * sign, 0),
            Offset(-120 * sign, 0),
            const Offset(0, 120),
          ]) {
            await tester.drag(bubble(1), by);
            await tester.pumpAndSettle();
            expect(find.byType(ComposerBanner), findsNothing, reason: '$by');
          }
          await tester.drag(bubble(1), Offset(120 * sign, 0));
          await expectReplyTo(tester, replyingTo(_peer));
        });
      }

      testWidgets('a mouse over the message shows a button beside it, which '
          'moves nothing', (tester) async {
        await open(tester, two());
        for (final (n, title) in [
          (1, replyingTo(_peer)),
          (2, kReplyingToYourself),
        ]) {
          expect(find.byKey(MessageBubble.replyKey), findsNothing);
          final before = (tester.getRect(bubble(1)), tester.getRect(bubble(2)));
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(tester.getCenter(bubble(n)));
          await tester.pump();
          final button = find.byKey(MessageBubble.replyKey);
          expect(button, findsOneWidget);
          expect((
            tester.getRect(bubble(1)),
            tester.getRect(bubble(2)),
          ), before);
          expect(tester.getSize(button).width, 48);
          expect(tester.getRect(button).overlaps(before.$1), isFalse);
          expect(tester.getRect(button).overlaps(before.$2), isFalse);
          // The way to it does not lose it.
          await mouse.moveTo(tester.getCenter(button));
          await tester.pump();
          await mouse.down(tester.getCenter(button));
          await mouse.up();
          await expectReplyTo(tester, title);
          await mouse.moveTo(Offset.zero);
          await mouse.removePointer();
          await tester.pumpAndSettle();
        }
      });

      testWidgets('a touch shows no button', (tester) async {
        await open(tester, two());
        final touch = await tester.startGesture(tester.getCenter(bubble(1)));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byKey(MessageBubble.replyKey), findsNothing);
        await touch.up();
        await tester.pumpAndSettle();
      });

      testWidgets('R on a focused message; in the field it types', (
        tester,
      ) async {
        await open(tester, two());
        Focus.of(tester.element(inBubble(1, 'text 1'))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await expectReplyTo(tester, replyingTo(_peer));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pumpAndSettle();
        expect(find.byType(ComposerBanner), findsNothing);
      });

      testWidgets('a screen reader hears the quote and has Reply and the jump '
          'as actions', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(
          tester,
          thread([
            message(3, quote: quoting(2, 'text 2', mine: true)),
            message(2, mine: true),
          ]),
        );
        final node = tester.getSemantics(
          find.bySemanticsLabel(RegExp('replying to You: text 2')),
        );
        expect(node.label, startsWith('$_peer said text 3'));
        final actions = {
          for (final id
              in node.getSemanticsData().customSemanticsActionIds ??
                  const <int>[])
            CustomSemanticsAction.getAction(id)!.label,
        };
        expect(actions, containsAll([kReplyLabel, kOpenQuotedMessageLabel]));
        semantics.dispose();
      });

      testWidgets('not on a waiting, an unreadable or a deleted message', (
        tester,
      ) async {
        await open(
          tester,
          thread([
            message(5, mine: true, id: 'local-1', progress: .waiting),
            message(4, state: .undecryptable),
            message(3, state: .removed),
            message(1),
          ]),
        );
        for (final id in ['local-1', _id(4), _id(3)]) {
          await tester.drag(
            find.byKey(ValueKey('bubble-$id')),
            const Offset(120, 0),
          );
          await tester.pumpAndSettle();
          expect(find.byType(ComposerBanner), findsNothing, reason: id);
        }
        await tester.drag(bubble(1), const Offset(120, 0));
        await expectReplyTo(tester, replyingTo(_peer));
      });

      testWidgets('not where nothing can be sent', (tester) async {
        await open(
          tester,
          thread(
            [message(1)],
            security: const ConversationSecurity(
              state: ConversationEncryptionState.stuck,
              canSend: false,
            ),
          ),
        );
        await tester.longPress(bubble(1));
        await tester.pumpAndSettle();
        expect(find.text(kReplyLabel), findsNothing);
      });

      testWidgets('not in a request that is not accepted', (tester) async {
        await open(
          tester,
          thread([message(1)]),
          server: MessagingFlowRig.serverWithRequest(),
        );
        await tester.longPress(bubble(1));
        await tester.pumpAndSettle();
        expect(find.text(kReplyLabel), findsNothing);
      });
    });

    for (final (name, width, scale, brightness, direction) in [
      ('phone', 390.0, 1.0, Brightness.light, TextDirection.ltr),
      (
        'small phone, 200% text',
        320.0,
        2.0,
        Brightness.light,
        TextDirection.ltr,
      ),
      ('tablet, dark', 700.0, 1.0, Brightness.dark, TextDirection.ltr),
      (
        'desktop, right to left',
        1300.0,
        1.0,
        Brightness.light,
        TextDirection.rtl,
      ),
      (
        'phone, dark, right to left, 200%',
        390.0,
        2.0,
        Brightness.dark,
        TextDirection.rtl,
      ),
    ]) {
      testWidgets('fits: $name', (tester) async {
        final long = 'a long message that wraps ' * 6;
        await open(
          tester,
          thread([
            message(4, mine: true, text: long, quote: quoting(1, long)),
            message(3, text: 'k', quote: quoting(2, long, mine: true)),
            message(2, mine: true),
            message(1),
          ]),
          width: width,
          textScale: scale,
          brightness: brightness,
          direction: direction,
        );
        cubitOf(tester).startReply(_id(4));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ComposerBanner), findsOneWidget);
        expect(find.byKey(MessageBubble.quoteKey), findsWidgets);
      });
    }
  });
}
