import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/bootstrap.dart';
import 'app/startup_shell.dart';

void main() {
  final elapsed = Stopwatch()..start();
  void record(String milestone) {
    developer.Timeline.instantSync(
      milestone,
      arguments: {'elapsedMs': elapsed.elapsedMilliseconds},
    );
  }

  // Select path URLs before the shell mounts. Only the real router handles
  // the initial location.
  usePathUrlStrategy();
  runApp(
    StartupShell(
      onFirstFrame: () => record('startup.shell'),
      start: (steps) =>
          bootstrap(steps, onUsableRoute: () => record('startup.usableRoute')),
    ),
  );
}
