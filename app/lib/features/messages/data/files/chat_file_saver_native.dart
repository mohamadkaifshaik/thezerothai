import 'package:flutter/services.dart';

import '../../domain/chat_files.dart';

ChatFileSaver deviceChatFileSaver() => const AndroidChatFileSaver();

/// [ChatFileSaver] over `SaveFileChannel.kt`: the person picks the place in the
/// system's own dialog, and the file is written straight there. No copy of it
/// is ever in the app's storage.
class AndroidChatFileSaver implements ChatFileSaver {
  const AndroidChatFileSaver();

  static const channel = MethodChannel('dzeroth/save_file');

  @override
  Future<ChatFileSink?> create(String name, String mimeType) async {
    final id = await channel.invokeMethod<int>('create', {
      'name': name,
      'mimeType': mimeType,
    });
    return id == null ? null : _Sink(id);
  }
}

class _Sink implements ChatFileSink {
  _Sink(this._id);

  final int _id;

  @override
  Future<void> add(Uint8List bytes) => AndroidChatFileSaver.channel
      .invokeMethod('write', {'id': _id, 'bytes': bytes});

  @override
  Future<void> close() =>
      AndroidChatFileSaver.channel.invokeMethod('close', {'id': _id});

  @override
  Future<void> abandon() =>
      AndroidChatFileSaver.channel.invokeMethod('abandon', {'id': _id});
}
