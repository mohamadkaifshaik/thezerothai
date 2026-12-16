import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/features/keys/domain/pending_device_removals.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_key_server.dart';
import '../../support/rigs/device_keys_rig.dart';

const _a = 'user-a';
const _b = 'user-b';

connect.ConnectException _unavailable() => keyServerError(
  connect.Code.unavailable,
  common.ErrorReason.ERROR_REASON_UNSPECIFIED,
);

/// Lets the unawaited retry started by the vault-ready hook finish.
Future<void> _settle() async {
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Auth audit P3-5: a sign-out whose RemoveKeyDevice did not go through is
/// sent again at the next sign-in of the same account on this device.
void main() {
  late DeviceKeysRig rig;

  setUp(() {
    rig = DeviceKeysRig();
    rig.pendingRemovals = rig.settingsRemovals();
    rig.launch();
  });

  Future<String> signOutOffline() async {
    await rig.signIn(_a);
    final id = rig.storedId()!;
    rig.server.failNext['remove'] = [_unavailable()];
    await rig.signOut();
    expect(rig.devices.keys, contains(id), reason: 'the removal failed');
    return id;
  }

  test('a confirmed sign-out removal leaves no record', () async {
    await rig.signIn(_a);
    await rig.signOut();
    await _settle();
    expect(rig.devices, isEmpty);
    expect(rig.settings, isEmpty);
  });

  test('the record names the account only by a hash', () async {
    await signOutOffline();
    expect(rig.settings.keys.single, PendingDeviceRemovals.keyFor(_a));
    expect(rig.settings.keys.single, isNot(contains(_a)));
  });

  test('the next sign-in of the same account removes the old device as a '
      'sign-out, keeps the new one, and drops the record', () async {
    final old = await signOutOffline();
    rig.launch();
    await rig.signIn(_a);
    await _settle();
    final fresh = rig.storedId()!;
    expect(fresh, isNot(old));
    expect(rig.devices.keys, [fresh]);
    final retried = rig.server.removals.last;
    expect(retried.deviceId, old);
    expect(retried.reason.name, 'REMOVE_REASON_SIGN_OUT');
    expect(rig.settings, isEmpty);
  });

  test('another account never sends it', () async {
    final old = await signOutOffline();
    rig.launch();
    final before = rig.server.removals.length;
    await rig.signIn(_b);
    await _settle();
    expect(rig.server.removals, hasLength(before));
    expect(rig.devices.keys, contains(old));
    expect(rig.settings, hasLength(1));
  });

  test('still offline at the retry: the record stays for next time', () async {
    await signOutOffline();
    rig.launch();
    rig.server.failNext['remove'] = [_unavailable()];
    await rig.signIn(_a);
    await _settle();
    expect(rig.settings, hasLength(1));
  });

  test('a record past the max age is dropped unsent', () async {
    await signOutOffline();
    rig.advance(PendingDeviceRemovals.kMaxAge + const Duration(hours: 1));
    rig.launch();
    final before = rig.server.removals.length;
    await rig.signIn(_a);
    await _settle();
    expect(rig.server.removals.length, before);
    expect(rig.settings, isEmpty);
  });

  test(
    'a failed sign-out re-registers the same id and forgets the record',
    () async {
      await rig.signIn(_a);
      rig.server.failNext['remove'] = [_unavailable()];
      await rig.session.beforeExplicitSignOut(_a);
      expect(rig.settings, hasLength(1));
      await rig.service.onSignOutFailed(_a);
      expect(rig.settings, isEmpty);
    },
  );
}
