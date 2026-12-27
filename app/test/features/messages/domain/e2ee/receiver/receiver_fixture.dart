import 'dart:typed_data';

import 'package:dzeroth/core/crypto/mls_derivations.dart';
import 'package:dzeroth/core/crypto/mls_pair.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/message_receiver.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/receive_record.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

const c1 = '11111111111111111111111111111111';

/// A message id of the server's shape (32 lower-case hex).
String mid(int n) => n.toRadixString(16).padLeft(32, '0');

final Uint8List reportKeyBytes = Uint8List.fromList(List.filled(32, 7));

Uint8List messageBytes(String text) =>
    encodeMessageContent(text: text, reportKey: reportKeyBytes);

class ReceiverFixture {
  late RigCrypto rig;
  late RigPeer bob;
  late RigOffer offer;
  late DateTime t0;

  ReceiverFixture() {
    tearDown(() async {
      final refused = rig.server.refusedAcks.length;
      final unexpected = [...rig.unexpected];
      await rig.dispose();
      expect(refused, 0, reason: 'the rig refused an AckWelcomes call');
      // A swallowed UnimplementedError (a MessagingStore call on the rig's
      // repository) would be reported here.
      expect(unexpected, isEmpty, reason: 'unexpected pipeline errors');
    });
  }

  /// This device joins [c1] from bob's welcome (generation 1, accepted),
  /// with [others] in the group; bob is pinned `theirs` by attribution.
  Future<void> setUpJoined({
    List<RigPeer> others = const [],
    int pageSize = kEpochPageSize,
  }) async {
    rig = await RigCrypto.create(epochPageSize: pageSize);
    bob = await RigPeer.create('bob');
    rig.keys.peers['ref-bob'] = [rigKeyDevice(bob.idString, bob.key)];
    for (final o in others) {
      rig.keys.own.add(rigKeyDevice(o.idString, o.key));
    }
    await rig.accept(c1);
    rig.header(c1, 'ref-bob');
    offer = await rig.offer(
      c1,
      bob,
      others: [for (final o in others) await o.keyPackage()],
    );
    expect(await rig.crypto.processWelcomes(), [c1]);
    t0 = rig.clock.now();
    // Engine call counts in a test start after the join.
    rig.device.engine.calls.clear();
  }

  RigGroup bobGroup() => offer.add.group;

  /// [g]'s owner encrypts [bytes] (default: a MessageContent of [text]) and
  /// the server stores it as message [n], created [at] after t0.
  Future<pb.Message> say(
    RigGroup g,
    int n, {
    String text = 'hello',
    Duration at = Duration.zero,
    bool fromSelf = false,
    Uint8List? bytes,
    Uint8List? commitment,
    int generation = 1,
    String conversation = c1,
    bool control = false,
  }) async {
    final content = bytes ?? messageBytes(text);
    final r = await g.owner.engine.encrypt(g.owner.state, g.state, content);
    g.state = r.groupState;
    final m = pb.Message(
      id: mid(n),
      conversationId: conversation,
      fromSelf: fromSelf,
      state: MessageState.MESSAGE_STATE_VISIBLE,
      createdAt: ts.Timestamp.fromDateTime(t0.add(at)),
      ciphertext: r.ciphertext,
      mlsGeneration: Int64(generation),
      mlsEpoch: Int64(r.epoch),
      reportCommitment: commitment ?? reportCommitment(content),
      controlMessage: control,
    );
    rig.server.addMessage(m);
    return m;
  }

  /// This device encrypts [text] on its stored group without saving the
  /// result (a send whose local records are gone), stored by the server as
  /// message [n] with [fromSelf].
  Future<pb.Message> sayOwn(
    int n, {
    String text = 'mine',
    bool fromSelf = true,
    Duration at = Duration.zero,
  }) async {
    final v = rig.device.vault;
    final g = (await v.group(c1, 1))!;
    final content = messageBytes(text);
    final r = await rig.device.engine.inner.encrypt(
      (await v.deviceState())!,
      g.state,
      content,
    );
    final m = pb.Message(
      id: mid(n),
      conversationId: c1,
      fromSelf: fromSelf,
      state: MessageState.MESSAGE_STATE_VISIBLE,
      createdAt: ts.Timestamp.fromDateTime(t0.add(at)),
      ciphertext: r.ciphertext,
      mlsGeneration: Int64(1),
      mlsEpoch: Int64(r.epoch),
      reportCommitment: reportCommitment(content),
    );
    rig.server.addMessage(m);
    return m;
  }

  /// Bob commits a self-update on the server's current pair; returns it.
  Future<MlsPair> bobSelfUpdate() async {
    final g = bobGroup();
    final at = rig.server.current(c1);
    final c = await bob.engine.selfUpdate(bob.state, g.state);
    g.state = await bob.engine.confirmCommit(bob.state, c.groupState);
    rig.server.addCommit(c1, at, c.commit, fromUser: 'user-b');
    return at;
  }

  Future<StoredMessage?> row(String id) => rig.device.vault.message(c1, id);

  Future<ConversationSync> sync() async =>
      (await rig.device.vault.conversation(c1))!.sync;

  Future<Uint8List> groupState() async =>
      (await rig.device.vault.group(c1, 1))!.state;

  Future<void> putOutbox({
    required String expectedId,
    required Uint8List ciphertext,
    required Uint8List content,
    String key = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  }) => rig.device.vault.transaction(
    (tx) => tx.putOutbox(
      OutboxItem(
        idempotencyKey: key,
        localId: key,
        expectedMessageId: expectedId,
        conversationId: c1,
        generation: 1,
        epoch: 1,
        ciphertext: ciphertext,
        reportCommitment: reportCommitment(content),
        content: content,
        createdAtMicros: t0.microsecondsSinceEpoch,
      ),
    ),
  );

  int processedCount(List<int> wire) =>
      rig.device.engine.processed.where((w) => rigEq(w, wire)).length;

  /// Bob's messages [from] .. [from] + [count] - 1 at (1, current epoch),
  /// one millisecond apart from [start] after t0.
  Future<List<pb.Message>> sayMany(
    int from,
    int count, {
    Duration start = Duration.zero,
  }) async => [
    for (var i = 0; i < count; i++)
      await say(bobGroup(), from + i, at: start + Duration(milliseconds: i)),
  ];

  /// A message of (1, [epoch]), a pair the server has no commit for, stored
  /// as message [n] created [at] after t0.
  void noCommitMessage(int n, int epoch, Duration at) => rig.server.addMessage(
    pb.Message(
      id: mid(n),
      conversationId: c1,
      state: MessageState.MESSAGE_STATE_VISIBLE,
      createdAt: ts.Timestamp.fromDateTime(t0.add(at)),
      ciphertext: [1, 2, 3],
      reportCommitment: List.filled(32, 1),
      mlsGeneration: Int64(1),
      mlsEpoch: Int64(epoch),
    ),
  );

  /// The stored receive record, as stored (not normalized).
  Future<ReceiveRecord> receiveRecord() =>
      ReceiveRecords().read(rig.device.vault, c1);

  /// Stores [r] as the receive record (as a transaction would leave it).
  Future<void> putReceiveRecord(ReceiveRecord r) =>
      rig.device.vault.transaction((tx) => ReceiveRecords().putIn(tx, c1, r));

  /// The reconcile walk of [conversation] has REALLY disarmed its entry
  /// (step 2b: the pass that saved the since token listed the tombstones
  /// to the end, and that last page's transaction cleared the entry). A
  /// deferred message is never given to the engine by a retry while the
  /// entry stands (step 2a fix round 2), so a test that needs an engine
  /// retry checks this first. It writes nothing: until step 2b this helper
  /// wrote `rec: null` itself.
  Future<void> reconciled([String conversation = c1]) async {
    final v = rig.device.vault;
    final r = await ReceiveRecords().read(v, conversation);
    expect((await v.conversation(conversation))!.sync.sinceToken, isNotEmpty);
    expect(r.rec, isNull, reason: 'the reconcile walk did not disarm');
    expect(rig.server.calls, contains('listMessageTombstones'));
  }

  /// The ordered epoch requests for [pair] (page tokens, in order).
  List<String> orderedTokens(MlsPair pair) => [
    for (final r in rig.server.epochRequests)
      if (r.pair == pair &&
          r.order == EpochMessageOrder.EPOCH_MESSAGE_ORDER_CREATED_AT)
        r.token,
  ];

  int epochCalls() =>
      rig.server.calls.where((c) => c == 'listEpochMessages').length;

  /// A first pull with nothing to receive: the open walk ends and the since
  /// token is saved (later probes take the fast path).
  Future<String> prime() async {
    final out = await rig.receiver.pullLive(c1);
    expect(out.kind, ReceiveOutcomeKind.complete);
    final token = (await sync()).sinceToken;
    expect(token, isNotEmpty);
    return token;
  }
}

Duration seconds(int n) => Duration(seconds: n);
