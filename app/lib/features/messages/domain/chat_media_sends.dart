import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../media/domain/processed_image.dart';
import 'chat_file_format.dart';
import 'chat_images.dart';
import 'chat_media_store.dart';
import 'chat_videos.dart';
import 'e2ee/pipeline/encrypted_messaging.dart' show SendProblem;
import 'e2ee/sender/message_attachment.dart';
import 'voice_messages.dart';

enum MediaSendState {
  /// Its turn has not come, or the network has not.
  waiting,
  sending,

  /// Refused: it stays until the person tries again or discards it.
  failed,
}

/// A photo or voice message on its way whose message is not written yet. Holds
/// the key of its file: no `toString`.
class MediaSend {
  const MediaSend({
    required this.localId,
    required this.scope,
    required this.at,
    required this.content,
    this.state = MediaSendState.waiting,
    this.progress,
    this.problem = SendProblem.none,
    this.error,
  });

  /// The id the row keeps in the thread, also once its message waits in the
  /// chat's own outbox.
  final String localId;
  final ChatScope scope;
  final DateTime at;

  /// What the message will say, with one entry in `attachments` whatever its
  /// kind. That has no object id until the upload has one.
  final pb.MessageContent content;
  final MediaSendState state;

  /// How much is uploaded, 0 to 1; null while that is not known.
  final double? progress;

  /// Why it failed, and the typed reason behind it.
  final SendProblem problem;
  final AppException? error;

  pb.MessageAttachment get attachment => content.attachments.first;

  /// It as the thread shows it: until the server names its file, that is known
  /// under the local id.
  pb.MessageAttachment get shown => attachment.media.objectId.isNotEmpty
      ? attachment
      : (attachment.deepCopy()..media.objectId = localId);

  MediaSend _with(
    MediaSendState state, {
    double? progress,
    pb.MessageContent? content,
    SendProblem problem = SendProblem.none,
    AppException? error,
  }) => MediaSend(
    localId: localId,
    scope: scope,
    at: at,
    content: content ?? this.content,
    state: state,
    progress: progress,
    problem: problem,
    error: error,
  );
}

/// The chat did not take the message.
class MediaSendRefused implements Exception {
  const MediaSendRefused(this.problem, [this.error]);

  final SendProblem problem;
  final AppException? error;
}

/// Hands an uploaded file to its chat: saves the message under [localId] in
/// the chat's outbox. Throws, best a [MediaSendRefused], when it does not.
typedef DeliverMedia = Future<void> Function(
  ChatScope scope,
  String localId,
  pb.MessageContent content,
);

/// The photos and voice messages on their way in every chat (messages plan
/// P2.1).
///
/// Each is sealed and saved on this device before anything is uploaded, so it
/// survives a restart: what was cut short is simply done again, under the same
/// idempotency key. The write that puts its message into the chat's outbox
/// ends the send, so nothing goes out twice. They go one at a time, in the
/// order they were added; without a network they wait, a refused one steps
/// aside for the others.
class ChatMediaSends {
  ChatMediaSends({
    required ChatImages images,
    required ChatMediaStore store,
    required DeliverMedia deliver,
    required String Function() newId,
    DateTime Function() now = DateTime.now,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _images = images,
       _store = store,
       _deliver = deliver,
       _newId = newId,
       _now = now,
       _onUnexpectedError = onUnexpectedError;

  static const firstWait = Duration(seconds: 5);
  static const longestWait = Duration(minutes: 5);

  /// How often an answer nobody understands is tried before it counts as a no.
  static const unknownTries = 3;

  final ChatImages _images;
  final ChatMediaStore _store;
  final DeliverMedia _deliver;
  final String Function() _newId;
  final DateTime Function() _now;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  final ValueNotifier<List<MediaSend>> _rows = ValueNotifier(const []);

  /// Every send of this user, oldest first.
  ValueListenable<List<MediaSend>> get rows => _rows;

  /// Those of [scope], newest first, as a thread draws them.
  List<MediaSend> of(ChatScope scope) => [
    for (final s in _rows.value.reversed)
      if (s.scope == scope) s,
  ];

  int _session = 0;
  bool _running = false;
  Timer? _timer;
  Duration _wait = firstWait;
  final Map<String, int> _tries = {};

  /// The vault is open: drops the files nothing needs and takes up what an
  /// earlier launch did not send.
  Future<void> start() async {
    final session = ++_session;
    try {
      await _store.sweep();
      final stored = await _store.sends();
      if (session != _session) return;
      final known = {for (final s in _rows.value) s.localId};
      _rows.value = [
        for (final s in stored)
          if (!known.contains(s.localId))
            if (pb.MessageContent.fromBuffer(s.content) case final content
                when content.attachments.isNotEmpty)
              MediaSend(
                localId: s.localId,
                scope: s.scope,
                at: s.createdAt,
                content: content,
              ),
        ..._rows.value,
      ];
    } on Object catch (e, stack) {
      _onUnexpectedError?.call(e, stack);
    }
    wake();
  }

  /// Another user, or none: nothing of this one stays in memory.
  void clearSession() {
    _session++;
    _timer?.cancel();
    _tries.clear();
    _wait = firstWait;
    _rows.value = const [];
    _images.clear();
  }

  /// Seals and saves [image]; it goes out when it can. Throws when this device
  /// cannot save it.
  Future<void> add(
    ChatScope scope,
    ProcessedImage image, {
    String caption = '',
    String replyTo = '',
  }) async {
    final sealed = await _images.seal(image);
    await _add(
      scope,
      sealed,
      imageAttachment(sealed.media),
      image.fullBytes,
      caption: caption,
      replyTo: replyTo,
    );
  }

  /// [add] for a voice message.
  Future<void> addVoice(
    ChatScope scope,
    VoiceClip clip, {
    String replyTo = '',
  }) async {
    final sealed = await _images.sealFile(clip.bytes, clip.mimeType);
    await _add(
      scope,
      sealed,
      pb.MessageAttachment(
        kind: kVoiceAttachment,
        media: sealed.media,
        durationMs: clip.duration.inMilliseconds,
        waveform: clip.waveform,
      ),
      clip.bytes,
      replyTo: replyTo,
    );
  }

  /// [add] for a file of [length] bytes; [read] gives those from `from` up to
  /// `to`.
  Future<void> addFile(
    ChatScope scope, {
    required String name,
    required String mimeType,
    required int length,
    required Future<Uint8List> Function(int from, int to) read,
    String caption = '',
    String replyTo = '',
  }) async {
    final sealed = await _images.sealParts(mimeType, length, read);
    await _add(
      scope,
      sealed,
      pb.MessageAttachment(
        kind: kFileAttachment,
        media: sealed.media,
        fileName: safeFileName(name),
      ),
      null,
      caption: caption,
      replyTo: replyTo,
    );
  }

  /// [add] for a video.
  Future<void> addVideo(
    ChatScope scope,
    PreparedChatVideo video, {
    String caption = '',
    String replyTo = '',
  }) async {
    final sealed = await _images.sealParts(
      'video/mp4',
      video.length,
      video.read,
      maxBytes: kMaxChatVideoBytes,
    );
    sealed.media
      ..width = video.width
      ..height = video.height
      ..blurhash = video.blurhash;
    await _add(
      scope,
      sealed,
      pb.MessageAttachment(
        kind: kVideoAttachment,
        media: sealed.media,
        durationMs: video.duration.inMilliseconds,
        posterBytes: video.poster.length,
      ),
      null,
      caption: caption,
      replyTo: replyTo,
    );
  }

  /// Sends what a message of the chat [from] carries to [scope], marked as
  /// forwarded: loaded, and encrypted again under a new key, so the two chats
  /// have nothing in common.
  Future<void> forward(
    ChatScope scope,
    pb.MessageAttachment attachment, {
    required ChatScope from,
    required String messageId,
    String caption = '',
  }) async {
    final old = attachment.media;
    final bytes = chatFileSizeOf(old.sizeBytes.toInt());
    final sealed = await _images.sealParts(
      old.mimeType,
      bytes,
      (start, _) => _images.openPart(
        from,
        old,
        start ~/ kChatFilePart,
        messageId: messageId,
      ),
      maxBytes: kMaxChatVideoBytes,
    );
    sealed.media
      ..width = old.width
      ..height = old.height
      ..blurhash = old.blurhash;
    await _add(
      scope,
      sealed,
      attachment.deepCopy()..media = sealed.media,
      null,
      caption: caption,
      forwarded: true,
    );
  }

  Future<void> _add(
    ChatScope scope,
    SealedChatFile sealed,
    pb.MessageAttachment attachment,
    Uint8List? plain, {
    String caption = '',
    String replyTo = '',
    bool forwarded = false,
  }) async {
    final session = _session;
    final content = pb.MessageContent(
      text: caption,
      replyToMessageId: replyTo,
      attachments: [attachment],
      forwarded: forwarded,
    );
    final last = _rows.value.lastOrNull?.at;
    final now = _now();
    final send = MediaSend(
      localId: _newId(),
      scope: scope,
      // After every one before it, whatever the clock says.
      at: last == null || now.isAfter(last)
          ? now
          : last.add(const Duration(microseconds: 1)),
      content: content,
    );
    await _store.putSend(
      StoredChatMediaSend(
        localId: send.localId,
        scope: scope,
        createdAt: send.at,
        content: content.writeToBuffer(),
      ),
      sealed.pieces,
    );
    if (session != _session) return;
    if (plain != null) _images.remember(send.localId, plain);
    _rows.value = [..._rows.value, send];
    wake();
  }

  /// Tries again now what waits (the network or the app is back).
  void wake() {
    _timer?.cancel();
    _wait = firstWait;
    unawaited(_run());
  }

  void retry(String localId) {
    final send = _find(localId);
    if (send == null || send.state != MediaSendState.failed) return;
    _tries.remove(localId);
    _put(send._with(MediaSendState.waiting));
    wake();
  }

  /// Gives a send up and deletes its file. Its row is gone at once.
  Future<void> discard(String localId) async {
    if (_find(localId) == null) return;
    _rows.value = [
      for (final s in _rows.value)
        if (s.localId != localId) s,
    ];
    try {
      await _store.deleteSend(localId);
    } on Object catch (e, stack) {
      _onUnexpectedError?.call(e, stack);
    }
  }

  MediaSend? _find(String localId) {
    for (final s in _rows.value) {
      if (s.localId == localId) return s;
    }
    return null;
  }

  void _put(MediaSend send) => _rows.value = [
    for (final s in _rows.value) s.localId == send.localId ? send : s,
  ];

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      while (true) {
        final next = _rows.value
            .where((s) => s.state != MediaSendState.failed)
            .firstOrNull;
        if (next == null) return;
        final session = _session;
        try {
          await _send(next, session);
          _wait = firstWait;
        } on Object catch (e, stack) {
          if (session != _session) continue;
          final send = _find(next.localId);
          if (send == null) continue;
          if (_later(send.localId, e)) {
            _put(send._with(MediaSendState.waiting));
            _timer?.cancel();
            _timer = Timer(_wait, () => unawaited(_run()));
            _wait = _wait * 2 > longestWait ? longestWait : _wait * 2;
            return;
          }
          final (problem, error) = switch (e) {
            MediaSendRefused() => (e.problem, e.error),
            UnknownApiException() => (SendProblem.retryable, null),
            AppException() => (SendProblem.refused, e),
            _ => (SendProblem.retryable, null),
          };
          if (e is Error && e is! StateError) {
            _onUnexpectedError?.call(e, stack);
          }
          _put(
            send._with(MediaSendState.failed, problem: problem, error: error),
          );
        }
      }
    } finally {
      _running = false;
    }
  }

  /// Whether [error] says nothing about the photo itself.
  bool _later(String localId, Object error) => switch (error) {
    NetworkException() ||
    RateLimitedException() ||
    ScreeningUnavailableException() ||
    ServicePausedException() ||
    DegradedModeException() => true,
    UnknownApiException() =>
      (_tries[localId] = (_tries[localId] ?? 0) + 1) < unknownTries,
    _ => false,
  };

  Future<void> _send(MediaSend send, int session) async {
    bool gone() => session != _session || _find(send.localId) == null;
    _put(send._with(MediaSendState.sending));
    final media = send.attachment.media;
    final id = media.objectId.isEmpty ? send.localId : media.objectId;
    final first = await _store.read(id);
    if (gone()) return;
    // Its file is lost: nothing left to send.
    if (first == null) return discard(send.localId);
    final objectId = await _images.upload(
      send.scope,
      media.sizeBytes.toInt(),
      (part) async =>
          await _store.read(id, part: part) ??
          (throw const ChatImageException('It could not be read.')),
      // The same photo again is the same object.
      idempotencyKey: send.localId,
      onProgress: (sent) {
        final now = _find(send.localId);
        if (session != _session || now == null) return;
        _put(now._with(MediaSendState.sending, progress: sent));
      },
    );
    if (gone()) return;
    final content = send.content.deepCopy();
    content.attachments.first.media.objectId = objectId;
    if (!validAttachment(content.attachments.first)) {
      throw const ChatImageException('It could not be sent.');
    }
    await _store.nameSend(send.localId, objectId, content.writeToBuffer());
    if (gone()) return;
    if (_images.cached(send.shown.media) case final shown?) {
      _images.remember(objectId, shown);
    }
    _put(send._with(MediaSendState.sending, content: content));
    await _deliver(send.scope, send.localId, content);
    if (session != _session) return;
    _tries.remove(send.localId);
    _rows.value = [
      for (final s in _rows.value)
        if (s.localId != send.localId) s,
    ];
  }
}
