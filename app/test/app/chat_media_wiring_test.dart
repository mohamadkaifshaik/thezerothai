import 'package:dzeroth/app/chat_media_wiring.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../features/messages/groups/fake_group_chats.dart';
import '../support/fakes/fake_encrypted_messaging.dart';

void main() {
  final content = pb.MessageContent(
    text: 'look',
    replyToMessageId: 'm0',
    attachments: [
      pb.MessageAttachment(
        kind: kImageAttachment,
        media: pb.MessageMedia(objectId: 'o'),
      ),
    ],
  );
  late FakeEncryptedMessaging chats;
  late FakeGroupChats groups;
  setUp(() {
    chats = FakeEncryptedMessaging();
    groups = FakeGroupChats();
    addTearDown(chats.dispose);
  });
  Future<void> deliver(ChatScope scope, {bool port = true}) =>
      deliverChatMedia(port ? chats : null, groups, scope, 'local', content);

  test("a photo's message goes to its chat under the photo's own id", () async {
    await deliver(const ChatScope.conversation('c'));
    expect(chats.sent.single.localId, 'local');
    expect(chats.sent.single.text, 'look');
    expect(chats.sentReplies, {'local': 'm0'});
    expect(chats.sentAttachments['local'], content.attachments.single);
    await deliver(const ChatScope.group('g'));
    expect(groups.calls, ['sendMedia local look']);
  });

  test('a refusal keeps its reason; it never goes in plaintext', () async {
    Matcher refused(SendProblem problem, Object? error) => throwsA(
      isA<MediaSendRefused>()
          .having((e) => e.problem, 'problem', problem)
          .having((e) => e.error, 'error', error),
    );
    const error = CannotMessageException();
    chats.queueSendOutcomes(const [
      SendOutcome(
        SendOutcomeKind.refused,
        problem: SendProblem.refused,
        error: error,
      ),
      SendOutcome(SendOutcomeKind.notEncrypted),
    ]);
    const scope = ChatScope.conversation('c');
    await expectLater(
      deliver(scope),
      refused(SendProblem.refused, same(error)),
    );
    await expectLater(deliver(scope), refused(SendProblem.blocked, isNull));
    await expectLater(
      deliver(scope, port: false),
      refused(SendProblem.blocked, isNull),
    );
  });
}
