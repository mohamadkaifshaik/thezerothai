import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/presentation/bloc/message_composer_cubit.dart';
import 'package:dzeroth/features/messages/presentation/messaging_error_messages.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_send_repository.dart';

// Plan 6 Task 1.B fix round (code review Majors, security L3): the composer's
// plaintext paths under `e2ee_required`, for each of no port and a port that
// answers notEncrypted. `sendKeys` records every plaintext call (also a
// failed one), so "no RPC" is "no new key".

const _conv = '0123456789abcdef0123456789abcdef';

void main() {
  for (final withPort in [false, true]) {
    final label = withPort ? 'a port answering notEncrypted' : 'no port';
    // No port: this platform has no vault, so the refusal says so; a port
    // that (wrongly) answered notEncrypted gets the generic required line.
    final expectedProblem = withPort
        ? SendProblem.requiredUnavailable
        : SendProblem.requiredNotOnThisDevice;

    group('with $label', () {
      late FakeSendRepository repo;
      late FakeEncryptedMessaging? port;
      late bool Function() requiredNow;

      MessageComposerCubit build() {
        final cubit = MessageComposerCubit(
          repository: repo,
          conversationId: _conv,
          outbox: repo.outbox,
          encrypted: port,
          encryptionRequired: () => requiredNow(),
        );
        addTearDown(cubit.close);
        return cubit;
      }

      setUp(() {
        repo = FakeSendRepository();
        final fake = port = withPort
            ? (FakeEncryptedMessaging()
                ..nextSendOutcome = const SendOutcome(
                  SendOutcomeKind.notEncrypted,
                ))
            : null;
        if (fake != null) addTearDown(fake.dispose);
        requiredNow = () => false;
      });

      Future<OutgoingMessage> failedRow(MessageComposerCubit cubit) async {
        repo.failures.add(const NetworkException('offline'));
        cubit.textChanged('hello');
        await cubit.send();
        expect(repo.sendKeys, hasLength(1));
        final row = cubit.state.outgoing.single;
        expect(row.status, OutgoingStatus.failed);
        return row;
      }

      test('required on: a retried failed row stays failed in place, with no '
          'RPC and the required refusal', () async {
        final cubit = build();
        final row = await failedRow(cubit);
        requiredNow = () => true;
        await cubit.retry(row.localId);
        expect(repo.sendKeys, hasLength(1), reason: 'no plaintext RPC');
        expect(cubit.state.outgoing.single.localId, row.localId);
        expect(cubit.state.outgoing.single.status, OutgoingStatus.failed);
        expect(cubit.state.refusedProblem, expectedProblem);
      });

      test("required off: today's plaintext retry", () async {
        final cubit = build();
        final row = await failedRow(cubit);
        await cubit.retry(row.localId);
        expect(repo.sendKeys, [row.localId, row.localId]);
        // Delivered: the row leaves the outbox (the thread shows the message).
        expect(
          cubit.state.outgoing.where((m) => m.status == OutgoingStatus.failed),
          isEmpty,
        );
        expect(repo.stored, contains(row.localId));
        expect(cubit.state.refusedProblem, SendProblem.none);
      });

      test('a flag that turns on between two sends: the second makes no '
          'RPC', () async {
        final cubit = build();
        cubit.textChanged('one');
        await cubit.send();
        expect(repo.sendKeys, hasLength(1));
        requiredNow = () => true;
        cubit.textChanged('two');
        await cubit.send();
        expect(repo.sendKeys, hasLength(1));
        if (withPort) {
          expect(cubit.state.outgoing.single.status, OutgoingStatus.failed);
          expect(cubit.state.outgoing.single.text, 'two');
        } else {
          expect(cubit.state.draft.text, 'two');
        }
        expect(cubit.state.refusedProblem, expectedProblem);
      });

      test('a flag that turns on between the optimistic row and the call: '
          'the row becomes failed and nothing is sent', () async {
        final cubit = build();
        // Off until the optimistic row is on screen (sending), on after:
        // the check right before the call is the one that refuses.
        requiredNow = () =>
            cubit.state.outgoing.any((m) => m.status == OutgoingStatus.sending);
        cubit.textChanged('hello');
        await cubit.send();
        expect(repo.sendKeys, isEmpty);
        final row = cubit.state.outgoing.single;
        expect(row.status, OutgoingStatus.failed);
        expect(row.text, 'hello');
        expect(cubit.state.refusedProblem, expectedProblem);
      });
    });
  }

  // Audit PR 3.5: an encrypted chat's long draft can be sent through the
  // port; if the port answers notEncrypted it never goes out in plaintext.
  group('longer encrypted messages', () {
    test('an encrypted chat takes a 1,000-character draft', () {
      final repo = FakeSendRepository();
      final port = FakeEncryptedMessaging();
      addTearDown(port.dispose);
      final cubit = MessageComposerCubit(
        repository: repo,
        conversationId: _conv,
        outbox: repo.outbox,
        encrypted: port,
        encryptionRequired: () => false,
        encryptedChat: () => true,
      );
      addTearDown(cubit.close);
      cubit.textChanged('a' * 1000);
      expect(cubit.state.canSend, isTrue);
    });

    test('a plaintext chat still stops at 280', () {
      final repo = FakeSendRepository();
      final cubit = MessageComposerCubit(
        repository: repo,
        conversationId: _conv,
        outbox: repo.outbox,
        encryptionRequired: () => false,
        // No port: the flag alone never lifts the limit.
        encryptedChat: () => true,
      );
      addTearDown(cubit.close);
      cubit.textChanged('a' * 281);
      expect(cubit.state.canSend, isFalse);
    });

    test(
      'notEncrypted: a long draft comes back, nothing in plaintext',
      () async {
        final repo = FakeSendRepository();
        final port = FakeEncryptedMessaging()
          ..nextSendOutcome = const SendOutcome(SendOutcomeKind.notEncrypted);
        addTearDown(port.dispose);
        final cubit = MessageComposerCubit(
          repository: repo,
          conversationId: _conv,
          outbox: repo.outbox,
          encrypted: port,
          encryptionRequired: () => false,
          encryptedChat: () => true,
        );
        addTearDown(cubit.close);
        cubit.textChanged('a' * 1000);
        await cubit.send();
        expect(repo.sendKeys, isEmpty);
        expect(cubit.state.outgoing, isEmpty);
        expect(cubit.state.draft.text, 'a' * 1000);
        expect(cubit.state.error, isA<ValidationException>());
      },
    );
  });
  // Audit PR 3.7: a photo goes only through the port, in an encrypted chat.
  group('photos', () {
    final media = pb.MessageMedia(
      objectId: 'c/$_conv/abc',
      mediaKey: Uint8List(32),
      mimeType: 'image/jpeg',
      sizeBytes: Int64(100),
    );

    MessageComposerCubit build(
      FakeEncryptedMessaging? port, {
      bool encrypted = true,
    }) {
      final repo = FakeSendRepository();
      final cubit = MessageComposerCubit(
        repository: repo,
        conversationId: _conv,
        outbox: repo.outbox,
        encrypted: port,
        encryptionRequired: () => false,
        encryptedChat: () => encrypted,
      );
      addTearDown(cubit.close);
      return cubit;
    }

    test('only an encrypted chat with the port offers photos', () {
      final port = FakeEncryptedMessaging();
      addTearDown(port.dispose);
      expect(build(port).canSendPhoto, isTrue);
      expect(build(port, encrypted: false).canSendPhoto, isFalse);
      expect(build(null).canSendPhoto, isFalse);
    });

    test('the field text goes as the caption and is cleared', () async {
      final port = FakeEncryptedMessaging();
      addTearDown(port.dispose);
      final cubit = build(port);
      cubit.textChanged('look');
      await cubit.sendPhoto(media);
      final sent = port.sent.single;
      expect(sent.text, 'look');
      expect(port.sentMedia[sent.localId], media);
      expect(cubit.state.draft.text, isEmpty);
      expect(cubit.state.isSending, isFalse);
    });

    test('a caption too long for a photo stays in the field', () async {
      final port = FakeEncryptedMessaging();
      addTearDown(port.dispose);
      final cubit = build(port);
      cubit.textChanged('a' * 2000);
      await cubit.sendPhoto(media);
      expect(port.sent.single.text, isEmpty);
      expect(cubit.state.draft.text, 'a' * 2000);
    });

    test('notEncrypted: nothing goes out, and the reason shows', () async {
      final port = FakeEncryptedMessaging()
        ..nextSendOutcome = const SendOutcome(SendOutcomeKind.notEncrypted);
      addTearDown(port.dispose);
      final cubit = build(port);
      cubit.textChanged('look');
      await cubit.sendPhoto(media);
      expect(cubit.state.draft.text, 'look');
      expect(
        messagingErrorMessage(cubit.state.error!),
        'Photos can be sent only in encrypted chats.',
      );
    });
  });
}
