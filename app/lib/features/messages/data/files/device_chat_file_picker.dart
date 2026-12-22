import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

import '../../domain/chat_files.dart';
import 'picked_copy.dart';

/// [ChatFilePicker] over the device's own file picker.
class DeviceChatFilePicker implements ChatFilePicker {
  const DeviceChatFilePicker();

  @override
  Future<PickedChatFile?> pick() async {
    final file = await openFile();
    if (file == null) return null;
    return _Picked(file, await file.length());
  }
}

class _Picked implements PickedChatFile {
  _Picked(this._file, this.length);

  final XFile _file;
  @override
  final int length;

  @override
  String get name => _file.name;

  @override
  String get mimeType {
    final type = _file.mimeType?.split(';').first.trim().toLowerCase() ?? '';
    return RegExp(r'^[a-z0-9.+-]{1,60}/[a-z0-9.+-]{1,80}$').hasMatch(type)
        ? type
        : 'application/octet-stream';
  }

  @override
  Future<Uint8List> read(int from, int to) async {
    final out = BytesBuilder(copy: false);
    await _file.openRead(from, to).forEach(out.add);
    return out.takeBytes();
  }

  /// Android's picker hands over a copy in the app's cache: it goes.
  @override
  Future<void> dispose() => deletePickedCopy(_file.path);
}
