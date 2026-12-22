import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/features/messages/domain/history/message_archive.dart';
import 'package:dzeroth/features/messages/domain/history/message_history.dart';
import 'package:dzeroth/gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_crypto_engine.dart';
import '../../../../support/rigs/vault_session_rig.dart';

// History for a new device (messages plan P3.1): two devices of one person,
// each with a real vault, and a server between them that may lie.

const _conv = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _group = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _groupVault = '$kVaultGroupChatPrefix$_group';
String _id(int n) => n.toRadixString(16).padLeft(32, '0');
String _dev(String name) => 'device-$name-0000000000';
final _now = DateTime.now();

class _Server implements ArchiveApi {
  _Server(this.me);

  final String me;
  static final files = <String, Uint8List>{};
  static final offers = <String, pb.OfferArchiveRequest>{};
  int? failDownloadsFrom;
  bool refuseOffer = false;
  int downloads = 0;

  @override
  Future<void> upload(String id, int file, Uint8List sealed) async =>
      files['$id/$file'] = sealed;

  @override
  Future<void> offer(pb.OfferArchiveRequest request) async {
    if (refuseOffer) throw const ValidationException('removed');
    offers[request.archiveId] = request;
  }

  @override
  Future<List<pb.Archive>> list(String deviceId) async => [
    for (final o in offers.values)
      if (o.targetDeviceId == deviceId)
        pb.Archive(
          archiveId: o.archiveId,
          senderDeviceId: o.senderDeviceId,
          welcome: o.welcome,
          header: o.header,
          files: o.files,
        ),
  ];

  @override
  Future<Uint8List> download(
    String id,
    String deviceId,
    int file, {
    required int maxBytes,
  }) async {
    downloads++;
    if (file >= (failDownloadsFrom ?? 1 << 30)) {
      throw const NetworkException('cut');
    }
    return files['$id/$file']!;
  }

  @override
  Future<void> delete(String id) async => offers.remove(id);
}

class _Keys implements OwnKeys {
  _Keys(this.directory, this.packages);

  /// What the server tells this device.
  final Map<String, List<int>> directory;
  final Map<String, List<Uint8List>> packages;
  final held = <String>{};

  @override
  Future<List<kpb.KeyDevice>> devices() async => [
    for (final e in directory.entries)
      kpb.KeyDevice(
        deviceId: e.key,
        signaturePublicKey: e.value,
        inactive: held.contains(e.key),
      ),
  ];

  @override
  Future<List<kpb.ClaimedKeyPackage>> claim(String exceptDeviceId) async => [
    for (final e in directory.entries)
      if (e.key != exceptDeviceId && packages[e.key]!.isNotEmpty)
        kpb.ClaimedKeyPackage(
          deviceId: e.key,
          signaturePublicKey: e.value,
          keyPackage: packages[e.key]!.removeAt(0),
          hasKeyPackage_4: true,
        ),
  ];
}

class _Device {
  _Device(this.name, this.session, this.key, this.packages);

  final String name;
  final VaultSession session;
  final Uint8List key;
  final List<Uint8List> packages;
  final engine = FakeCryptoEngine();
  late final server = _Server(_dev(name));
  late _Keys keys;
  int stored = 0;

  MessageHistory history() => MessageHistory(
    session: session,
    engine: () => engine,
    api: server,
    keys: keys,
    now: () => _now,
    onStored: () => stored++,
  );

  Future<List<StoredMessage>> rows(String conversation, {int? control}) =>
      session.vault!.messages(
        conversation,
        limit: 5000,
        onlyControlKind: control,
      );

  Future<List<String>> texts(String conversation) async => [
    for (final m in (await rows(conversation)).reversed)
      if (m.content case final c?) decodeMessageContentLenient(c).text,
  ];

  Future<void> put(StoredMessage m) =>
      session.runWrite((v) => v.transaction((tx) => tx.putMessage(m)));
}

StoredMessage _message(
  int n,
  String text, {
  String conversation = _conv,
  bool mine = false,
  int? expiresAt,
  String? original,
  bool deletedForMe = false,
}) => StoredMessage(
  conversationId: conversation,
  messageId: _id(n),
  createdAtMicros: 1000000 * n,
  mine: mine,
  state: StoredMessageState.visible,
  generation: 1,
  epoch: 3,
  content: _content(text),
  originalContent: original == null ? null : _content(original),
  editedAtMicros: original == null ? null : 5000000 * n,
  senderDeviceId: utf8.encode('device-of-the-sender'),
  expiresAtMicros: expiresAt,
  deletedForMe: deletedForMe,
);

Uint8List _content(String text) =>
    encodeMessageContent(text: text, reportKey: Uint8List(32));

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late _Device old;
  late _Device fresh;

  /// [forged]: one that took the name of another device, not its key.
  Future<_Device> device(String name, {bool forged = false}) async {
    final engine = FakeCryptoEngine();
    final id = utf8.encode(_dev(name));
    final created = forged
        ? engine.createDeviceWithKey(id, Uint8List(32)..fillRange(0, 32, 7))
        : await engine.createDevice(id);
    final pkgs = await engine.generateKeyPackages(
      created.deviceState,
      count: 3,
      lastResort: false,
    );
    final (session, _) = await openVaultSession(uid: 'uid-1');
    addTearDown(session.close);
    await session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putDevice(utf8.encode(_dev(name)), pkgs.deviceState),
      ),
    );
    return _Device(name, session, created.signaturePublicKey, [
      ...pkgs.keyPackages,
    ]);
  }

  /// An honest directory of [devices], for each of them.
  void know(List<_Device> devices) {
    for (final d in devices) {
      d.keys = _Keys(
        {for (final o in devices) _dev(o.name): o.key},
        {for (final o in devices) _dev(o.name): o.packages},
      );
    }
  }

  setUp(() async {
    _Server.files.clear();
    _Server.offers.clear();
    old = await device('old');
    fresh = await device('new');
    know([old, fresh]);
  });

  Future<int> send() async =>
      old.history().send(await old.history().peer(_dev('new')));

  Future<int> take() async {
    final h = fresh.history();
    final peer = await h.peer(_dev('old'));
    return h.take(peer, (await h.offers(peer)).first);
  }

  Matcher fails(HistoryFailure f) =>
      throwsA(isA<HistoryException>().having((e) => e.failure, 'failure', f));

  test('both devices show one code; what the person could read arrives, with '
      'reactions, edits and timers', () async {
    await old.put(_message(1, 'hello'));
    await old.put(_message(2, 'fixed', original: 'fxied', mine: true));
    await old.put(_message(3, 'in the group', conversation: _groupVault));
    final later = _now.microsecondsSinceEpoch + 1000000;
    await old.put(_message(4, 'goes soon', expiresAt: later));
    await old.put(
      StoredMessage(
        conversationId: _conv,
        messageId: _id(5),
        createdAtMicros: 5000000,
        mine: true,
        state: StoredMessageState.visible,
        generation: 1,
        epoch: 3,
        controlKind: StoredMessageControlKind.reaction,
        content: MlsEnvelopeBuilder.reaction(
          targetMessageId: _id(1),
          emoji: '👍',
          remove: false,
          reportKey: const [],
        ).writeToBuffer(),
      ),
    );
    final a = await old.history().peer(_dev('new'));
    final b = await fresh.history().peer(_dev('old'));
    expect(a.code, b.code);
    expect(a.code.replaceAll(' ', ''), hasLength(60));

    expect(await send(), 5);
    expect(await take(), 5);
    expect(await fresh.texts(_conv), ['hello', 'fixed', 'goes soon']);
    expect(await fresh.texts(_groupVault), ['in the group']);
    final rows = {for (final r in await fresh.rows(_conv)) r.messageId: r};
    final edited = rows[_id(2)]!;
    expect((edited.mine, edited.editedAtMicros), (true, 10000000));
    expect(edited.originalContent, _content('fxied'));
    expect(rows[_id(4)]!.expiresAtMicros, later);
    expect(rows[_id(1)]!.createdAtMicros, 1000000);
    expect(
      await fresh.rows(_conv, control: StoredMessageControlKind.reaction),
      hasLength(1),
    );
    expect(fresh.stored, 1, reason: 'the timers are armed');
    expect(_Server.offers, isEmpty, reason: 'done');
  });

  test('not sent: what was deleted, ran out, was cleared or did not '
      'open', () async {
    await old.put(_message(1, 'cleared'));
    await old.put(_message(12, 'stays'));
    await old.put(_message(13, 'over', expiresAt: 5));
    await old.put(_message(14, 'deleted for me'));
    await old.session.runWrite(
      (v) => v.transaction((tx) async {
        await tx.deleteMessageForMe(_conv, _id(14));
        await tx.putMessage(
          StoredMessage(
            conversationId: _conv,
            messageId: _id(15),
            createdAtMicros: 15000000,
            mine: false,
            state: StoredMessageState.undecryptable,
            generation: 1,
            epoch: 1,
            content: null,
          ),
        );
        await tx.putConversationSync(
          _conv,
          const ConversationSync(clearedAtMicros: 11000000),
        );
      }),
    );
    expect(await send(), 1);
    expect(await take(), 1);
    expect(await fresh.texts(_conv), ['stays']);
  });

  test('nothing to send is not offered', () async {
    expect(await send(), 0);
    expect(_Server.offers, isEmpty);
  });

  test('the server sees no word and no key of it', () async {
    await old.put(_message(1, 'the secret plan'));
    await send();
    final all = latin1.decode([
      for (final f in _Server.files.values) ...f,
      for (final o in _Server.offers.values) ...o.writeToBuffer(),
    ]);
    expect(all, isNot(contains('secret')));
    expect(all, isNot(contains(_conv)));
  });

  group('a server that lies', () {
    test('names its own device as the new one: the codes differ', () async {
      final spy = await device('spy');
      old.keys = _Keys(
        {_dev('old'): old.key, _dev('new'): spy.key},
        {_dev('old'): [], _dev('new'): spy.packages},
      );
      final a = await old.history().peer(_dev('new'));
      final b = await fresh.history().peer(_dev('old'));
      expect(a.code, isNot(b.code));
    });

    test('and tells the new device that the spy is itself: they still '
        'differ', () async {
      final spy = await device('spy');
      final lie = {_dev('old'): old.key, _dev('new'): spy.key};
      old.keys = _Keys(lie, {_dev('old'): [], _dev('new'): spy.packages});
      fresh.keys = _Keys(lie, const {});
      final a = await old.history().peer(_dev('new'));
      final b = await fresh.history().peer(_dev('old'));
      expect(a.code, isNot(b.code));
    });

    test('changes the key after the code was compared: nothing is '
        'sent', () async {
      await old.put(_message(1, 'hello'));
      final peer = await old.history().peer(_dev('new'));
      final spy = await device('new', forged: true);
      old.keys = _Keys(
        {_dev('old'): old.key, _dev('new'): spy.key},
        {_dev('old'): [], _dev('new'): spy.packages},
      );
      await expectLater(
        old.history().send(peer),
        fails(HistoryFailure.otherDevice),
      );
      expect(_Server.files, isEmpty);
    });

    test('offers the history of another device as the old one: nothing is '
        'kept', () async {
      final spy = await device('spy');
      know([spy, fresh]);
      await spy.put(_message(1, 'you owe me money'));
      await spy.history().send(await spy.history().peer(_dev('new')));
      for (final o in _Server.offers.values) {
        o.senderDeviceId = _dev('old');
      }
      know([old, fresh]);
      final state = await fresh.session.vault!.deviceState();
      await expectLater(take(), fails(HistoryFailure.notTrusted));
      expect(await fresh.texts(_conv), isEmpty);
      expect(await fresh.session.vault!.deviceState(), state);
    });

    test('has an impostor with the name of the old one: nothing is '
        'kept', () async {
      final spy = await device('old', forged: true);
      spy.keys = _Keys(
        {_dev('old'): spy.key, _dev('new'): fresh.key},
        {_dev('old'): [], _dev('new'): fresh.packages},
      );
      await spy.put(_message(1, 'you owe me money'));
      await spy.history().send(await spy.history().peer(_dev('new')));
      await expectLater(take(), fails(HistoryFailure.notTrusted));
      expect(await fresh.texts(_conv), isEmpty);
    });

    test('changes a file, or gives one twice: nothing of it is kept', () async {
      await old.put(_message(1, 'hello'));
      await send();
      final name = _Server.files.keys.single;
      final good = _Server.files[name]!;
      _Server.files[name] = Uint8List.fromList(good)..[40] ^= 1;
      await expectLater(take(), fails(HistoryFailure.notTrusted));
      _Server.files[name] = good.sublist(0, good.length - 1);
      await expectLater(take(), fails(HistoryFailure.notTrusted));
      expect(await fresh.texts(_conv), isEmpty);
      _Server.files[name] = good;
      expect(await take(), 1, reason: 'and the right one still works');
    });

    test('offers an old archive under a new id: refused', () async {
      await old.put(_message(1, 'hello'));
      await send();
      final o = _Server.offers.values.single;
      _Server.files['${_id(77)}/0'] = _Server.files['${o.archiveId}/0']!;
      _Server.offers
        ..clear()
        ..[_id(77)] = (o.deepCopy()..archiveId = _id(77));
      await expectLater(take(), fails(HistoryFailure.notTrusted));
    });
  });

  test('a device that was removed or is held is neither sent to nor taken '
      'from', () async {
    await old.put(_message(1, 'hello'));
    old.keys.held.add(_dev('new'));
    await expectLater(send(), fails(HistoryFailure.otherDevice));
    old.keys.held.clear();
    // Removed while the files went up: the server refuses the offer.
    old.server.refuseOffer = true;
    await expectLater(send(), throwsA(isA<ValidationException>()));
    expect(_Server.offers, isEmpty);
    know([fresh]);
    await expectLater(take(), fails(HistoryFailure.otherDevice));
  });

  test('cut off: goes on after a restart, with each message once', () async {
    final long = 'x' * 3000;
    await old.session.runWrite(
      (v) => v.transaction((tx) async {
        for (var n = 1; n <= 3000; n++) {
          await tx.putMessage(_message(n, '$n $long'));
        }
      }),
    );
    await send();
    expect(_Server.files.length, greaterThan(1));
    fresh.server.failDownloadsFrom = 1;
    await expectLater(take(), throwsA(isA<NetworkException>()));
    final half = (await fresh.rows(_conv)).length;
    expect(half, inExclusiveRange(0, 3000));
    fresh.server.failDownloadsFrom = null;
    expect(await take(), 3000 - half);
    expect(await fresh.rows(_conv), hasLength(3000));
  });

  test('what this device has stays; what it could not open is '
      'replaced', () async {
    await old.put(_message(1, 'old words'));
    await old.put(_message(2, 'was closed to it'));
    await fresh.put(_message(1, 'newer words'));
    await fresh.session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putMessage(
          StoredMessage(
            conversationId: _conv,
            messageId: _id(2),
            createdAtMicros: 2000000,
            mine: false,
            state: StoredMessageState.undecryptable,
            generation: 1,
            epoch: 1,
            content: null,
          ),
        ),
      ),
    );
    await send();
    expect(await take(), 1);
    expect(await fresh.texts(_conv), ['newer words', 'was closed to it']);
  });

  test('one that was taken or meant for other keys is spent', () async {
    await old.put(_message(1, 'hello'));
    await send();
    final o = _Server.offers.values.single.deepCopy();
    await take();
    _Server.offers[o.archiveId] = o;
    await expectLater(take(), fails(HistoryFailure.spent));
  });

  test('an archive is read as it was written, or not at all', () {
    final packer = ArchivePacker();
    final big = 'y' * 200000;
    final files = <Uint8List>[
      for (var i = 0; i < 100; i++)
        ?packer.add(pb.ArchivedMessage(messageId: '$i', checkedAs: big)),
      ?packer.finish(),
    ];
    expect(files.length, 3);
    expect(files.every((f) => f.length <= kArchiveFileBytes), isTrue);
    expect(
      [for (final f in files) ...unpackArchive(f).map((m) => m.messageId)],
      [for (var i = 0; i < 100; i++) '$i'],
    );
    expect(packer.finish(), isNull);
    for (final broken in [
      files.last.sublist(0, files.last.length - 1),
      Uint8List.fromList([0xff, 0xff, 0xff, 0xff, 0xff, 0x01]),
      Uint8List.fromList([2, 0xff, 0xff]),
    ]) {
      expect(
        () => unpackArchive(broken).toList(),
        throwsA(isA<ArchiveException>()),
      );
    }
  });
}
