import 'dart:io' as io;

import 'package:connectrpc/connect.dart' show HttpClient;
import 'package:connectrpc/io.dart' as connect_io;

/// HTTP/1.1 client backed by `dart:io`, used on Android, iOS, desktop.
///
/// [kConnectTimeout] bounds opening a connection (audit H3): `dart:io` has no
/// default, so a dead network could hold a call in the connect step for as
/// long as the OS allows. The whole call is bounded by `DeadlineInterceptor`.
HttpClient createPlatformHttpClient() {
  return connect_io.createHttpClient(
    io.HttpClient()
      ..connectionTimeout = kConnectTimeout
      ..idleTimeout = const Duration(seconds: 15),
  );
}

/// How long opening a connection may take before the call fails.
const Duration kConnectTimeout = Duration(seconds: 10);
