// The contract of the native vault key channel (`dzeroth/vault_key`,
// VaultKeyChannel.kt) on a real Android Keystore: what it stores, what it
// refuses, and the error code of each refusal. The Dart cipher decides from
// those codes whether a vault's key is lost, and its own tests
// (test/core/vault/cipher/vault_cipher_android_test.dart) use a fake channel.
//   cd app && flutter test integration_test/vault_key_channel_test.dart -d <serial>
// `key_lost` is not covered: no call can damage a stored key on purpose.
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _channel = MethodChannel('dzeroth/vault_key');

final bool _isAndroid =
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Uint8List _key(int seed) {
  final random = Random(seed);
  return Uint8List.fromList(List.generate(32, (_) => random.nextInt(256)));
}

Future<void> _wrap(Object? alias, Object? dataKey) =>
    _channel.invokeMethod<void>('wrap', {'alias': alias, 'dataKey': dataKey});

Future<Uint8List?> _unwrap(Object? alias) =>
    _channel.invokeMethod<Uint8List>('unwrap', {'alias': alias});

Future<void> _delete(Object? alias) =>
    _channel.invokeMethod<void>('delete', {'alias': alias});

/// The refusal [code], with a message and no details: exception text or key
/// bytes never come back.
Matcher _refused(String code) => throwsA(
  isA<PlatformException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', isNotEmpty)
      .having((e) => e.details, 'details', isNull),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('vault key channel', skip: !_isAndroid, () {
    late String alias;
    var serial = 0;

    setUp(() {
      // A fresh alias per test (and per run), so reruns start clean.
      alias =
          'dzeroth.vault.it-${DateTime.now().microsecondsSinceEpoch}-'
          '${serial++}';
    });

    tearDown(() => _delete(alias));

    testWidgets('a wrapped key unwraps to the same bytes, every time', (
      tester,
    ) async {
      final key = _key(1);
      await _wrap(alias, key);
      expect(await _unwrap(alias), key);
      expect(await _unwrap(alias), key);
    });

    testWidgets('unwrap of an alias that stores nothing is no_key', (
      tester,
    ) async {
      await expectLater(_unwrap(alias), _refused('no_key'));
    });

    testWidgets('a second wrap is refused and the first key stays', (
      tester,
    ) async {
      final first = _key(1);
      await _wrap(alias, first);
      await expectLater(_wrap(alias, _key(2)), _refused('exists'));
      expect(await _unwrap(alias), first);
    });

    testWidgets('two wraps at once store one key', (tester) async {
      final keys = [_key(1), _key(2)];
      final codes = await Future.wait([
        for (final key in keys)
          _wrap(alias, key).then(
            (_) => 'stored',
            onError: (Object e) => (e as PlatformException).code,
          ),
      ]);
      expect(codes, unorderedEquals(['stored', 'exists']));
      expect(await _unwrap(alias), keys[codes.indexOf('stored')]);
    });

    testWidgets('keys of two aliases are independent', (tester) async {
      final other = '$alias-other';
      addTearDown(() => _delete(other));
      await _wrap(alias, _key(1));
      await _wrap(other, _key(2));
      await _delete(alias);
      await expectLater(_unwrap(alias), _refused('no_key'));
      expect(await _unwrap(other), _key(2));
    });

    testWidgets('delete is idempotent, and the alias can be used again', (
      tester,
    ) async {
      await _delete(alias);
      await _wrap(alias, _key(1));
      await _delete(alias);
      await _delete(alias);
      await expectLater(_unwrap(alias), _refused('no_key'));
      await _wrap(alias, _key(2));
      expect(await _unwrap(alias), _key(2));
    });

    testWidgets('bad arguments are unavailable and store nothing', (
      tester,
    ) async {
      for (final size in [0, 16, 31, 33]) {
        await expectLater(
          _wrap(alias, Uint8List(size)),
          _refused('unavailable'),
          reason: 'a key of $size bytes',
        );
      }
      await expectLater(_wrap(alias, 'text'), _refused('unavailable'));
      await expectLater(_wrap(alias, null), _refused('unavailable'));
      await expectLater(_unwrap(alias), _refused('no_key'));

      // An alias outside the vault's own names is never touched.
      for (final bad in ['other.app.key', '', null, 7]) {
        await expectLater(_wrap(bad, _key(1)), _refused('unavailable'));
        await expectLater(_unwrap(bad), _refused('unavailable'));
        await expectLater(_delete(bad), _refused('unavailable'));
      }
      await expectLater(
        _channel.invokeMethod<void>('unwrap', 'not a map'),
        _refused('unavailable'),
      );
    });

    testWidgets('an unknown method is not implemented', (tester) async {
      await expectLater(
        _channel.invokeMethod<void>('export', {'alias': alias}),
        throwsA(isA<MissingPluginException>()),
      );
    });
  });
}
