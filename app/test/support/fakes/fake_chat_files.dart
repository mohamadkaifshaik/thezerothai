import 'dart:typed_data';

import 'package:dzeroth/features/messages/domain/chat_files.dart';

class FakePickedFile implements PickedChatFile {
  FakePickedFile(this.name, this.bytes, {int? length})
    : length = length ?? bytes.length;

  @override
  final String name;
  final Uint8List bytes;
  @override
  final int length;
  bool disposed = false;

  @override
  String get mimeType => 'application/pdf';

  @override
  Future<Uint8List> read(int from, int to) async =>
      Uint8List.sublistView(bytes, from, to);

  @override
  Future<void> dispose() async => disposed = true;
}

class FakeFilePicker implements ChatFilePicker {
  FakePickedFile? next;

  @override
  Future<PickedChatFile?> pick() async => next;
}

/// Saves into [saved]; [create] answers null while [refused].
class FakeFileSaver implements ChatFileSaver {
  final saved = <String, List<int>>{};
  final abandoned = <String>[];
  bool refused = false;

  @override
  Future<ChatFileSink?> create(String name, String mimeType) async =>
      refused ? null : _Sink(this, name);
}

class _Sink implements ChatFileSink {
  _Sink(this._to, this._name);

  final FakeFileSaver _to;
  final String _name;
  final _bytes = <int>[];

  @override
  Future<void> add(Uint8List bytes) async => _bytes.addAll(bytes);

  @override
  Future<void> close() async => _to.saved[_name] = _bytes;

  @override
  Future<void> abandon() async => _to.abandoned.add(_name);
}
