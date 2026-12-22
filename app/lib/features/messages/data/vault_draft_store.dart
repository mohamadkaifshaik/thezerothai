import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/vault/secure_vault.dart';
import '../../../core/vault/cipher/vault_cipher.dart';
import '../../../core/vault/vault_session.dart';
import '../../../core/vault/vault_status.dart';
import 'message_outbox.dart';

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

/// Keeps a [MessageOutbox] in the vault, so a draft and a "Not sent" row
/// survive the app being killed (P0.4).
///
/// Writes are gathered for [delay]; [flush] writes at once (the app is
/// paused). While no vault is open nothing is written and the outbox stays
/// what it was: memory. Text typed before the vault opened wins over the
/// stored one. Sign-out clears the memory only; the vault's own wipe removes
/// the rest.
class VaultDraftStore {
  VaultDraftStore({
    required VaultSession session,
    required MessageOutbox outbox,
    this.delay = const Duration(milliseconds: 400),
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _session = session,
       _outbox = outbox,
       _onUnexpectedError = onUnexpectedError {
    outbox.onSaved = _noteSaved;
    outbox.onCleared = _forget;
    outbox.onDraftThreadsDropped = _noteDropped;
  }

  final VaultSession _session;
  final MessageOutbox _outbox;
  final Duration delay;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  final Set<String> _dirty = {};
  Timer? _timer;

  /// The people's ids changed kind: the stored record is of the old one.
  bool _dropNew = false;

  /// The vault whose drafts are in the outbox: before that, nothing is
  /// written, or a stored draft could be replaced by an empty one.
  SecureVault? _loaded;

  Future<void> _writing = Future<void>.value();

  void _noteSaved(String scope) {
    _dirty.add(scope);
    if (_outbox.stored(scope) == null && _loaded != null) {
      // Emptied: most often the message is now a row of the vault's queue, and
      // an app killed from here on must not offer its text again.
      unawaited(flush());
      return;
    }
    _timer ??= Timer(delay, () => unawaited(flush()));
  }

  void _noteDropped() {
    _dropNew = true;
    _noteSaved(MessageOutbox.draftScope(''));
  }

  void _forget() {
    _timer?.cancel();
    _timer = null;
    _dirty.clear();
    _dropNew = false;
    _loaded = null;
  }

  /// A vault-ready hook ([VaultSession.addVaultReadyHook]).
  Future<void> onVaultReady(SecureVault vault) async {
    try {
      final stored = <String, StoredComposer>{};
      for (final e in (await vault.settings(kVaultDraftPrefix)).entries) {
        final one = _decode(_json(e.value));
        if (one == null) continue;
        stored[e.key.substring(kVaultDraftPrefix.length)] = one;
      }
      if (!_dropNew) stored.addAll(await _new(vault));
      // Signed out, or another user's vault, while it was read.
      if (!identical(_session.vault, vault)) return;
      _loaded = vault;
      _outbox.restore(stored);
    } on VaultKeyException {
      return; // the next open reads them
    } on Object catch (_, stack) {
      if (identical(_session.vault, vault)) {
        _onUnexpectedError?.call(StateError('drafts.load'), stack);
      }
      return;
    }
    await flush();
  }

  /// Writes what changed since the last write. Never throws.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    return _writing = _writing.then((_) => _flush());
  }

  Future<void> _flush() async {
    final vault = _session.vault;
    if (_dirty.isEmpty || vault == null || !identical(vault, _loaded)) return;
    final scopes = {..._dirty};
    final dropNew = _dropNew;
    _dirty.clear();
    _dropNew = false;
    try {
      await _session.runWrite((v) async {
        if (!identical(v, vault) || !identical(v, _loaded)) return;
        final people = scopes.where(MessageOutbox.isDraftScope).toList();
        final record = people.isEmpty || dropNew
            ? <String, StoredComposer>{}
            : await _new(v);
        for (final scope in people) {
          record.remove(scope); // the newest last
          final now = _outbox.stored(scope);
          if (now != null) record[scope] = now;
        }
        while (record.length > kNewDraftsKept) {
          record.remove(record.keys.first);
        }
        await v.transaction((tx) async {
          for (final scope in scopes) {
            if (MessageOutbox.isDraftScope(scope)) continue;
            await _put(
              tx,
              '$kVaultDraftPrefix$scope',
              _outbox.stored(scope)?.toJson(),
            );
          }
          if (people.isNotEmpty) {
            await _put(
              tx,
              kVaultNewDraftsKey,
              record.isEmpty
                  ? null
                  : {for (final e in record.entries) e.key: e.value.toJson()},
            );
          }
        });
      });
    } on Object catch (_, stack) {
      if (!identical(_session.vault, vault) || !identical(vault, _loaded)) {
        return; // signed out meanwhile: nothing of it is kept
      }
      _dirty.addAll(scopes);
      _dropNew = _dropNew || dropNew;
      _onUnexpectedError?.call(StateError('drafts.write'), stack);
    }
  }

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

  static Future<Map<String, StoredComposer>> _new(SecureVault v) async {
    final Uint8List? raw;
    try {
      raw = await v.setting(kVaultNewDraftsKey);
    } on VaultCorruptException {
      return {};
    }
    final all = raw == null ? null : _json(raw);
    if (all is! Map<String, Object?>) return {};
    return {
      for (final e in all.entries)
        if (_decode(e.value) case final one?
            when MessageOutbox.isDraftScope(e.key))
          e.key: one,
    };
  }

  static Object? _json(Uint8List raw) {
    try {
      return jsonDecode(utf8.decode(raw));
    } on FormatException {
      return null;
    }
  }

  static StoredComposer? _decode(Object? value) =>
      value is Map<String, Object?> ? StoredComposer.fromJson(value) : null;
}
