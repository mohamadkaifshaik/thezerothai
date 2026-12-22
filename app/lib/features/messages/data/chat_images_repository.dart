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
    Uint8List body, {
    void Function(double sent)? onProgress,
  }) async {
    final request = _Upload(Uri.parse(url), body, onProgress)
      ..headers.addAll(headers);
    final int status;
    try {
      final response = await _http.send(request).timeout(_transferTimeout);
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
  Future<Uint8List> get(String url, {required int maxBytes}) async {
    final http.StreamedResponse response;
    try {
      response = await _http
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(_transferTimeout);
    } on TimeoutException {
      throw const NetworkException('The photo timed out.');
    } on Exception {
      throw const NetworkException('The photo could not be loaded.');
    }
    if (response.statusCode == 404) {
      await response.stream.drain<void>();
      throw const ChatImageException('This photo has expired.');
    }
    if (response.statusCode != 200) {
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

/// A PUT that is read in pieces, so [onProgress] follows the socket. A browser
/// takes the whole body at once: there it stays silent.
class _Upload extends http.BaseRequest {
  _Upload(Uri url, this._body, this._onProgress) : super('PUT', url) {
    contentLength = _body.length;
  }

  static const _piece = 32 * 1024;

  final Uint8List _body;
  final void Function(double sent)? _onProgress;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(kIsWeb ? Stream.value(_body) : _pieces());
  }

  Stream<List<int>> _pieces() async* {
    for (var at = 0; at < _body.length; at += _piece) {
      _onProgress?.call(at / _body.length);
      yield Uint8List.sublistView(_body, at, min(at + _piece, _body.length));
    }
    _onProgress?.call(1);
  }
}
