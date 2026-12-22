import 'dart:typed_data';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/features/messages/groups/data/vault_group_state_store.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rigs/vault_session_rig.dart';

// Edits of an encrypted group as the device's vault keeps them.

const _second = 1000000;
final _key = List<int>.filled(32, 7);

void main() {
  late VaultSession session;
  late VaultGroupStateStore store;

  setUp(() async {
    (session, _) = await openVaultSession();
    store = VaultGroupStateStore(session);
  });
  tearDown(() => session.close());

  final device = Uint8List.fromList(List.filled(16, 1));
  final bytes = MlsEnvelopeBuilder.text(
    text: 'first',
    reportKey: _key,
  ).writeToBuffer();

  Future<void> message() => store.write(
    () => store.putMessage(
      GroupStoredMessage(
        groupId: 'g',
        messageId: 'm',
        createdAtMicros: _second,
        mine: false,
        epoch: 1,
        content: bytes,
        senderDeviceId: device,
        expiresAtMicros: 90 * _second,
      ),
    ),
  );
  GroupEdit edit(String id, int at, String text) => GroupEdit(
    groupId: 'g',
    messageId: id,
    targetMessageId: 'm',
    createdAtMicros: at * _second,
    mine: false,
    epoch: 1,
    content: MlsEnvelopeBuilder.edit(
      targetMessageId: 'm',
      newText: text,
      reportKey: _key,
    ).writeToBuffer(),
    senderDeviceId: device,
  );
  Future<void> put(GroupEdit e, {bool allowed = true}) =>
      store.write(() => store.putEdit(e, allowed: (_) => allowed));
  Future<String> shown() async =>
      pb.MessageContent.fromBuffer((await store.message('g', 'm'))!.content!)
          .text;
  Future<List<String>> applied() async => [
    for (final e in await store.edits('g', 'm')) e.messageId,
  ];

  test('keeps the original and each edit, five at most, and they expire with '
      'the message', () async {
    await message();
    for (var i = 6; i >= 1; i--) {
      await put(edit('e$i', 1 + i, 'edit $i'));
    }
    expect(await shown(), 'edit 5');
    expect(await applied(), ['e1', 'e2', 'e3', 'e4', 'e5']);
    final m = (await store.message('g', 'm'))!;
    expect(m.originalContent, bytes);
    expect(m.editedAtMicros, 6 * _second);
    expect(
      (await store.edits('g', 'm')).first.content,
      edit('e1', 2, 'edit 1').content,
    );
    final due = await session.vault!.expiredMessages(90 * _second);
    expect(due, hasLength(6), reason: 'the message and its five edits');
  });

  test('an edit that may not change its message leaves no text', () async {
    await message();
    await put(edit('e', 2, 'SECRET'), allowed: false);
    expect(await shown(), 'first');
    expect(await applied(), isEmpty);
    final row = await session.vault!.message(groupVaultId('g'), 'e');
    expect(row!.content, isNull);
  });

  test('an edit that comes first waits, and is checked when its message '
      'comes', () async {
    await put(edit('e1', 2, 'yes'));
    await put(edit('e2', 3, 'no'));
    await message();
    expect(await shown(), 'first');
    await store.write(
      () => store.applyWaitingEdits(
        'g',
        'm',
        allowed: (target, e) => target.messageId == 'm' && e.messageId == 'e1',
      ),
    );
    expect(await shown(), 'yes');
    expect(await applied(), ['e1']);
    final refused = await session.vault!.message(groupVaultId('g'), 'e2');
    expect(
      (refused!.content, refused.controlState),
      (null, StoredControlState.done),
    );
  });

  test('unsending a message takes its edits', () async {
    await message();
    await put(edit('e', 2, 'SECRET'));
    await store.write(
      () => store.putMessage(
        const GroupStoredMessage(
          groupId: 'g',
          messageId: 'm',
          createdAtMicros: _second,
          mine: false,
          epoch: 1,
          state: GroupMessageLocalState.removed,
        ),
      ),
    );
    expect(
      (await session.vault!.message(groupVaultId('g'), 'e'))!.content,
      isNull,
    );
    expect((await store.message('g', 'm'))!.originalContent, isNull);
  });

  test('the newest timer change is the last by time', () async {
    expect(await store.newestTimer('g'), isNull);
    for (final (id, at) in [('t1', 5), ('t2', 9), ('t3', 7)]) {
      await store.write(
        () => store.putMessage(
          GroupStoredMessage(
            groupId: 'g',
            messageId: id,
            createdAtMicros: at * _second,
            mine: false,
            epoch: 1,
            content: bytes,
            isTimer: true,
          ),
        ),
      );
    }
    expect((await store.newestTimer('g'))!.messageId, 't2');
  });

  test('delete for me wipes the text here and leaves the row out of the '
      'feed; a message that is not here changes nothing', () async {
    await message();
    await store.write(() => store.deleteForMe('g', 'other'));
    expect((await store.message('g', 'm'))!.content, isNotNull);
    await store.write(() => store.deleteForMe('g', 'm'));
    final row = (await store.message('g', 'm'))!;
    expect((row.content, row.originalContent, row.expired), (null, null, true));
    expect(await store.messages('g'), isEmpty);
  });
}
