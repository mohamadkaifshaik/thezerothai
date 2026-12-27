import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:dzeroth/core/crypto/mls_derivations.dart';
import 'package:dzeroth/core/crypto/mls_pair.dart';
import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/push_preview.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/fakes/fake_crypto_engine.dart';
import '../../../../support/fakes/fake_vault_cipher.dart';

/// The text of a message notification (messages plan P1.4).
void main() {
  final conv = 'c1' * 16;
  final id = 'aa' * 16;
  final at = DateTime.now().toUtc();
  final key = Uint8List(32)..fillRange(0, 32, 7);
  final engine = FakeCryptoEngine();

  late VaultDatabase db;
  late SecureVault vault;
  late Uint8List peerDevice;
  late Uint8List peerGroup;
  late Uint8List peerId;
  late Uint8List peerKey;
  var opens = 0;

  Uint8List device(int n) =>
      Uint8List.fromList('device-$n-0000000000'.codeUnits);

  /// A chat of this phone and the other person, at (1, 1), stored here.
  setUp(() async {
    opens = 0;
    db = VaultDatabase.forTesting(NativeDatabase.memory());
    vault = await openVaultOnDatabase(db, uid: 'u1', cipher: FakeVaultCipher());
    final me = await engine.createDevice(device(1));
    final peer = await engine.createDevice(peerId = device(2));
    peerKey = peer.signaturePublicKey;
    final keys = await engine.generateKeyPackages(
      me.deviceState,
      count: 1,
      lastResort: false,
    );
    final group = await engine.createGroup(
      peerDevice = peer.deviceState,
      Uint8List(16),
    );
    final commit = await engine.commitChange(
      peerDevice,
      group,
      addKeyPackages: keys.keyPackages,
    );
    peerGroup = await engine.confirmCommit(peerDevice, commit.groupState);
    final joined = await engine.joinFromWelcome(
      keys.deviceState,
      commit.welcome!,
    );
    await vault.transaction((tx) async {
      await tx.putDevice(device(1), joined.deviceState);
      await tx.putGroup(
        GroupRecord(
          conversationId: conv,
          generation: 1,
          epoch: 1,
          state: joined.groupState,
        ),
      );
      await tx.putMember(
        MemberRecord(
          conversationId: conv,
          deviceId: peerId,
          signatureKey: peerKey,
          side: MemberSide.theirs,
          since: const MlsPair(1, 0),
        ),
      );
    });
  });
  tearDown(() => db.close());

  Uint8List text(String text) =>
      encodeMessageContent(text: text, reportKey: key);

  Future<pb.Message> encrypted(Uint8List content, {Uint8List? group}) async {
    final e = await engine.encrypt(peerDevice, group ?? peerGroup, content);
    return pb.Message(
      id: id,
      conversationId: conv,
      state: MessageState.MESSAGE_STATE_VISIBLE,
      createdAt: Timestamp.fromDateTime(at),
      ciphertext: e.ciphertext,
      mlsGeneration: Int64.ONE,
      mlsEpoch: Int64.ONE,
      reportCommitment: reportCommitment(content),
    );
  }

  pb.ListMessagesResponse page(
    List<pb.Message> messages, {
    ConversationState state = ConversationState.CONVERSATION_STATE_ACCEPTED,
    bool canReply = true,
  }) => pb.ListMessagesResponse(
    messages: messages,
    conversation: pb.Conversation(
      id: conv,
      state: state,
      canReply: canReply,
      peer: common.AuthorSnapshot(displayName: 'Ada', handle: 'ada'),
    ),
  );

  Future<PushPreview?> resolve(pb.ListMessagesResponse answer) =>
      PushPreviewResolver(
        newest: (_) async => answer,
        openVault: () async {
          opens++;
          return _ReadOnly(vault);
        },
        engine: () => engine,
      ).resolve(conv, id);

  Future<String?> textOf(Uint8List content) async =>
      (await resolve(page([await encrypted(content)])))?.text;

  test('the name and the text, and nothing is stored: the app still opens the '
      'message itself', () async {
    final before = (await vault.group(conv, 1))!.state;
    final m = await encrypted(text('See you at 6\nBring the map'));
    for (var i = 0; i < 2; i++) {
      final p = (await resolve(page([m])))!;
      expect(p.senderName, 'Ada');
      expect(p.text, 'See you at 6');
      expect(p.timestampMs, at.millisecondsSinceEpoch);
    }
    expect((await vault.group(conv, 1))!.state, before);
    expect(await vault.message(conv, id), isNull);
  });

  test('a message the app has opened already is read from its copy', () async {
    final content = text('from the vault');
    await vault.transaction(
      (tx) => tx.putMessage(
        StoredMessage(
          conversationId: conv,
          messageId: id,
          createdAtMicros: at.microsecondsSinceEpoch,
          mine: false,
          state: StoredMessageState.visible,
          generation: 1,
          epoch: 1,
          content: content,
          check: MessageCheckDetail.ok.storedName,
          senderDeviceId: peerId,
        ),
      ),
    );
    final m = await encrypted(content);
    // The group moved past it: only the stored copy can answer.
    m.mlsEpoch = Int64.ZERO;
    expect((await resolve(page([m])))!.text, 'from the vault');
  });

  test('a photo and a shared post say so; a disappearing message shows its '
      'sender only', () async {
    expect(
      await textOf(
        encodeMessageContent(
          text: 'https://example.com/post/1234567890123456789',
          sharedPostId: '1234567890123456789',
          reportKey: key,
        ),
      ),
      'Shared a post',
    );
    expect(
      await textOf(
        encodeMessageContent(text: 'secret', reportKey: key, ttlSeconds: 60),
      ),
      '',
    );
  });

  test('what is not a readable message stays "New message"', () async {
    expect(
      await textOf(
        MlsEnvelopeBuilder.reaction(
          targetMessageId: id,
          emoji: '👍',
          reportKey: key,
        ).writeToBuffer(),
      ),
      isNull,
    );
    expect(await textOf(Uint8List.fromList([0xff, 0xff])), isNull);

    final marked = await encrypted(text('hello'))
      ..controlMessage = true;
    expect(await resolve(page([marked])), isNull);

    final forged = await encrypted(text('hello'))
      ..reportCommitment = Uint8List(32);
    expect(await resolve(page([forged])), isNull);

    final moved = await encrypted(text('hello'))
      ..mlsEpoch = Int64.TWO;
    expect(await resolve(page([moved])), isNull);

    final gone = await encrypted(text('hello'))
      ..ciphertext = const []
      ..ciphertextRemoved = true;
    expect(await resolve(page([gone])), isNull);
  });

  test('a sender this device does not know is not named or shown', () async {
    await vault.transaction((tx) => tx.deleteMember(conv, peerId));
    expect(await textOf(text('hello')), isNull);
  });

  test('refused by the header or the row: the vault is not opened', () async {
    final m = await encrypted(text('hello'));
    for (final answer in [
      page([]),
      page([m], canReply: false),
      page([m], state: ConversationState.CONVERSATION_STATE_REQUEST),
      page([m.deepCopy()..fromSelf = true]),
      page([m.deepCopy()..state = MessageState.MESSAGE_STATE_REMOVED]),
      page([m.deepCopy()..id = 'bb' * 16]),
    ]) {
      expect(await resolve(answer), isNull);
    }
    expect(opens, 0);
  });

  test('a chat that is not encrypted needs no vault', () async {
    final m = pb.Message(
      id: id,
      state: MessageState.MESSAGE_STATE_VISIBLE,
      text: 'plain',
      createdAt: Timestamp.fromDateTime(at),
    );
    expect((await resolve(page([m])))!.text, 'plain');
    m.expiresAt = Timestamp.fromDateTime(at.add(const Duration(days: 1)));
    expect((await resolve(page([m])))!.text, '');
    expect(opens, 0);
  });
}

/// The vault as the resolver gets it: a write is a test failure; closing it
/// keeps the test's own open.
class _ReadOnly implements SecureVault {
  _ReadOnly(this._vault);

  final SecureVault _vault;

  @override
  Future<StoredMessage?> message(String c, String m) => _vault.message(c, m);
  @override
  Future<GroupRecord?> group(String c, int g) => _vault.group(c, g);
  @override
  Future<Uint8List?> deviceState() => _vault.deviceState();
  @override
  Future<List<MemberRecord>> members(String c) => _vault.members(c);
  @override
  Future<void> close() async {}

  @override
  Object? noSuchMethod(Invocation invocation) =>
      fail('the resolver called ${invocation.memberName}');
}
