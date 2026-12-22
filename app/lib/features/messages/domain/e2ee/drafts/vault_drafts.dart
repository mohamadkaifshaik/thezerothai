import 'dart:convert';
import 'dart:typed_data';

import '../../../../../core/vault/secure_vault.dart';
import '../../../../../core/vault/vault_session.dart';
import '../../../../../core/vault/vault_status.dart';

/// Vault setting prefix (sealed values) of what the composer of a chat holds;
/// the chat's id follows (`grp:<id>` for a group).
const String kVaultDraftPrefix = 'messages.draft.';

/// The one vault setting (sealed) with the composers of people who have no
/// chat yet. One record, because a setting's key is not sealed and theirs
/// would name the person.
const String kVaultNewDraftsKey = 'messages.drafts.new';

/// How many people without a chat keep a draft, and the longest value kept.
const int kNewDraftsKept = 20;
const int _maxValueBytes = 64 * 1024;

/// Composer drafts in the vault, by scope (`DraftKeeper` decides what and
/// when). A value is a JSON object this class does not look into.
class VaultDrafts {
  /// [isPerson]: whether a scope names a person instead of a chat.
  VaultDrafts(this._session, {required bool Function(String scope) isPerson})
    : _isPerson = isPerson;

  final VaultSession _session;
  final bool Function(String scope) _isPerson;

  /// The vault [read] last answered from. Nothing is written to any other: a
  /// stored draft could be replaced by an empty one, or by another user's.
  SecureVault? _read;

  /// Whether [write] has a vault to write to.
  bool get writable => _read != null && identical(_session.vault, _read);

  /// Sign-out.
  void forget() => _read = null;

  /// Every stored draft; null when the vault closed meanwhile. A damaged one
  /// is left out. [people]: with those of people without a chat.
  Future<Map<String, Object?>?> read({required bool people}) async {
    final vault = _session.vault;
    if (vault == null) return null;
    final all = <String, Object?>{
      for (final e in (await vault.settings(kVaultDraftPrefix)).entries)
        e.key.substring(kVaultDraftPrefix.length): _json(e.value),
      if (people) ...await _people(vault),
    };
    if (!identical(_session.vault, vault)) return null;
    _read = vault;
    return all;
  }

  /// Replaces each scope of [values] (null: removed) in one transaction.
  /// [dropPeople]: the people already stored go first.
  Future<void> write(Map<String, Object?> values, {required bool dropPeople}) =>
      _session.runWrite((v) async {
        if (!identical(v, _read)) return;
        final chats = {...values}..removeWhere((scope, _) => _isPerson(scope));
        final touched = dropPeople || values.keys.any(_isPerson);
        final record = touched && !dropPeople
            ? await _people(v)
            : <String, Object?>{};
        for (final MapEntry(key: scope, :value) in values.entries) {
          if (!_isPerson(scope)) continue;
          record.remove(scope); // the newest last
          if (value != null) record[scope] = value;
        }
        while (record.length > kNewDraftsKept) {
          record.remove(record.keys.first);
        }
        await v.transaction((tx) async {
          for (final MapEntry(key: scope, :value) in chats.entries) {
            await _put(tx, '$kVaultDraftPrefix$scope', value);
          }
          if (touched) {
            await _put(tx, kVaultNewDraftsKey, record.isEmpty ? null : record);
          }
        });
      });

  static Future<void> _put(VaultTx tx, String key, Object? value) async {
    final bytes = value == null
        ? null
        : Uint8List.fromList(utf8.encode(jsonEncode(value)));
    if (bytes == null || bytes.length > _maxValueBytes) {
      await tx.deleteSettings(key);
    } else {
      await tx.putSetting(key, bytes);
    }
  }

  Future<Map<String, Object?>> _people(SecureVault v) async {
    final Uint8List? raw;
    try {
      raw = await v.setting(kVaultNewDraftsKey);
    } on VaultCorruptException {
      return {};
    }
    final all = raw == null ? null : _json(raw);
    return all is Map<String, Object?>
        ? ({...all}..removeWhere((scope, _) => !_isPerson(scope)))
        : {};
  }

  static Object? _json(Uint8List raw) {
    try {
      return jsonDecode(utf8.decode(raw));
    } on FormatException {
      return null;
    }
  }
}
