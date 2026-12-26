import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// An Android message notification offers no typed reply. The one it had kept
// the text in the clear until the app was next opened, showed it as sent
// before anything was, and lost it in silence when the vault was not open yet.
// One that comes back has to encrypt and send in the background.
void main() {
  test('no Android source takes a typed reply from a notification', () {
    final offenders = [
      for (final f in Directory(
        'android/app/src',
      ).listSync(recursive: true).whereType<File>())
        if (RegExp(r'\.(kt|java|xml)$').hasMatch(f.path) &&
            RegExp('RemoteInput|INLINE_REPLY').hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
