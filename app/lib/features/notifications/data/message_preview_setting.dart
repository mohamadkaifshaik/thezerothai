import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/vault/cipher/vault_cipher.dart' show vaultKeyAlias;

/// Which account on this device wants the text of a message in its
/// notification, by its vault key alias (never a user id); null: none. Kept on
/// the Android side (`MessageNotificationChannel`), where the background
/// isolate can read it without opening any of the app's databases.
class MessagePreviewStore {
  const MessagePreviewStore();

  static const _channel = MethodChannel('dzeroth/local_notifications');

  /// Null too when it cannot be read.
  Future<String?> read() async {
    try {
      return await _channel.invokeMethod<String>('messagePreviewsOf');
    } on Object catch (_) {
      return null;
    }
  }

  Future<void> write(String? alias) =>
      _channel.invokeMethod<void>('setMessagePreviewsOf', alias);
}

/// "Show message text" in notifications (Android, flag `android_push_preview`):
/// off until this account turns it on on this device, off again when it signs
/// out or the feature is taken away.
///
/// A plain object (not a `Listenable`) so it can be provided as a value; [on]
/// is what to listen to.
class MessagePreviewSetting {
  MessagePreviewSetting([this._store = const MessagePreviewStore()]);

  final MessagePreviewStore _store;
  final ValueNotifier<bool> _on = ValueNotifier(false);
  ValueListenable<bool> get on => _on;
  String? _alias;

  /// The signed-in account, or null for nobody. Another account's choice is
  /// forgotten.
  Future<void> accountIs(String? uid) async {
    final alias = _alias = uid == null ? null : vaultKeyAlias(uid);
    final stored = await _store.read();
    if (_alias != alias) return;
    _on.value = alias != null && stored == alias;
    if (stored != null && stored != alias) await _clear();
  }

  /// The flag as the server answered it.
  Future<void> flagIs({required bool on}) async {
    if (on || !_on.value) return;
    _on.value = false;
    await _clear();
  }

  /// The person's choice. Shown only once it is kept.
  Future<void> choose({required bool on}) async {
    final alias = _alias;
    if (alias == null) return;
    await _store.write(on ? alias : null);
    if (_alias == alias) _on.value = on;
  }

  Future<void> _clear() async {
    try {
      await _store.write(null);
    } on Object catch (_) {
      // The background isolate also checks that the account is the one signed
      // in.
    }
  }
}
