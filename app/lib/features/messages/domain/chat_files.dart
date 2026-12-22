import 'dart:typed_data';

/// The wire name of FEATURE_CHAT_FILES: sending files in encrypted chats.
/// Received ones can be saved whatever it says.
const kFeatureChatFiles = 'chat_files';

/// A file the person picked. [dispose] when it is read.
abstract interface class PickedChatFile {
  String get name;

  /// What the device says it is; 'application/octet-stream' when it does not.
  String get mimeType;
  int get length;

  /// The bytes from [from] up to [to].
  Future<Uint8List> read(int from, int to);
  Future<void> dispose();
}

abstract interface class ChatFilePicker {
  /// One file from the device, or null when the person picked none.
  Future<PickedChatFile?> pick();
}

/// Where a received file is written to, chosen by the person.
abstract interface class ChatFileSink {
  Future<void> add(Uint8List bytes);
  Future<void> close();

  /// Closes it and deletes what was written.
  Future<void> abandon();
}

abstract interface class ChatFileSaver {
  /// Asks where to save [name]; null when the person changed their mind.
  Future<ChatFileSink?> create(String name, String mimeType);
}
