import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'emulator_session.dart';

/// The IndexedDB database where the Firebase Auth web SDK saves the session.
const _firebaseAuthDatabase = 'firebaseLocalStorageDb';

/// The localStorage key prefix of a session saved without IndexedDB.
const _firebaseAuthUserPrefix = 'firebase:authUser:';

/// Deletes the sign-in the Firebase Auth web SDK saved, unless FlutterFire
/// will switch [appName] to the emulator before checking it
/// ([forgetsEmulatorSession]). Call before `Firebase.initializeApp`, and only
/// in emulator builds.
Future<void> forgetSavedEmulatorSession(String appName) async {
  final location = globalContext['location'];
  final host = location.isA<JSObject>()
      ? ((location as JSObject)['hostname'] as JSString?)?.toDart ?? ''
      : '';
  final session = globalContext['sessionStorage'];
  final savedOrigin = session.isA<JSObject>()
      ? ((session as JSObject).callMethod(
          'getItem'.toJS,
          flutterFireEmulatorOriginKey(appName).toJS,
        ) as JSString?)?.toDart
      : null;
  if (!forgetsEmulatorSession(
    debug: kDebugMode,
    host: host,
    savedOrigin: savedOrigin,
  )) {
    return;
  }
  _forgetLocalStorageSession();
  await _deleteDatabase(_firebaseAuthDatabase);
}

void _forgetLocalStorageSession() {
  final storage = globalContext['localStorage'];
  if (!storage.isA<JSObject>()) return;
  final local = storage as JSObject;
  final length = (local['length'] as JSNumber?)?.toDartInt ?? 0;
  final stale = <String>[];
  for (var i = 0; i < length; i++) {
    final key = (local.callMethod('key'.toJS, i.toJS) as JSString?)?.toDart;
    if (key != null && key.startsWith(_firebaseAuthUserPrefix)) stale.add(key);
  }
  for (final key in stale) {
    local.callMethod('removeItem'.toJS, key.toJS);
  }
}

/// Deletes an IndexedDB database; waits at most two seconds (a blocked
/// delete finishes once the page that holds it closes).
Future<void> _deleteDatabase(String name) async {
  final indexedDb = globalContext['indexedDB'];
  if (!indexedDb.isA<JSObject>()) return;
  final done = Completer<void>();
  void finish(JSAny? _) {
    if (!done.isCompleted) done.complete();
  }

  final request = (indexedDb as JSObject).callMethod(
    'deleteDatabase'.toJS,
    name.toJS,
  ) as JSObject;
  request['onsuccess'] = finish.toJS;
  request['onerror'] = finish.toJS;
  request['onblocked'] = finish.toJS;
  await done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
}
