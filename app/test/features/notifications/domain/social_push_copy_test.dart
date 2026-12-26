import 'dart:io';

import 'package:dzeroth/features/notifications/domain/social_push_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every push type the server names says what happened', () {
    // The service worker lists the types that open a community or a plan.
    final worker = File('web/firebase-messaging-sw.js').readAsStringSync();
    final types = RegExp("'((?:community|beacon)_[a-z_]+)'")
        .allMatches(worker)
        .map((m) => m[1]!)
        .toSet();
    expect(types.length, greaterThan(10));
    final fallback = socialPushCopy('something_new');
    for (final type in types) {
      final copy = socialPushCopy(type);
      expect(copy.title, isNot(fallback.title), reason: type);
      expect(copy.action, isNot(fallback.action), reason: type);
    }
  });
}
