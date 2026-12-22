import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/group_starter/group_starter.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/sync_budget.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

const c1 = '11111111111111111111111111111111';
const c2 = '22222222222222222222222222222222';
const c3 = '33333333333333333333333333333333';
const bobRef = 'ref-bob';
const myId = 'user-a';

class GroupStarterFixture {
  late RigCrypto rig;
  late RigPeer bob;
  late GroupStarter starter;
  var publicIdsOff = false;
  String? ownId = myId;

  /// When set, a send that carries an init waits for it (the send is in
  /// flight, under the conversation lock).
  Completer<void>? gate;

  GroupStarter build({
    VaultSession? session,
    void Function(Duration delay, void Function() run)? schedule,
  }) => starter = GroupStarter(
    crypto: rig.crypto,
    sender: rig.sender,
    receiver: rig.receiver,
    session: session ?? rig.device.session,
    engine: () => rig.device.engine,
    messaging: rig.messaging,
    keys: rig.keys,
    directory: rig.directory,
    ledger: rig.ledger,
    known: rig.known,
    syncBudget: rig.syncBudget,
    locks: rig.locks,
    contexts: rig.contexts,
    now: rig.clock.now,
    onChanged: rig.changed.add,
    removedElsewhere: () => rig.removedElsewhere,
    ownUserId: () => ownId,
    publicIdsOff: () => publicIdsOff,
    wasRemovedByUser: (id) => rig.wasRemovedByUser(id),
    schedule:
        schedule ?? (delay, run) => rig.scheduled.add((delay: delay, run: run)),
    onUnexpectedError: (e, _) => rig.unexpected.add(e),
  );

  pb.Conversation header(
    String id,
    String ref, {
    bool accepted = true,
    bool encrypted = false,
  }) => pb.Conversation(
    id: id,
    peer: common.AuthorSnapshot(userId: ref),
    folder: Folder.FOLDER_INBOX,
    canReply: true,
    state: accepted
        ? ConversationState.CONVERSATION_STATE_ACCEPTED
        : ConversationState.CONVERSATION_STATE_REQUEST,
    lastMessage: encrypted ? pb.MessagePreview(encrypted: true) : null,
  );

  Future<kpb.ClaimedKeyPackage> packageOf(RigPeer p, {Uint8List? key}) async =>
      kpb.ClaimedKeyPackage(
        deviceId: p.idString,
        signaturePublicKey: key ?? p.key,
        keyPackage: await p.keyPackage(),
        hasKeyPackage_4: true,
      );

  /// [ref] is a user with the devices [devices], whose 1:1 conversation with
  /// this user is [conversation]; every claim hands out one package each.
  void person(
    String ref,
    String conversation,
    List<RigPeer> devices, {
    bool accepted = true,
  }) {
    rig.keys.peers[ref] = [
      for (final d in devices) rigKeyDevice(d.idString, d.key),
    ];
    rig.keys.claims[ref] = () async => kpb.ClaimKeyPackagesResponse(
      conversationId: conversation,
      keyPackages: [for (final d in devices) await packageOf(d)],
    );
    rig.server.recipients[ref] = conversation;
    rig.server.rows[conversation] = header(
      conversation,
      ref,
      accepted: accepted,
    );
  }

  /// An own sibling device, listed and claimable.
  Future<RigPeer> sibling(String name) async {
    final sib = await RigPeer.create(name);
    rig.keys.own.add(rigKeyDevice(sib.idString, sib.key));
    final earlier = rig.keys.claims[myId];
    rig.keys.claims[myId] = () async {
      final before = earlier == null ? null : await earlier();
      return kpb.ClaimKeyPackagesResponse(
        keyPackages: [...?before?.keyPackages, await packageOf(sib)],
      );
    };
    return sib;
  }

  Future<void> newRig({
    RigEngine? engine,
    SyncBudget Function(RigClock clock)? syncBudget,
  }) async {
    rig = await RigCrypto.create(engine: engine, syncBudget: syncBudget);
    rig.server.beforeSend = (send) async {
      final held = gate;
      if (send.mlsInit != null && held != null) await held.future;
    };
    bob = await RigPeer.create('bob');
    person(bobRef, c1, [bob]);
    build();
  }

  GroupStarterFixture() {
    setUp(() async {
      publicIdsOff = false;
      ownId = myId;
      gate = null;
      await newRig();
    });

    tearDown(() async {
      if (!(gate?.isCompleted ?? true)) gate!.complete();
      final refused = rig.server.refusedAcks.length;
      final unexpected = [...rig.unexpected];
      await rig.dispose();
      expect(refused, 0, reason: 'the rig refused an AckWelcomes call');
      expect(unexpected, isEmpty, reason: 'unexpected pipeline errors');
    });
  }
  Future<StartOutcome> start({
    String localId = 'local-1',
    String peer = bobRef,
    String? conversationId,
    String text = 'hello',
    String replyToMessageId = '',
  }) => starter.startOrRoute(
    localId: localId,
    peerUserId: peer,
    conversationId: conversationId,
    text: text,
    replyToMessageId: replyToMessageId,
  );

  /// Everything the start of [id] set going has ended.
  Future<void> done([String id = c1]) async {
    await starter.settled(id);
    await rig.sender.settled(id);
  }

  Future<List<OutboxItem>> rows() async =>
      (await rig.device.vault.outbox()).items;

  Future<GroupRecord?> groupOf([String id = c1]) =>
      rig.device.vault.group(id, 1);

  List<RigSend> inits() => [
    for (final s in rig.server.sends)
      if (s.mlsInit != null) s,
  ];

  /// This device joins [id] from [owner]'s welcome, in an accepted
  /// conversation (the vault is then not brand new).
  Future<void> joined(
    String id,
    RigPeer owner, {
    List<Uint8List>? others,
  }) async {
    await rig.accept(id);
    await rig.offer(id, owner, others: others ?? const []);
    expect(await rig.crypto.processWelcomes(), [id]);
  }

  /// Every `ListMessages` call fails from here on: neither the first page
  /// nor a live pull can answer for a message.
  void failListMessages() => rig.server.onCall = (call) async {
    if (call == 'listMlsMessages') throw const NetworkException('no network');
  };

  Future<bool> acceptedIn([String id = c1]) async =>
      (await rig.device.vault.conversation(id))?.sync.requestAccepted ?? false;
}
