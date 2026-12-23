import 'dart:typed_data';

import 'package:fixnum/fixnum.dart' show Int64;

import '../../../../core/vault/secure_vault.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../conversation_id.dart';
import '../e2ee/receiver/mls_control_processor.dart';

/// How many messages are read or written in one go.
const kArchivePage = 200;

const _controls = {
  StoredMessageControlKind.reaction,
  StoredMessageControlKind.pin,
};

/// The messages of the vault that go into an archive: what a person can read
/// now, and the reactions and pins on it. Not what was deleted, ran out or did
/// not open, and not the lines this device wrote for itself.
///
/// [onConversation]: how many conversations are done, of how many. [gently]:
/// with a pause after each page, for work the person did not ask for.
Stream<pb.ArchivedMessage> archivableMessages(
  SecureVault vault, {
  required DateTime Function() now,
  void Function(int done, int of)? onConversation,
  bool gently = false,
}) async* {
  final ids = await vault.messageConversations();
  for (final (i, id) in ids.indexed) {
    onConversation?.call(i, ids.length);
    final cleared = (await vault.conversation(id))?.sync.clearedAtMicros;
    for (final control in [null, ..._controls]) {
      String? before;
      while (true) {
        final page = await vault.messages(
          id,
          limit: kArchivePage,
          beforeSortKey: before,
          onlyControlKind: control,
          onlyKind: control == null ? StoredMessageKind.message : null,
        );
        for (final m in page) {
          if (cleared != null && m.createdAtMicros <= cleared) continue;
          final out = _archive(m, now().microsecondsSinceEpoch);
          if (out != null) yield out;
        }
        if (page.length < kArchivePage) break;
        if (gently) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
        before = page.last.sortKey;
      }
    }
  }
}

pb.ArchivedMessage? _archive(StoredMessage m, int nowMicros) {
  final content = m.content;
  final expires = m.expiresAtMicros;
  if (content == null ||
      m.state != StoredMessageState.visible ||
      m.kind != StoredMessageKind.message ||
      m.deletedForMe ||
      (expires != null && expires <= nowMicros)) {
    return null;
  }
  final group = m.conversationId.startsWith(kVaultGroupChatPrefix);
  return pb.ArchivedMessage(
    conversationId: group
        ? m.conversationId.substring(kVaultGroupChatPrefix.length)
        : m.conversationId,
    isGroup: group,
    messageId: m.messageId,
    createdAtMicros: Int64(m.createdAtMicros),
    mine: m.mine,
    generation: m.generation,
    epoch: Int64(m.epoch),
    content: content,
    originalContent: m.originalContent,
    editedAtMicros: Int64(m.editedAtMicros ?? 0),
    expiresAtMicros: Int64(expires ?? 0),
    senderDeviceId: m.senderDeviceId,
    checkedAs: m.check,
    controlKind: m.controlKind,
    deliveryState: m.deliveryState,
  );
}

/// Puts [messages] of another device of the person into the vault, in one
/// transaction. What this device has already stays as it is, unless it could
/// not open it. Answers how many were added.
Future<int> storeArchived(
  SecureVault vault,
  List<pb.ArchivedMessage> messages, {
  required DateTime now,
}) => vault.transaction((tx) async {
  var added = 0;
  for (final m in messages) {
    final row = _restore(m, now.microsecondsSinceEpoch);
    if (row == null) continue;
    final here = await vault.message(row.conversationId, row.messageId);
    if (here != null &&
        (here.state != StoredMessageState.undecryptable || here.deletedForMe)) {
      continue;
    }
    await tx.putMessage(row);
    // An edit or a delete that came here first. In a group who may edit is
    // decided from its members, which are not at hand: it stays waiting.
    if (row.controlKind == StoredMessageControlKind.none && !m.isGroup) {
      await MlsControlProcessor.applyWaiting(
        vault: vault,
        tx: tx,
        message: row,
      );
    }
    added++;
  }
  return added;
});

/// Null for what no app writes, or what ran out meanwhile.
StoredMessage? _restore(pb.ArchivedMessage m, int nowMicros) {
  final expires = m.expiresAtMicros.toInt();
  final control = m.controlKind;
  if (!isConversationId(m.conversationId) ||
      !isConversationId(m.messageId) ||
      m.content.isEmpty ||
      m.createdAtMicros <= Int64.ZERO ||
      m.epoch < Int64.ZERO ||
      (expires != 0 && expires <= nowMicros) ||
      !StoredMessageCheck.all.contains(m.checkedAs) ||
      (control != StoredMessageControlKind.none &&
          !_controls.contains(control)) ||
      m.deliveryState > StoredMessageDeliveryState.seen) {
    return null;
  }
  return StoredMessage(
    conversationId: m.isGroup
        ? '$kVaultGroupChatPrefix${m.conversationId}'
        : m.conversationId,
    messageId: m.messageId,
    createdAtMicros: m.createdAtMicros.toInt(),
    mine: m.mine,
    state: StoredMessageState.visible,
    generation: m.generation,
    epoch: m.epoch.toInt(),
    content: Uint8List.fromList(m.content),
    originalContent: m.originalContent.isEmpty
        ? null
        : Uint8List.fromList(m.originalContent),
    check: m.checkedAs,
    senderDeviceId: m.senderDeviceId.isEmpty
        ? null
        : Uint8List.fromList(m.senderDeviceId),
    editedAtMicros: m.editedAtMicros == Int64.ZERO
        ? null
        : m.editedAtMicros.toInt(),
    expiresAtMicros: expires == 0 ? null : expires,
    controlKind: control,
    deliveryState: m.deliveryState,
  );
}
