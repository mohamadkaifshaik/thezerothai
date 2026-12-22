import 'dart:typed_data';

import 'chat_images.dart' show ChatScope;

/// A file on its way whose message is not written yet, as it is stored.
/// Holds the file's key: no `toString`.
class StoredChatMediaSend {
  const StoredChatMediaSend({
    required this.localId,
    required this.scope,
    required this.createdAt,
    required this.content,
  });

  final String localId;
  final ChatScope scope;
  final DateTime createdAt;

  /// A serialized `MessageContent`: what the message will say.
  final Uint8List content;
}

/// The encrypted files this device keeps beside its messages (messages plan
/// P2.1), as the server has them: only the message holds the key.
///
/// A file lives exactly as long as the content of its message: the write that
/// expires or deletes the message takes the file with it. Without a ready
/// vault every read is empty and every write fails.
abstract interface class ChatMediaStore {
  /// A part of the encrypted file [objectId], or null when it is not here.
  Future<Uint8List?> read(String objectId, {int part = 0});

  /// Keeps a part of the file of [messageId]; nothing when that message is not here (any
  /// more).
  Future<void> keep(
    ChatScope scope,
    String messageId,
    String objectId,
    Uint8List sealed, {
    int part = 0,
  });

  /// The files still to be sent, oldest first.
  Future<List<StoredChatMediaSend>> sends();

  /// Saves a file to send. Until [nameSend] it is read under its local id.
  Future<void> putSend(StoredChatMediaSend send, List<Uint8List> parts);

  /// The server named the file.
  Future<void> nameSend(String localId, String objectId, Uint8List content);

  Future<void> deleteSend(String localId);

  /// Drops the files nothing refers to, and the oldest ones over the limit.
  Future<void> sweep();
}
