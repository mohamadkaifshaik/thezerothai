import 'dart:async';
import 'dart:typed_data';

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
    Uint8List body,
  ) async {
    final request = http.Request('PUT', Uri.parse(url))
      ..bodyBytes = body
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
