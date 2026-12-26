import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/e2ee_pipeline_harness.dart';
import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

// Message controls against a server that keeps the real one's rules.

const _c = '11111111111111111111111111111111';
const _ref = ThreadRef.conversation(_c);

void main() {
  late PipelineHarness h;
  late EncryptedMessagingImpl port;

  setUp(() async {
    h = await PipelineHarness.create();
    final bob = await RigPeer.create('bob');
    h.rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
    port = EncryptedMessagingImpl(h.pipeline);
    await h.offer(_c, bob);
    await h.ready();
  });
  tearDown(() => h.dispose());

  test('delete for everyone removes the ciphertext the server holds', () async {
    final seen = <EncryptedThread>[];
    final sub = port.watchThread(_ref).listen(seen.add);
    addTearDown(sub.cancel);
    await port.send(to: _ref, localId: 'l1', text: 'a mistake');

    DecryptedMessage? sent() => seen.lastOrNull?.entries
        .whereType<DecryptedMessage>()
        .where(
          (m) => m.text == 'a mistake' && m.progress == SendProgress.delivered,
        )
        .firstOrNull;
    for (var i = 0; i < 1000 && sent() == null; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final id = sent()!.id;
    expect(h.rig.server.holdsCiphertext(_c, id), isTrue);

    expect(await port.deleteForEveryone(_c, id), MessageControlResult.done);
    await h.settle();
    expect(h.rig.server.holdsCiphertext(_c, id), isFalse);
  });
}
