import 'dart:typed_data';

import 'package:dzeroth/core/vault/db/vault_database.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/messages/domain/e2ee/conversation/conversation_locks.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/message_edits.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/mls_control_processor.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sync/control_repair.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/vault_session_rig.dart';

// What a version 3 app leaves in the vault while the app is rolled back, and
// what the next version 4 open makes of it.

const _second = 1000000;
final _key = List<int>.filled(32, 7);

void main() {
  late VaultSession session;
  late VaultDatabase db;
  late SecureVault vault;
  final changed = <String>[];

  setUp(() async {
    changed.clear();
    (session, db) = await openVaultSession();
    vault = session.vault!;
  });
  tearDown(() => session.close());

  Future<void> repair() => ControlRepair(
    session: session,
    locks: ConversationLocks(),
    onChanged: changed.add,
  ).run(vault, live: () => true);

  StoredMessage stored(
    String id,
    int at,
    pb.MessageContent content, {
    bool mine = false,
    int kind = StoredMessageControlKind.none,
    int? editedAt,
    int? expiresAt,
    String conversation = 'c1',
  }) => StoredMessage(
    conversationId: conversation,
    messageId: id,
    createdAtMicros: at * _second,
    mine: mine,
    state: StoredMessageState.visible,
    generation: 1,
    epoch: 1,
    content: content.writeToBuffer(),
    controlKind: kind,
    editedAtMicros: editedAt == null ? null : editedAt * _second,
    expiresAtMicros: expiresAt == null ? null : expiresAt * _second,
    senderDeviceId: Uint8List.fromList(List.filled(16, 1)),
  );
  pb.MessageContent text(String t) =>
      MlsEnvelopeBuilder.text(text: t, reportKey: _key);

  /// A row as version 3 wrote it: a plain put, no version 4 column.
  Future<void> v3(StoredMessage row) =>
      vault.transaction((tx) => tx.putMessage(row));
  Future<void> v3Edit(String id, int at, String target, String t) => v3(
    stored(
      id,
      at,
      MlsEnvelopeBuilder.edit(
        targetMessageId: target,
        newText: t,
        reportKey: _key,
      ),
      kind: StoredMessageControlKind.edit,
    ),
  );
  Future<void> v3Delete(String id, int at, String target) => v3(
    stored(
      id,
      at,
      MlsEnvelopeBuilder.deleteForEveryone(
        targetMessageId: target,
        reportKey: _key,
      ),
      kind: StoredMessageControlKind.delete,
    ),
  );
  Future<StoredMessage> row(String id) async =>
      (await vault.message('c1', id))!;
  Future<String> shown(String id) async =>
      pb.MessageContent.fromBuffer((await row(id)).content!).text;

  test('edits version 3 applied are linked; what it shows stays, and its '
      'rewritten text never passes for the first one', () async {
    await v3(stored('m', 1, text('third'), editedAt: 3, expiresAt: 100));
    await v3Edit('e1', 2, 'm', 'second');
    await v3Edit('e2', 3, 'm', 'third');
    await repair();
    expect(await shown('m'), 'third');
    expect((await row('m')).originalContent, isNull);
    expect(
      (await MessageEdits.applied(vault, 'c1', 'm')).map((e) => e.messageId),
      ['e1', 'e2'],
    );
    expect((await row('e1')).expiresAtMicros, 100 * _second);
    expect(changed, contains('c1'));
  });

  test('an edit version 3 forgot because it came first applies now', () async {
    await v3Edit('e', 2, 'm', 'fixed');
    await v3(stored('m', 1, text('typo')));
    await repair();
    expect(await shown('m'), 'fixed');
    expect(
      pb.MessageContent.fromBuffer((await row('m')).originalContent!).text,
      'typo',
    );
  });

  test(
    'text of messages that expired or were deleted under version 3 goes',
    () async {
      // Version 4 had linked an edit and kept the original.
      await vault.transaction((tx) async {
        await putMessageApplyingControls(
          vault,
          tx,
          'c1',
          stored('m', 1, text('a')),
        );
        await putMessageApplyingControls(
          vault,
          tx,
          'c1',
          stored(
            'e',
            2,
            MlsEnvelopeBuilder.edit(
              targetMessageId: 'm',
              newText: 'SECRET',
              reportKey: _key,
            ),
          ),
        );
      });
      // Version 3 expires the message: it knows neither column nor edit.
      await db.customStatement(
        "UPDATE vault_messages SET content = NULL, state = 'removed', "
        "deleted_for_me = 1, expires_at = NULL WHERE message_id = 'm'",
      );
      // And one from before version 4, with its edit row.
      await v3Edit('old-e', 2, 'old', 'SECRET');
      await vault.transaction(
        (tx) => tx.putMessage(
          StoredMessage(
            conversationId: 'c1',
            messageId: 'old',
            createdAtMicros: _second,
            mine: false,
            state: StoredMessageState.removed,
            generation: 1,
            epoch: 1,
            content: null,
          ),
        ),
      );
      await repair();
      final left = await db
          .customSelect(
            'SELECT COUNT(*) AS n FROM vault_messages '
            'WHERE content IS NOT NULL OR original_content IS NOT NULL',
          )
          .getSingle();
      expect(left.read<int>('n'), 0);
    },
  );

  test('an early delete becomes a waiting one and its setting goes; one whose '
      'message came since applies', () async {
    await vault.transaction((tx) async {
      for (final m in ['later', 'here']) {
        await tx.putSetting(
          '${kLegacyPendingDeletePrefix}c1.$m',
          Uint8List.fromList('{"mine":false}'.codeUnits),
        );
      }
    });
    await v3Delete('d1', 2, 'later');
    await v3Delete('d2', 2, 'here');
    await v3(stored('here', 1, text('x')));
    await repair();
    expect((await row('here')).state, StoredMessageState.removed);
    expect((await row('d1')).controlState, StoredControlState.waiting);
    for (final m in ['later', 'here']) {
      expect(await vault.setting('${kLegacyPendingDeletePrefix}c1.$m'), isNull);
    }
    await vault.transaction(
      (tx) => putMessageApplyingControls(
        vault,
        tx,
        'c1',
        stored('later', 1, text('y')),
      ),
    );
    expect((await row('later')).state, StoredMessageState.removed);
  });

  test('a control that waited applies to a message version 3 stored', () async {
    await vault.transaction(
      (tx) => putMessageApplyingControls(
        vault,
        tx,
        'c1',
        stored(
          'e',
          2,
          MlsEnvelopeBuilder.edit(
            targetMessageId: 'm',
            newText: 'fixed',
            reportKey: _key,
          ),
        ),
      ),
    );
    await v3(stored('m', 1, text('typo')));
    await repair();
    expect(await shown('m'), 'fixed');
  });

  test('more rows than one batch, unreadable ones among them, all end; a '
      'second run changes nothing', () async {
    await v3(stored('m', 1, text('first')));
    for (var i = 0; i < 230; i++) {
      await v3(
        stored(
          'x$i',
          2 + i,
          i.isEven
              ? text('not an edit')
              : MlsEnvelopeBuilder.edit(
                  targetMessageId: 'none$i',
                  newText: 'x',
                  reportKey: _key,
                ),
          kind: StoredMessageControlKind.edit,
        ),
      );
    }
    await repair();
    expect(await vault.unlinkedControls(), isEmpty);
    changed.clear();
    await repair();
    expect(changed, isEmpty);
  });

  test('stops when the vault is no longer the open one', () async {
    await v3Edit('e', 2, 'm', 'x');
    await ControlRepair(
      session: session,
      locks: ConversationLocks(),
      onChanged: changed.add,
    ).run(vault, live: () => false);
    expect(await vault.unlinkedControls(), hasLength(1));
  });
}
