import 'dart:js_interop';
import 'dart:typed_data';

import '../../domain/chat_files.dart';
import '../voice/blob_url.dart';

ChatFileSaver deviceChatFileSaver() => const WebChatFileSaver();

@JS('document')
external _Document get _document;

extension type _Document._(JSObject _) implements JSObject {
  external _Anchor createElement(String tag);
}

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

/// [ChatFileSaver] in a browser: the finished file is handed over as a
/// download, always as plain bytes, so that a page inside it can never open as
/// one of this site.
class WebChatFileSaver implements ChatFileSaver {
  const WebChatFileSaver();

  @override
  Future<ChatFileSink?> create(String name, String mimeType) async =>
      _Download(name);
}

class _Download implements ChatFileSink {
  _Download(this._name);

  final String _name;
  final _bytes = BytesBuilder(copy: false);

  @override
  Future<void> add(Uint8List bytes) async => _bytes.add(bytes);

  @override
  Future<void> close() async {
    final url = makeBlobUrl(_bytes.takeBytes(), 'application/octet-stream');
    _document.createElement('a')
      ..href = url
      ..download = _name
      ..click();
    // The browser reads it after the click.
    Future<void>.delayed(const Duration(minutes: 1), () => dropBlobUrl(url));
  }

  @override
  Future<void> abandon() async => _bytes.clear();
}
