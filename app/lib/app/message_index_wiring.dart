import 'dart:async';

import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart';
import '../features/messages/domain/e2ee/search/message_index.dart';

/// Keeps [index] up to date for the app's lifetime while [on]: [after] each
/// opening of the vault, when the messages that waited are in, it takes in what
/// is new. A closed vault takes its opened blocks out of memory.
void keepMessageIndex(
  MessageIndex index, {
  required VaultSession vaultSession,
  required bool Function() on,
  Duration after = const Duration(seconds: 20),
}) {
  Timer? timer;
  vaultSession.addVaultReadyHook((_) async {
    timer?.cancel();
    timer = Timer(after, () {
      if (!on()) return;
      // Closed meanwhile, or the storage is full: a search does it, or reads
      // every message.
      unawaited(index.catchUp().then((_) {}, onError: (Object _) {}));
    });
  });
  vaultSession.status.addListener(() {
    if (vaultSession.status.value == VaultStatus.ready) return;
    timer?.cancel();
    index.release();
  });
}
