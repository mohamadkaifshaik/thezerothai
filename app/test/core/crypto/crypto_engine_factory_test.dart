import 'dart:io';
import 'dart:typed_data';

import 'package:dzeroth/core/crypto/crypto_engine_factory.dart';
import 'package:dzeroth/core/crypto/crypto_engine_factory_io.dart';
import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/crypto/native_crypto_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('concurrent native calls share one failed initialization', () async {
    var attempts = 0;
    final engine = NativeCryptoEngine.forTesting(() async {
      attempts++;
      throw StateError('private loader details');
    });
    Future<void> call() => expectLater(
      engine.wireEpoch(Uint8List(4)),
      throwsA(
        isA<NativeLoadFailure>().having(
          (e) => e.libraryUnavailable,
          'missing library',
          false,
        ),
      ),
    );
    await Future.wait([call(), call()]);
    await Future.wait([call(), call()]);
    expect(attempts, 1);
  });

  test('the factory throws UnsupportedError off Android and web', () {
    // The VM test host is Linux, macOS or Windows, never Android.
    expect(Platform.isAndroid, isFalse);
    expect(createCryptoEngine, throwsUnsupportedError);
    expect(
      () => createIoCryptoEngine(isAndroid: false),
      throwsUnsupportedError,
    );
  });

  test('on Android the factory returns the native engine', () {
    expect(createIoCryptoEngine(isAndroid: true), isA<NativeCryptoEngine>());
  });

  test('without the native library every call stays unavailable', () async {
    // The VM has no libdzmls_flutter, so loading it fails: the engine must turn
    // that into NativeLoadFailure on every call, not throw an Error.
    final engine = NativeCryptoEngine();
    final id = Uint8List(16);
    for (var i = 0; i < 2; i++) {
      await expectLater(
        engine.createDevice(id),
        throwsA(
          isA<NativeLoadFailure>()
              .having((e) => e.libraryUnavailable, 'missing library', true)
              .having((e) => e.code, 'code', MlsErrorCode.unavailable),
        ),
      );
    }
    await expectLater(
      engine.wireEpoch(id),
      throwsA(
        isA<NativeLoadFailure>()
            .having((e) => e.libraryUnavailable, 'missing library', true)
            .having((e) => e.code, 'code', MlsErrorCode.unavailable),
      ),
    );
  });
}
