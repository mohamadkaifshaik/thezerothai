import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../media/domain/processed_image.dart';
import 'chat_images.dart';
import 'chat_media_store.dart';
import 'e2ee/pipeline/encrypted_messaging.dart' show SendProblem;
import 'e2ee/sender/message_content_codec.dart' show validMessageMedia;

enum MediaSendState {
  /// Its turn has not come, or the network has not.
  waiting,
  sending,

  /// Refused: it stays until the person tries again or discards it.
  failed,
}

/// A photo on its way whose message is not written yet. Holds the photo's key:
/// no `toString`.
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

  /// What the message will say. Its photo has no object id until the upload
  /// has one.
  final pb.MessageContent content;
  final MediaSendState state;

  /// How much is uploaded, 0 to 1; null while that is not known.
  final double? progress;

  /// Why it failed, and the typed reason behind it.
  final SendProblem problem;
  final AppException? error;

  /// The photo as the thread shows it: until the server names it, it is known
  /// under the local id.
  pb.MessageMedia get shown => content.media.objectId.isNotEmpty
      ? content.media
      : (content.media.deepCopy()..objectId = localId);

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

/// The chat did not take the photo's message.
class MediaSendRefused implements Exception {
  const MediaSendRefused(this.problem, [this.error]);

  final SendProblem problem;
  final AppException? error;
}

/// Hands an uploaded photo to its chat: saves the message under [localId] in
/// the chat's outbox. Throws, best a [MediaSendRefused], when it does not.
typedef DeliverMedia = Future<void> Function(
  ChatScope scope,
  String localId,
  pb.MessageContent content,
);

/// The photos on their way in every chat (messages plan P2.1).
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
            MediaSend(
              localId: s.localId,
              scope: s.scope,
              at: s.createdAt,
              content: pb.MessageContent.fromBuffer(s.content),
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
    final session = _session;
    final sealed = await _images.seal(image);
    final content = pb.MessageContent(
      text: caption,
      replyToMessageId: replyTo,
      media: sealed.media,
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
      sealed.sealed,
    );
    if (session != _session) return;
    _images.remember(send.localId, image.fullBytes);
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
    final media = send.content.media;
    final sealed = await _store.read(
      media.objectId.isEmpty ? send.localId : media.objectId,
    );
    if (gone()) return;
    // Its file is lost: nothing left to send.
    if (sealed == null) return discard(send.localId);
    final objectId = await _images.upload(
      send.scope,
      sealed,
      // The same photo again is the same object.
      idempotencyKey: send.localId,
      onProgress: (sent) {
        final now = _find(send.localId);
        if (session != _session || now == null) return;
        _put(now._with(MediaSendState.sending, progress: sent));
      },
    );
    if (gone()) return;
    final content = send.content.deepCopy()..media.objectId = objectId;
    if (!validMessageMedia(content.media)) {
      throw const ChatImageException('The photo could not be sent.');
    }
    await _store.nameSend(send.localId, objectId, content.writeToBuffer());
    if (gone()) return;
    if (_images.cached(send.shown) case final shown?) {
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
