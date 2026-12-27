import 'package:dzeroth/app/app_config.dart';
import 'package:dzeroth/app/firebase_env_options.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The background push isolate and the app must name the same project.
  test('each environment has its own Firebase project', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(firebaseOptionsFor(FirebaseEnv.dev).projectId, 'dzeroth-dev');
    expect(firebaseOptionsFor(FirebaseEnv.prod).projectId, 'dzeroth-prod');
  });
}
