import 'dart:convert';
import 'dart:typed_data';

import '../../../../../core/vault/secure_vault.dart';
import '../../../../../core/vault/cipher/vault_cipher.dart';
import '../../../../../core/vault/vault_session.dart';
import '../../../../../core/vault/vault_status.dart';

/// Vault setting (sealed): the outbox rows that failed to open, and those set
/// aside for it. The rows themselves are never touched.
const String kVaultSettingOutboxQuarantine = 'messages.outbox.quarantine';

/// Sets aside an outbox row that does not open, so that the messages behind it
/// can go out (P0.4). It is never deleted here: the thread shows it, with
/// Delete.
///
/// A row is set aside only when all of this holds:
///
/// - the vault's own key check passes at that moment
///   ([SecureVault.checkKey]). A locked or broken vault says nothing about a
///   row, so it counts nothing;
/// - it failed in an earlier app launch as well, and this launch began after
///   that failure was written: two browser tabs open at once are not two
///   launches;
/// - it does not carry the start of a group ([UnreadableOutboxRow.hasInit]):
///   later messages depend on that one, and the starter's 24 h rule decides
///   about it;
/// - its stage is known: a newer app's row is not damaged.
///
/// A row whose message is stored here went out before it was damaged (its
/// echo came back): it is deleted, and nobody is told it could not be sent.
class OutboxQuarantine {
  OutboxQuarantine({
    required VaultSession session,
    DateTime Function() now = DateTime.now,
  }) : _session = session,
       _now = now;

  final VaultSession _session;
  final DateTime Function() _now;

  /// The keys of [rows], the unreadable rows of [conversationId] as just
  /// read, that nothing waits for: set aside, or gone because the message went
  /// out. It first counts this launch's failure of the others, once each.
  /// Never call it inside a `runWrite` body.
  Future<Set<String>> review(
    SecureVault vault,
    String conversationId,
    List<UnreadableOutboxRow> rows,
  ) async {
    final sent = <String>{};
    for (final r in rows) {
      if (!r.hasInit && await _wentOut(vault, conversationId, r)) {
        sent.add(r.key);
      }
    }
    if (sent.isNotEmpty) {
      await _session.runWrite((v) async {
        if (!identical(v, vault)) throw StateError('The vault changed.');
        await v.transaction((tx) async {
          for (final key in sent) {
            await tx.deleteOutbox(key);
            await forgetIn(v, tx, key);
          }
        });
      });
    }
    return {
      ...sent,
      ...await _count(vault, conversationId, [
        for (final r in rows)
          if (!r.hasInit && !r.newer && !sent.contains(r.key)) r.key,
      ]),
    };
  }

  static Future<bool> _wentOut(
    SecureVault v,
    String conversationId,
    UnreadableOutboxRow r,
  ) async {
    final id = r.expectedMessageId;
    return id != null && await v.hasMessage(conversationId, id);
  }

  Future<Set<String>> _count(
    SecureVault vault,
    String conversationId,
    List<String> may,
  ) async {
    if (may.isEmpty) return const {};
    final known = await _read(vault);
    if (may.any((key) => _news(known[key]))) {
      try {
        if (!await vault.checkKey()) return _aside(known, may);
      } on VaultKeyException {
        return _aside(known, may);
      }
      await _session.runWrite((v) async {
        if (!identical(v, vault)) throw StateError('The vault changed.');
        // Read again in this body: it still does not open.
        final still = {
          for (final r in (await v.outbox(
            conversationId: conversationId,
          )).unreadable)
            if (!r.hasInit && !r.newer) r.key,
        };
        final all = await _read(v);
        all.removeWhere(
          (key, f) =>
              f.conversationId == conversationId && !still.contains(key),
        );
        for (final key in still) {
          final before = all[key];
          if (!_news(before)) continue;
          all[key] = _Failure(
            conversationId,
            _session.launchId,
            _now().microsecondsSinceEpoch,
            aside: before != null && _launchAfter(before),
          );
        }
        await v.transaction(
          (tx) => tx.putSetting(kVaultSettingOutboxQuarantine, _encode(all)),
        );
        known
          ..clear()
          ..addAll(all);
      });
    }
    return _aside(known, may);
  }

  /// The keys set aside, as stored. Reads only.
  Future<Set<String>> setAside(SecureVault vault) async => {
    for (final e in (await _read(vault)).entries)
      if (e.value.aside) e.key,
  };

  /// Forgets [key], whose row is deleted in the same transaction.
  static Future<void> forgetIn(SecureVault v, VaultTx tx, String key) async {
    final all = await _read(v);
    if (all.remove(key) == null) return;
    await tx.putSetting(kVaultSettingOutboxQuarantine, _encode(all));
  }

  static Set<String> _aside(Map<String, _Failure> known, List<String> keys) => {
    for (final key in keys)
      if (known[key]?.aside ?? false) key,
  };

  /// Whether this launch still has a failure to add to [f].
  bool _news(_Failure? f) =>
      f == null ||
      !f.aside &&
          (_launchAfter(f) ||
              // Written under a clock since moved back: counted from now.
              f.atMicros > _now().microsecondsSinceEpoch);

  bool _launchAfter(_Failure f) =>
      f.launch != _session.launchId &&
      f.atMicros < _session.launchedAt.microsecondsSinceEpoch;

  static Future<Map<String, _Failure>> _read(SecureVault v) async {
    final Uint8List? raw;
    try {
      raw = await v.setting(kVaultSettingOutboxQuarantine);
    } on VaultCorruptException {
      return {}; // counted again from the start
    }
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(utf8.decode(raw)) as Map<String, Object?>;
      if (m['v'] != 1) return {};
      return {
        for (final e in (m['rows']! as Map<String, Object?>).entries)
          if (e.value case [
            final String conversation,
            final String launch,
            final int at,
            final bool aside,
          ])
            e.key: _Failure(conversation, launch, at, aside: aside),
      };
    } on Object {
      return {};
    }
  }

  static Uint8List _encode(Map<String, _Failure> all) => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'v': 1,
        'rows': {
          for (final e in all.entries)
            e.key: [
              e.value.conversationId,
              e.value.launch,
              e.value.atMicros,
              e.value.aside,
            ],
        },
      }),
    ),
  );
}

/// The last counted failure of a row.
class _Failure {
  const _Failure(
    this.conversationId,
    this.launch,
    this.atMicros, {
    required this.aside,
  });

  final String conversationId;
  final String launch;
  final int atMicros;
  final bool aside;
}
