import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../../../core/vault/secure_vault.dart';
import '../../../../../core/vault/vault_session.dart';
import '../../voice_transcript.dart';
import '../sender/message_content_codec.dart';

/// The search over the messages this device keeps, of one-to-one chats and
/// groups alike (messages plan P2.4).
///
/// The text lies in the vault a second time, in sealed blocks of some hundred
/// messages, so that a search opens a few dozen values instead of every
/// message. Any part of a word is found, in any script. What a block says is
/// only a hint: a hit is always read from the message itself, so a message that
/// changed, expired or was deleted since is never one.
///
/// Opened blocks stay in memory for [keepOpen] after the last search, or until
/// [release]. Holds text: no `toString`.
class MessageIndex {
  MessageIndex(this._session, {this.keepOpen = const Duration(minutes: 2)});

  final VaultSession _session;
  final Duration keepOpen;
  Timer? _close;

  /// Opened blocks by number, of [_openVault].
  final _open = <int, List<SearchEntry>>{};
  SecureVault? _openVault;

  /// How many messages go into one block, and how many blocks are opened at
  /// once.
  static const _blockSize = 200;
  static const _together = 8;

  /// The text a message is found by, or null for none: what was typed, and
  /// under it what was said, once that was written down here ([transcript]).
  static String? textOf(StoredMessage m, [Uint8List? transcript]) {
    final content = m.content;
    if (m.kind != StoredMessageKind.message ||
        m.state != StoredMessageState.visible ||
        m.check != StoredMessageCheck.ok ||
        content == null) {
      return null;
    }
    final decoded = decodeMessageContentLenient(content);
    if (!decoded.wireOk || decoded.unknownType || decoded.edit != null) {
      return null;
    }
    final said = transcript == null
        ? null
        : VoiceTranscript.decode(transcript)?.text;
    return [
      if (said == null || decoded.text.isNotEmpty) decoded.text,
      ?said,
    ].join('\n');
  }

  Future<void>? _catchingUp;
  bool _hurry = false;

  /// Puts every message that is not in a block yet into one. Unhurried it
  /// leaves the vault free in between, so that it can run right after the app
  /// opens; a search that comes meanwhile hurries it. Throws when the vault
  /// closes.
  Future<void> catchUp({bool hurry = false}) {
    if (hurry) _hurry = true;
    return _catchingUp ??= _catchUp().whenComplete(() {
      _catchingUp = null;
      _hurry = false;
    });
  }

  Future<void> _catchUp() async {
    final vault = _session.vault;
    if (vault == null) throw StateError('The vault is not ready.');
    for (final id in await vault.conversationsToIndex()) {
      while (true) {
        final seen = await _session.runWrite(
          (v) => v.transaction(
            (tx) => tx.indexMessages(id, textOf: textOf, limit: _blockSize),
          ),
        );
        if (seen == 0) break;
        await Future<void>.delayed(
          _hurry ? Duration.zero : const Duration(milliseconds: 40),
        );
      }
    }
  }

  /// The newest [limit] messages of [conversationIds] (vault ids) that contain
  /// [query], newest first; [hitOf] reads a stored message again, with what was
  /// said in it, and answers null when it is none (any more). Throws when the vault closes or cannot be
  /// read: the caller has another way, or none.
  Future<List<T>> find<T>(
    Iterable<String> conversationIds,
    String query, {
    required int limit,
    required T? Function(StoredMessage message, Uint8List? transcript) hitOf,
  }) async {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty || limit <= 0) return const [];
    await catchUp(hurry: true);
    final vault = _session.vault;
    if (vault == null) throw StateError('The vault is not ready.');
    if (!identical(vault, _openVault)) release();
    _openVault = vault;
    _close?.cancel();
    _close = Timer(keepOpen, release);

    final candidates = <(String, SearchEntry)>[];
    for (final id in conversationIds) {
      for (final entries in await _blocksOf(vault, id)) {
        for (final e in entries) {
          if (e.text.contains(needle)) candidates.add((id, e));
        }
      }
    }
    candidates.sort((a, b) {
      final byTime = b.$2.createdAtMicros.compareTo(a.$2.createdAtMicros);
      return byTime != 0 ? byTime : b.$2.messageId.compareTo(a.$2.messageId);
    });

    final hits = <T>[];
    for (var at = 0; at < candidates.length && hits.length < limit;) {
      final page = candidates.sublist(
        at,
        math.min(candidates.length, at + limit),
      );
      at += page.length;
      final byChat = <String, List<String>>{};
      for (final (id, e) in page) {
        byChat.putIfAbsent(id, () => []).add(e.messageId);
      }
      final rows = {
        for (final MapEntry(key: id, value: ids) in byChat.entries)
          for (final m in await vault.messagesById(id, ids))
            (id, m.messageId): m,
      };
      final said = {
        for (final MapEntry(key: id, value: ids) in byChat.entries)
          id: await vault.transcripts(id, ids),
      };
      for (final (id, e) in page) {
        final row = rows[(id, e.messageId)];
        final hit = row == null ? null : hitOf(row, said[id]?[e.messageId]);
        if (hit == null) continue;
        hits.add(hit);
        if (hits.length == limit) break;
      }
    }
    return hits;
  }

  Future<List<List<SearchEntry>>> _blocksOf(
    SecureVault vault,
    String conversationId,
  ) async {
    final blocks = await vault.searchBlocks(conversationId);
    final missing = [
      for (final b in blocks)
        if (!_open.containsKey(b)) b,
    ];
    for (var i = 0; i < missing.length; i += _together) {
      await Future.wait([
        for (final b in missing.skip(i).take(_together))
          vault.searchBlock(conversationId, b).then((e) => _open[b] = e),
      ]);
    }
    return [for (final b in blocks) _open[b] ?? const []];
  }

  /// Forgets every opened block (the search was a while ago, or the vault is closed).
  void release() {
    _close?.cancel();
    _open.clear();
    _openVault = null;
  }
}
