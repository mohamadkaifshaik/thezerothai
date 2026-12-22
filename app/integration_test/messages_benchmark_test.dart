// The messages benchmark (test/benchmark/messages_benchmark_test.dart) on a
// device, compiled in profile mode. scripts/bench-messages-phone.sh runs it.
// Every result is a "BENCH {...}" line of the output.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/benchmark/messages_benchmark_test.dart' as benchmark;

/// The test vaults go to the app's own cache directory: Android gives an app no
/// other temporary one it may write to.
final class _AppTemp extends IOOverrides {
  @override
  Directory getSystemTempDirectory() =>
      Directory('/data/data/com.dzeroth.dzeroth/cache');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    if (Platform.isAndroid) IOOverrides.global = _AppTemp();
  });
  benchmark.main();
}
