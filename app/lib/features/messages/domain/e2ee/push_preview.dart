import 'package:flutter/foundation.dart';

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../core/crypto/crypto_types.dart';
import '../../../../core/crypto/mls_pair.dart';
import '../../../../core/vault/secure_vault.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'conversation/thread_view.dart' show previewOf;
import 'pipeline/encrypted_messaging.dart' show PreviewKind;
import 'sender/message_content_codec.dart';
import 'sender/mls_envelope.dart' show resolveExpiresAtMicros;

/// What a message notification shows. Never logged.
@immutable
class PushPreview {
  const PushPreview({this.senderName = '', this.text = '', this.timestampMs});

  final String senderName;

  /// Empty: "You have a new message".
  final String text;
  final int? timestampMs;
}

/// Works out what the notification of one pushed one-to-one message shows, in
/// the background, from the server's copy and this device's vault.
///
/// **It only reads.** The vault it is given refuses writes, and what the
/// engine answers with the message (the group state after it) is dropped. So
/// the app stays the only one that moves an encryption state: the message is
/// still there to be opened and stored by the app, nothing can race with it,
/// and a task that Android kills has changed nothing. Decrypting the same
/// message twice gives away nothing; only encrypting twice would, and nothing
/// here encrypts.
///
/// It never guesses: a message this device cannot open now (its group moved
/// on, a member it does not know, a failed check) shows as "New message".
class PushPreviewResolver {
  const PushPreviewResolver({
    required Future<pb.ListMessagesResponse> Function(String conversationId)
    newest,
    required Future<SecureVault> Function() openVault,
    required CryptoEngine Function() engine,
  }) : _newest = newest,
       _openVault = openVault,
       _engine = engine;

  /// The newest messages of a conversation, with its header.
  final Future<pb.ListMessagesResponse> Function(String conversationId) _newest;

  /// The vault, read only (`openVaultReadOnly`); closed here.
  final Future<SecureVault> Function() _openVault;
  final CryptoEngine Function() _engine;

  /// Null: a plain "New message".
  Future<PushPreview?> resolve(String conversationId, String messageId) async {
    final page = await _newest(conversationId);
    final header = page.conversation;
    final m = page.messages.where((m) => m.id == messageId).firstOrNull;
    if (m == null ||
        m.fromSelf ||
        // Never pushed as a message; a text under the mark is not shown.
        m.controlMessage ||
        m.state != MessageState.MESSAGE_STATE_VISIBLE ||
        header.state != ConversationState.CONVERSATION_STATE_ACCEPTED ||
        !header.canReply) {
      return null;
    }
    final encrypted = m.mlsGeneration.toInt() > 0;
    final text = encrypted
        ? await _decrypted(conversationId, m)
        : m.hasExpiresAt()
        ? ''
        : m.text;
    if (text == null) return null;
    final peer = header.peer;
    return PushPreview(
      senderName: peer.displayName.isNotEmpty
          ? peer.displayName
          : peer.handle.isEmpty
          ? ''
          : '@${peer.handle}',
      text: text,
      timestampMs: m.createdAt.toDateTime().millisecondsSinceEpoch,
    );
  }

  Future<String?> _decrypted(String conversationId, pb.Message m) async {
    final vault = await _openVault();
    try {
      final row =
          await vault.message(conversationId, m.id) ??
          await _open(vault, conversationId, m);
      return row == null ? null : _textOf(row);
    } finally {
      await vault.close();
    }
  }

  /// The message as the app will store it, or null.
  Future<StoredMessage?> _open(
    SecureVault vault,
    String conversationId,
    pb.Message m,
  ) async {
    final ciphertext = Uint8List.fromList(m.ciphertext);
    if (ciphertext.isEmpty) return null;
    final pair = MlsPair(m.mlsGeneration.toInt(), m.mlsEpoch.toInt());
    final group = await vault.group(conversationId, pair.generation);
    final device = await vault.deviceState();
    if (group == null || device == null || group.epoch != pair.epoch) {
      return null;
    }
    final result = await _engine().process(device, group.state, ciphertext);
    // `result.groupState` is dropped on purpose (see the class comment).
    final event = result.event;
    if (event is! MlsMessageEvent) return null;
    final known = (await vault.members(conversationId)).any(
      (member) =>
          member.side == MemberSide.theirs &&
          listEquals(member.deviceId, event.senderDeviceId),
    );
    if (!known) return null;
    return StoredMessage(
      conversationId: conversationId,
      messageId: m.id,
      createdAtMicros: m.createdAt.toDateTime().microsecondsSinceEpoch,
      mine: false,
      state: StoredMessageState.visible,
      generation: pair.generation,
      epoch: pair.epoch,
      content: event.plaintext,
      check: checkMessageContentDetail(
        event.plaintext,
        Uint8List.fromList(m.reportCommitment),
      ).storedName,
      senderDeviceId: event.senderDeviceId,
    );
  }

  /// The line of [row]: '' for a disappearing message (a notification would
  /// outlive it), null for anything that is not a readable message.
  static String? _textOf(StoredMessage row) {
    final content = row.content;
    if (row.mine || content == null) return null;
    final decoded = decodeMessageContentLenient(content);
    if (decoded.reaction != null ||
        decoded.pin != null ||
        decoded.edit != null ||
        decoded.delete != null) {
      return null;
    }
    final preview = previewOf(row, genericOnly: false);
    final text = switch (preview.kind) {
      PreviewKind.text => preview.text,
      PreviewKind.sharedPost => 'Shared a post',
      _ => null,
    };
    if (text == null) return null;
    final expires =
        row.expiresAtMicros ??
        resolveExpiresAtMicros(
          pb.MessageContent.fromBuffer(content),
          createdAtMicros: row.createdAtMicros,
        );
    return expires == null ? text : '';
  }
}
