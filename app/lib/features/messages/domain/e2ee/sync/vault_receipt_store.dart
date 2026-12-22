import 'dart:convert';
import 'dart:typed_data';

import '../../../../../core/vault/vault_session.dart';
import '../../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'receipt_coordinator.dart';

/// Vault setting prefix (sealed values) of the receipts a conversation is
/// owed; the conversation's id follows.
const String kVaultReceiptsPrefix = 'messages.receipts.';

/// The [ReceiptStore] in the vault.
class VaultReceiptStore implements ReceiptStore {
  const VaultReceiptStore(this._session);

  final VaultSession _session;

  @override
  Future<void> write(String conversationId, List<PendingReceipt> receipts) {
    final key = '$kVaultReceiptsPrefix$conversationId';
    final value = Uint8List.fromList(
      utf8.encode(
        jsonEncode([
          for (final r in receipts)
            [r.kind.value, r.watermarkUnixMs, r.messageIds],
        ]),
      ),
    );
    return _session.runWrite(
      (v) => v.transaction(
        (tx) => receipts.isEmpty
            ? tx.deleteSettings(key)
            : tx.putSetting(key, value),
      ),
    );
  }

  @override
  Future<Map<String, List<PendingReceipt>>> readAll() async {
    final vault = _session.vault;
    if (vault == null) return const {};
    return {
      for (final e in (await vault.settings(kVaultReceiptsPrefix)).entries)
        e.key.substring(kVaultReceiptsPrefix.length): _decode(e.value),
    };
  }

  static List<PendingReceipt> _decode(Uint8List raw) {
    try {
      return [
        for (final r in jsonDecode(utf8.decode(raw)) as List<Object?>)
          if (r case [
            final int kind,
            final int watermark,
            final List<Object?> ids,
          ])
            if (pb.MessageReceiptKind.valueOf(kind) case final known?)
              PendingReceipt(known, [...ids.whereType<String>()], watermark),
      ];
    } on Object {
      return const [];
    }
  }
}
