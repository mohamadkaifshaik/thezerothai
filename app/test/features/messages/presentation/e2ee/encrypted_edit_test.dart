import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/message_controls.dart';
import 'package:dzeroth/features/messages/domain/message_replies.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/bloc/message_composer_cubit.dart';
import 'package:dzeroth/features/messages/presentation/widgets/composer_banner.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_composer.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fakes/fake_send_repository.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';

// A sent message is changed in the field of a one-to-one chat (messages plan
// P1.1b), as in a group.

String _id(int n) => n.toRadixString(16).padLeft(32, '0');

void main() {
  group('the composer cubit', () {
    late FakeSendRepository repo;
    late FakeEncryptedMessaging port;
    late List<String> saved;
    late List<Object> reported;

    setUp(() {
      repo = FakeSendRepository();
      port = FakeEncryptedMessaging();
      saved = [];
      reported = [];
    });
    tearDown(() => port.dispose());

    MessageComposerCubit make() {
      final c = MessageComposerCubit(
        repository: repo,
        encryptionRequired: () => false,
        outbox: repo.outbox,
        conversationId: kThreadId,
        encrypted: port,
        encryptedChat: () => true,
        replyable: (_) => true,
        onUnexpectedError: (e, _) => reported.add(e),
      );
      addTearDown(c.close);
      return c;
    }

    void edit(
      MessageComposerCubit cubit, {
      int n = 1,
      String text = 'typo',
      FutureOr<String?> Function()? answer,
    }) => cubit.startEdit(
      _id(n),
      text,
      encrypted: true,
      save: (t) async {
        saved.add(t);
        return await answer?.call();
      },
    );

    String kept() => repo.outbox.lease().draftOf(kThreadId);

    test('the draft is kept aside, never overwritten by the edited text, and '
        'comes back', () async {
      final cubit = make()..textChanged('half a thought');
      edit(cubit);
      cubit.editChanged('type');
      expect(cubit.state.draft.text, 'half a thought');
      expect(kept(), 'half a thought');
      await cubit.saveEdit();
      expect(saved, ['type']);
      expect(cubit.state.edit, isNull);
      expect(cubit.state.draft.text, 'half a thought');
      expect(port.sent, isEmpty);

      edit(cubit);
      cubit.editChanged('other');
      await cubit.close();
      expect(kept(), 'half a thought');
    });

    test(
      'nothing changed, or nothing left: there is nothing to save',
      () async {
        final cubit = make();
        edit(cubit);
        for (final text in ['typo', ' typo ', '', '   ', 'a' * 4001]) {
          cubit.editChanged(text);
          expect(cubit.state.edit!.canSave, isFalse, reason: text);
          await cubit.saveEdit();
        }
        expect(saved, isEmpty);
      },
    );

    test('refused: the text stays with the reason until the next change; a '
        'throw too, and what was typed is not reported', () async {
      final cubit = make();
      String? answer = 'too late';
      edit(cubit, answer: () => answer);
      cubit.editChanged('type');
      await cubit.saveEdit();
      expect(cubit.state.edit!.typed.text, 'type');
      expect(cubit.state.edit!.problem, 'too late');
      expect(cubit.state.edit!.canSave, isTrue);
      cubit.editChanged('types');
      expect(cubit.state.edit!.problem, '');
      answer = null;
      await cubit.saveEdit();
      expect(cubit.state.edit, isNull);

      edit(cubit, answer: () => throw ArgumentError('secret text'));
      cubit.editChanged('type');
      await cubit.saveEdit();
      expect(cubit.state.edit!.problem, isNotEmpty);
      expect('$reported', isNot(contains('secret text')));
    });

    test(
      'one save at a time; leaving meanwhile, or another edit, is not undone '
      'by the answer',
      () async {
        final cubit = make();
        final hold = Completer<String?>();
        edit(cubit, answer: () => hold.future);
        cubit.editChanged('type');
        final saving = cubit.saveEdit();
        expect(cubit.state.edit!.saving, isTrue);
        await cubit.saveEdit();
        expect(saved, ['type']);
        cubit.cancelEdit();
        edit(cubit, n: 2, text: 'second');
        hold.complete('too late');
        await saving;
        expect(cubit.state.edit!.messageId, _id(2));
        expect(cubit.state.edit!.problem, '');
      },
    );

    test('an edit and a reply exclude each other', () {
      final cubit = make()..startReply(_id(5));
      edit(cubit);
      expect(cubit.state.replyToMessageId, '');
      cubit.startReply(_id(5));
      expect(cubit.state.edit, isNull);
      expect(cubit.state.replyToMessageId, _id(5));
    });

    test('Edit on the message that is being changed keeps what is typed', () {
      final cubit = make();
      edit(cubit);
      cubit.editChanged('type');
      edit(cubit);
      expect(cubit.state.edit!.typed.text, 'type');
    });
  });

  group('the screen', () {
    final field = find.byKey(MessageComposer.fieldKey);
    final send = find.byKey(MessageComposer.sendKey);

    Future<FakeEncryptedMessaging> open(
      WidgetTester tester, {
      ConversationSecurity security = const ConversationSecurity(
        state: ConversationEncryptionState.ready,
      ),
    }) async {
      final port = FakeEncryptedMessaging();
      addTearDown(port.dispose);
      final now = DateTime.now().toUtc();
      port.setThread(
        ThreadRef.conversation(kThreadId),
        EncryptedThread(
          conversationId: kThreadId,
          security: security,
          entries: [
            for (final n in [2, 1])
              DecryptedMessage(
                id: _id(n),
                at: now.subtract(Duration(minutes: 5 - n)),
                mine: true,
                text: 'message $n',
              ),
          ],
        ),
      );
      final server = MessagingFlowRig.serverWithConversation();
      server.conversations[kThreadId]!.encryption =
          ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
      server.messages[kThreadId] = [];
      final rig = MessagingFlowRig(
        server: server,
        flags: {'messaging', 'graph', kFeatureE2eeDm, kFeatureDmReplies},
      );
      await rig.pump(
        tester,
        location: AppRouter.messagePath(kThreadId),
        encrypted: port,
        device: FakeEncryptionDevice(),
      );
      return port;
    }

    Future<void> choose(WidgetTester tester, int n, String action) async {
      await tester.longPress(find.byKey(ValueKey('bubble-${_id(n)}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    String typed(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!.text;

    testWidgets('the field takes the message\'s text and the focus; Save sends '
        'it and the draft is back', (tester) async {
      final port = await open(tester);
      await tester.enterText(field, 'half a thought');
      await tester.pump();
      await choose(tester, 1, kMessageEditLabel);
      expect(typed(tester), 'message 1');
      expect(find.text(kEditingMessageTitle), findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(find.byTooltip(kSaveEditLabel), findsOneWidget);
      expect(tester.widget<IconButton>(send).onPressed, isNull);

      await tester.enterText(field, 'message one');
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(port.controlCalls, [('edit', kThreadId, _id(1), 'message one')]);
      expect(port.sent, isEmpty);
      expect(find.byType(ComposerBanner), findsNothing);
      expect(typed(tester), 'half a thought');
      expect(tester.widget<IconButton>(send).onPressed, isNotNull);
    });

    testWidgets('another message\'s Edit takes over; Escape and the cross '
        'leave it as it was', (tester) async {
      final port = await open(tester);
      await choose(tester, 1, kMessageEditLabel);
      await tester.enterText(field, 'changed');
      await choose(tester, 2, kMessageEditLabel);
      expect(typed(tester), 'message 2');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ComposerBanner), findsNothing);
      expect(typed(tester), '');

      await choose(tester, 1, kMessageEditLabel);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(typed(tester), '');
      expect(port.controlCalls, isEmpty);
    });

    testWidgets('a reply begun over an edit gets the draft, not the edited '
        'text', (tester) async {
      await open(tester);
      await tester.enterText(field, 'draft');
      await tester.pump();
      await choose(tester, 1, kMessageEditLabel);
      await tester.enterText(field, 'changed');
      await tester.pump();
      await choose(tester, 2, kReplyLabel);
      expect(typed(tester), 'draft');
      expect(find.text(kReplyingToYourself), findsOneWidget);
    });

    testWidgets('too late, too many, or no way now: the text stays, with the '
        'reason above it', (tester) async {
      final port = await open(tester);
      await choose(tester, 1, kMessageEditLabel);
      await tester.enterText(field, 'changed');
      await tester.pump();
      for (final (result, line) in [
        (MessageControlResult.tooLate, kMessageEditTooLateText),
        (MessageControlResult.editLimit, kMessageEditLimitText),
        (
          MessageControlResult.unavailable,
          "Couldn't do that right now. Try again in a moment.",
        ),
      ]) {
        port.controlResult = result;
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.text(line), findsOneWidget);
        expect(typed(tester), 'changed');
      }
    });

    testWidgets('a chat that can\'t send now offers no Edit: there is no field '
        'for it', (tester) async {
      await open(
        tester,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.waitingForDevice,
          canSend: false,
        ),
      );
      await tester.longPress(find.byKey(ValueKey('bubble-${_id(1)}')));
      await tester.pumpAndSettle();
      expect(find.text(kMessageEditLabel), findsNothing);
      expect(find.text(kMessageDeleteForMeLabel), findsOneWidget);
    });
  });
}
