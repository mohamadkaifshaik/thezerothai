import 'package:dzeroth/features/keys/domain/device_keys_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/rigs/device_keys_rig.dart';

// Keys audit K-3: the device state is sealed as one value of at most 1 MiB,
// and every unused one-time package's private part stays in it. Past
// kDeviceStateSoftLimit no one-time packages are generated; past
// kDeviceStateHardLimit nothing is.

const _a = 'user-a';
const _hour = Duration(hours: 1);

void main() {
  late DeviceKeysRig rig;

  setUp(() {
    rig = DeviceKeysRig();
  });

  List<String> reported() => rig.reported.map((e) => e.toString()).toList();

  Future<void> nextRun() async {
    rig.advance(_hour);
    await rig.service.onAppResumed();
  }

  test('the limits leave room under the 1 MiB seal, the soft one first', () {
    expect(kDeviceStateSoftLimit, lessThan(kDeviceStateHardLimit));
    expect(kDeviceStateHardLimit, lessThan(1024 * 1024));
    // One whole batch added just under the soft limit stays under the hard
    // one: a private package takes about 10.3 KB (measured on the real engine
    // in crypto/dzmls/tests/post_quantum.rs).
    const batch = (kKeyPackagePoolTarget + 1) * 10400;
    expect(kDeviceStateSoftLimit + batch, lessThan(kDeviceStateHardLimit));
  });

  test('past the soft limit only a last-resort package is generated and '
      'sent, reported once', () async {
    rig
      ..stateSoftLimit = 1
      ..launch();
    await rig.signIn(_a);

    expect(rig.engine.generated, [(0, true)]);
    final upload = rig.server.uploads.single;
    expect(upload.keyPackages, isEmpty);
    expect(upload.lastResortKeyPackage, isNotEmpty);
    expect(rig.devices.values.single.lastResort, isNotNull);
    expect(rig.service.status.value, DeviceKeysStatus.ready);
    expect(reported(), ['DeviceKeysError(stateFull)']);

    // The server holds the last-resort package, so the next run has nothing
    // it may generate: no engine call, no upload, not reported again.
    await nextRun();
    expect(rig.engine.generated, [(0, true)]);
    expect(rig.server.uploads, hasLength(1));
    expect(
      rig.service.status.value,
      const DeviceKeysStatus.failed(retryable: true),
    );
    expect(reported(), ['DeviceKeysError(stateFull)']);
  });

  test('past the hard limit nothing is generated, a last-resort package '
      'included', () async {
    rig
      ..stateSoftLimit = 1
      ..stateHardLimit = 1
      ..launch();
    await rig.signIn(_a);

    expect(rig.engine.generated, isEmpty);
    expect(rig.server.uploads, isEmpty);
    expect(
      rig.service.status.value,
      const DeviceKeysStatus.failed(retryable: true),
    );
    expect(reported(), ['DeviceKeysError(stateFull)']);
  });

  test('under the limits generation is unchanged', () async {
    rig.launch();
    await rig.signIn(_a);
    expect(rig.engine.generated, [(kKeyPackagePoolTarget, true)]);
    expect(
      rig.server.uploads.single.keyPackages,
      hasLength(kKeyPackagePoolTarget),
    );
    expect(reported(), isEmpty);
  });
}
