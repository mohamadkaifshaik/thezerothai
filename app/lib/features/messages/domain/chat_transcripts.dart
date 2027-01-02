import 'dart:async';

import '../../../core/speech/speech_engine.dart';
import '../../../core/speech/speech_flow.dart';
import '../../../core/speech/speech_languages.dart';
import '../../../core/speech/speech_segments.dart';
import '../../../core/speech/speech_service.dart';
import '../../../core/translation/speech_pipeline.dart';
import '../../../core/translation/translation_languages.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'chat_images.dart';
import 'transcript_store.dart';
import 'voice_messages.dart';
import 'voice_transcript.dart';

/// What is said in the voice messages and videos of the encrypted chats: a
/// [SpeechFlow] for each that is on its way to text, and what was kept before.
///
/// The flow of a voice message outlives its bubble: scrolled away, or with the
/// chat closed, a recording is written down to the end and kept. Nothing outlives the vault
/// ([clearSession]).
class ChatTranscripts {
  ChatTranscripts({
    required this.speech,
    required ChatImages images,
    required TranscriptStore store,
  }) : _images = images,
       _store = store;

  final SpeechService speech;
  final ChatImages _images;
  final TranscriptStore _store;

  final _open = <(ChatScope, String), _Open>{};

  /// The flow of the voice message [attachment], for as long as it shows; then
  /// [close] it. What was kept of it before shows as soon as it is read.
  SpeechFlow open(
    ChatScope scope,
    String messageId,
    pb.MessageAttachment attachment,
  ) {
    final key = (scope, messageId);
    final open = _open[key] ??= _Open(
      SpeechFlow(
        speech,
        sound: (_) async => speech.audio.ofBytes(
          await _images.open(scope, attachment.media, messageId: messageId),
          attachment.media.mimeType,
        ),
        memory: _MessageMemory(_store, scope, messageId),
      ),
    );
    if (open.users++ == 0) unawaited(_read(key, open.flow));
    return open.flow;
  }

  /// The flow of a recording that is not sent: its text goes into the message
  /// field and is kept nowhere. The caller closes it.
  SpeechFlow ofRecording(ChatScope scope, VoiceClip clip) => SpeechFlow(
    speech,
    sound: (_) => speech.audio.ofBytes(clip.bytes, clip.mimeType),
    memory: _ChatMemory(_store, scope),
  );

  /// The flow of the video message that can be played from the address [source]
  /// and is [length] long. '' for [messageId]: it is not sent yet, and nothing
  /// is kept. The caller closes it.
  SpeechFlow ofVideo(
    ChatScope scope,
    String messageId,
    String source,
    Duration length,
  ) => SpeechFlow(
    speech,
    sound: (cancelled) => speech.audio.ofSource(
      source,
      start: Duration.zero,
      length: length,
      cancelled: cancelled,
    ),
    memory: messageId.isEmpty
        ? _ChatMemory(_store, scope)
        : _MessageMemory(_store, scope, messageId),
    limits: kCaptionLimits,
  );

  /// Where the translations of a message are kept: beside its words.
  TranslationCache translationsOf(ChatScope scope, String messageId) =>
      _MessageTranslations(_store, scope, messageId);

  /// What was written down of a message before, or null.
  Future<SpeechDone?> kept(ChatScope scope, String messageId) async {
    final kept = await _store.read(scope, messageId);
    final language = kept == null ? null : speechLanguageOf(kept.languageCode);
    return language == null ? null : SpeechDone(language, kept!.words);
  }

  Future<void> _read((ChatScope, String) key, SpeechFlow flow) async {
    final done = await kept(key.$1, key.$2);
    if (done == null || _open[key]?.flow != flow) return;
    if (flow.value is SpeechIdle) flow.show(done.language, done.words);
  }

  /// The bubble is gone. A flow at work goes on until it is done.
  void close(ChatScope scope, String messageId) {
    final key = (scope, messageId);
    final open = _open[key];
    if (open == null || --open.users > 0) return;
    if (!open.flow.busy) return _drop(key);
    late final void Function() whenDone;
    whenDone = () {
      if (open.flow.busy) return;
      open.flow.removeListener(whenDone);
      // Not from inside the flow's own notification.
      scheduleMicrotask(() {
        if (open.users == 0 && _open[key] == open) _drop(key);
      });
    };
    open.flow.addListener(whenDone);
  }

  void _drop((ChatScope, String) key) => _open.remove(key)?.flow.dispose();

  /// The vault closed: everything stops, and no word stays in memory. A bubble
  /// that still shows keeps its flow, empty: the vault may come back (in a
  /// browser another tab can have it for a while).
  void clearSession() {
    for (final MapEntry(:key, value: open) in [..._open.entries]) {
      open.users > 0 ? open.flow.reset() : _drop(key);
    }
    unawaited(speech.engine.release());
  }
}

class _Open {
  _Open(this.flow);
  final SpeechFlow flow;
  int users = 0;
}

/// A chat remembers its language.
class _ChatMemory implements SpeechMemory {
  const _ChatMemory(this._store, this._scope);
  final TranscriptStore _store;
  final ChatScope _scope;

  @override
  Future<SpeechLanguage?> language() => _store.chatLanguage(_scope);

  @override
  Future<void> setLanguage(SpeechLanguage language) =>
      _store.setChatLanguage(_scope, language);

  @override
  Future<bool> keep(SpeechLanguage language, List<SpeechWord> words) async =>
      true;
}

/// And a message its text.
class _MessageMemory extends _ChatMemory {
  const _MessageMemory(super.store, super.scope, this._messageId);
  final String _messageId;

  @override
  Future<bool> keep(SpeechLanguage language, List<SpeechWord> words) =>
      _store.keep(
        _scope,
        _messageId,
        VoiceTranscript(languageCode: language.code, words: words),
      );
}

/// The translations of a message, which go wherever its words go. None for one
/// that is not sent yet: it has no words kept either.
class _MessageTranslations implements TranslationCache {
  const _MessageTranslations(this._store, this._scope, this._messageId);
  final TranscriptStore _store;
  final ChatScope _scope;
  final String _messageId;

  @override
  Future<List<String>?> read(TranslationLanguage target) async =>
      (await _store.read(_scope, _messageId))?.translations[target.code];

  @override
  Future<void> keep(
    SpeechDone of,
    TranslationLanguage target,
    List<String> texts,
  ) => _store.keepTranslation(
    _scope,
    _messageId,
    of: VoiceTranscript(languageCode: of.language.code, words: of.words),
    target: target.code,
    texts: texts,
  );
}
