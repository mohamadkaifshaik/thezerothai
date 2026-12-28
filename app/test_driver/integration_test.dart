import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// The port the test fetches the MLS vectors from: 8089, or the
/// MLS_VECTORS_PORT environment variable (pass the same number to the app as
/// `--dart-define=MLS_VECTORS_PORT=n`). The vectors live outside the app's
/// asset list (so release builds do not ship them); the driver serves them for
/// the length of the run.
final _vectorsPort =
    int.tryParse(Platform.environment['MLS_VECTORS_PORT'] ?? '') ?? 8089;

/// Prints what web/drift_worker.js reported in the browser console: the
/// exceptions behind a bare sqlite "SQL logic error" (web/DRIFT_WEB_SETUP.md).
/// Only the worker's own lines, which carry no SQL, names or rows; the rest of
/// the console stays out of the CI log. Nothing off the web.
Future<void> _printDriftWorkerErrors() async {
  final uri = Platform.environment['DRIVER_SESSION_URI'];
  final id = Platform.environment['DRIVER_SESSION_ID'];
  if (uri == null || id == null) return;
  final client = HttpClient();
  try {
    final request = await client.postUrl(
      Uri.parse(uri).resolve('session/$id/se/log'),
    );
    // ChromeDriver takes no chunked body: the length has to be known.
    final query = utf8.encode(jsonEncode({'type': 'browser'}));
    request.headers.contentType = ContentType.json;
    request.contentLength = query.length;
    request.add(query);
    final response = await request.close();
    final body = jsonDecode(await utf8.decodeStream(response)) as Map;
    for (final entry in body['value'] as List) {
      final message = '${(entry as Map)['message']}';
      final start = message.indexOf('[drift worker] ');
      if (start >= 0) stdout.writeln(message.substring(start));
    }
  } catch (e) {
    // Diagnostics only: never the reason a run fails.
    stdout.writeln('No browser console to read: ${e.runtimeType}');
  } finally {
    client.close();
  }
}

Future<void> main() async {
  // The driver runs on the VM with `app/` as its working directory, so it reads
  // the one committed copy of the vectors, in the repo's testdata/.
  final vectors = File('../testdata/mls/vectors-v2.json');
  if (!vectors.existsSync()) {
    throw StateError('run flutter drive from app/: ${vectors.path} not found');
  }
  final server = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    _vectorsPort,
  );
  server.listen((request) {
    if (request.uri.path == '/feed-clip.mp4') {
      request.response
        ..headers.set('Access-Control-Allow-Origin', '*')
        ..headers.contentType = ContentType('video', 'mp4')
        ..add(
          File('integration_test/fixtures/feed-clip.mp4').readAsBytesSync(),
        );
      request.response.close();
      return;
    }
    request.response
      ..headers.set('Access-Control-Allow-Origin', '*')
      ..headers.contentType = ContentType.json
      ..add(vectors.readAsBytesSync());
    request.response.close();
  });
  try {
    // What a test reports (binding.reportData) lands in
    // build/integration_response_data.json, on failure too.
    await integrationDriver(
      writeResponseOnFailure: true,
      responseDataCallback: (data) async {
        await writeResponseData(data);
        await _printDriftWorkerErrors();
      },
    );
  } finally {
    await server.close(force: true);
  }
}
