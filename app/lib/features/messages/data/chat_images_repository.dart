import 'dart:async';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../domain/chat_images.dart';
import 'messaging_repository.dart' show kMlsRpcTimeout;

/// [ChatImagesApi] over `MessagingService` (behind the `chat_media` flag's
/// gate) and a bare [http.Client] for the signed URLs, never the API client,
/// so no auth header reaches Cloud Storage. Logs nothing.
class ChatImagesRepository implements ChatImagesApi {
  ChatImagesRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
    required http.Client httpClient,
    Duration transferTimeout = const Duration(seconds: 60),
  }) : _api = apiClient,
       _gate = gate,
       _http = httpClient,
       _transferTimeout = transferTimeout;

  final ApiClient _api;
  final ServiceFeatureGate _gate;
  final http.Client _http;
  final Duration _transferTimeout;

  Future<T> _call<T>(Future<T> Function() call) => _gate.run(
    () => call().timeout(
      kMlsRpcTimeout,
      onTimeout: () => throw const NetworkException('timed out'),
    ),
  );

  @override
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  ) => _call(() => _api.messaging.createChatMediaUpload(request));

  @override
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request) => _call(
    () async => (await _api.messaging.getChatMediaDownload(request)).url,
  );

  @override
  Future<void> put(
    String url,
    Map<String, String> headers,
    Stream<Uint8List> body,
    int length, {
    void Function(double sent)? onProgress,
  }) async {
    final request = _Upload(Uri.parse(url), body, length, onProgress)
      ..headers.addAll(headers);
    final int status;
    try {
      final response = await _http
          .send(request)
          .timeout(_transferTimeout + Duration(seconds: length ~/ _slowest));
      await response.stream.drain<void>();
      status = response.statusCode;
    } on TimeoutException {
      throw const NetworkException('The upload timed out.');
    } on Exception {
      throw const NetworkException('The upload could not reach the server.');
    }
    // 412: create-only URL, the object is already there (a lost answer).
    if (status == 412 || (status >= 200 && status < 300)) return;
    throw const ChatImageException('The photo could not be sent.');
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes, int? from}) async {
    final http.StreamedResponse response;
    try {
      final request = http.Request('GET', Uri.parse(url));
      if (from != null) {
        request.headers['Range'] = 'bytes=$from-${from + maxBytes - 1}';
      }
      response = await _http.send(request).timeout(_transferTimeout);
    } on TimeoutException {
      throw const NetworkException('The photo timed out.');
    } on Exception {
      throw const NetworkException('The photo could not be loaded.');
    }
    if (response.statusCode == 404) {
      await response.stream.drain<void>();
      throw const ChatImageException(kChatFileExpired);
    }
    // The whole object for a range of it is not what was asked.
    if (response.statusCode != (from == null ? 200 : 206)) {
      await response.stream.drain<void>();
      throw const NetworkException('The photo could not be loaded.');
    }
    final out = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(_transferTimeout)) {
      out.add(chunk);
      if (out.length > maxBytes) {
        throw const ChatImageException('This photo is damaged.');
      }
    }
    return out.takeBytes();
  }
}

/// The slowest network a transfer is given time for, in bytes a second.
const _slowest = 20 * 1024;

/// A PUT that is read in pieces, so [onProgress] follows the socket. A browser
/// takes the whole body at once: there it stays silent.
class _Upload extends http.BaseRequest {
  _Upload(Uri url, this._body, this._length, this._onProgress)
    : super('PUT', url) {
    contentLength = _length;
  }

  static const _piece = 32 * 1024;

  final Stream<Uint8List> _body;
  final int _length;
  final void Function(double sent)? _onProgress;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(kIsWeb ? _body : _pieces());
  }

  Stream<List<int>> _pieces() async* {
    var sent = 0;
    await for (final part in _body) {
      for (var at = 0; at < part.length; at += _piece) {
        _onProgress?.call(sent / _length);
        final to = min(at + _piece, part.length);
        yield Uint8List.sublistView(part, at, to);
        sent += to - at;
      }
    }
    _onProgress?.call(1);
  }
}
