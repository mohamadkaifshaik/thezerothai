import 'dart:convert';
import 'dart:typed_data';

import '../../../core/speech/speech_languages.dart';
import '../../../core/vault/secure_vault.dart';
import '../../../core/vault/vault_session.dart';
import '../domain/chat_images.dart' show ChatScope;
import '../domain/transcript_store.dart';
import '../domain/voice_transcript.dart';
import '../groups/data/vault_group_state_store.dart' show groupVaultId;

/// [TranscriptStore] in the user's vault (`vault_transcripts` and settings).
class VaultTranscriptStore implements TranscriptStore {
  VaultTranscriptStore(this._session, {this._now = DateTime.now});

  final VaultSession _session;
  final DateTime Function() _now;

  static String _vaultId(ChatScope scope) =>
      scope.conversationId ?? groupVaultId(scope.groupId!);

  static String _languageKey(ChatScope scope) =>
      'speech_language:${_vaultId(scope)}';

  /// [work] on the open vault, or [otherwise]: closed, or closing right now.
  Future<T> _or<T>(T otherwise, Future<T> Function(SecureVault v) work) async {
    final vault = _session.vault;
    if (vault == null) return otherwise;
    try {
      return await work(vault);
    } on Object {
      return otherwise;
    }
  }

  @override
  Future<VoiceTranscript?> read(ChatScope scope, String messageId) =>
      _or(null, (v) async {
        final kept = await v.transcripts(_vaultId(scope), [messageId]);
        final bytes = kept[messageId];
        return bytes == null ? null : VoiceTranscript.decode(bytes);
      });

  @override
  Future<bool> keep(
    ChatScope scope,
    String messageId,
    VoiceTranscript transcript,
  ) async {
    if (_session.vault == null) return false;
    // A write that fails is told: the message is still there, and the text
    // must not vanish as if it were not.
    return _session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putTranscript(
          _vaultId(scope),
          messageId,
          payload: transcript.encode(),
          storedAtMicros: _now().microsecondsSinceEpoch,
        ),
      ),
    );
  }

  @override
  Future<void> keepTranslation(
    ChatScope scope,
    String messageId, {
    required VoiceTranscript of,
    required String target,
    required List<String> texts,
  }) => _or(
    null,
    (_) => _session.runWrite(
      (v) => v.transaction((tx) async {
        final id = _vaultId(scope);
        final bytes = (await v.transcripts(id, [messageId]))[messageId];
        final now = bytes == null ? null : VoiceTranscript.decode(bytes);
        if (now == null ||
            now.languageCode != of.languageCode ||
            now.text != of.text) {
          return;
        }
        await tx.putTranscript(
          id,
          messageId,
          payload: now.withTranslation(target, texts).encode(),
          storedAtMicros: _now().microsecondsSinceEpoch,
          sameWords: true,
        );
      }),
    ),
  );

  @override
  Future<SpeechLanguage?> chatLanguage(ChatScope scope) => _or(null, (v) async {
    final code = await v.setting(_languageKey(scope));
    return code == null ? null : speechLanguageOf(utf8.decode(code));
  });

  @override
  Future<void> setChatLanguage(ChatScope scope, SpeechLanguage language) => _or(
    null,
    (_) => _session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putSetting(
          _languageKey(scope),
          Uint8List.fromList(utf8.encode(language.code)),
        ),
      ),
    ),
  );
}
