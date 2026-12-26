import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/storage/session_epoch.dart';
import '../../../../core/telemetry/analytics_event.dart';
import '../../../../core/telemetry/usage_reporter.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../media/presentation/bloc/attachments_cubit.dart';
import '../../../media/presentation/media_error_messages.dart';
import '../../data/posts_repository.dart';
import '../post_error_messages.dart';

/// Where a reply handed to [ReplySender] is.
enum PendingReplyStatus { sending, sent, failed }

/// A reply with photos, a GIF or a video that is uploading and sending after
/// its composer closed: what the thread's pending row and the snackbars show.
@immutable
class PendingReply {
  const PendingReply({
    required this.localId,
    required this.replyToPostId,
    required this.text,
    this.thumbnails = const [],
    this.status = PendingReplyStatus.sending,
    this.photosDone = 0,
    this.photosTotal = 0,
    this.video = false,
    this.error,
    this.created,
  });

  final String localId;
  final String replyToPostId;
  final String text;

  /// The on-device previews of the attachments (taken before the upload).
  final List<Uint8List> thumbnails;
  final PendingReplyStatus status;
  final int photosDone;
  final int photosTotal;
  final bool video;

  /// Why it failed (shown as is).
  final String? error;

  /// The reply the server created, once [status] is
  /// [PendingReplyStatus.sent].
  final pb.PostView? created;

  bool get uploading =>
      status == PendingReplyStatus.sending && photosDone < photosTotal;

  PendingReply copyWith({
    PendingReplyStatus? status,
    int? photosDone,
    int? photosTotal,
    bool? video,
    String? error,
    bool clearError = false,
    pb.PostView? created,
  }) => PendingReply(
    localId: localId,
    replyToPostId: replyToPostId,
    text: text,
    thumbnails: thumbnails,
    status: status ?? this.status,
    photosDone: photosDone ?? this.photosDone,
    photosTotal: photosTotal ?? this.photosTotal,
    video: video ?? this.video,
    error: clearError ? null : (error ?? this.error),
    created: created ?? this.created,
  );
}

/// Everything a background reply needs, taken when the user taps Reply.
@immutable
class ReplySendJob {
  const ReplySendJob({
    required this.replyToPostId,
    required this.text,
    required this.attachments,
    this.thumbnails = const [],
  });

  final String replyToPostId;
  final String text;

  /// The composer's attachments; retained by the sender until it is done.
  final AttachmentsCubit attachments;
  final List<Uint8List> thumbnails;
}

class _Job {
  _Job(this.localId, this.job, this.session, this.key);
  final String localId;
  final ReplySendJob job;
  final int session;

  /// One idempotency key for every try of this reply: a retry after an
  /// answer that never arrived never posts it twice.
  final String key;
  bool running = false;
  bool released = false;
}

/// Sends replies that carry media after their composer closed, so the user is
/// not held on the reply page while a photo or a video uploads: uploads the
/// attachments (finished uploads are not repeated on Retry), then CreatePost
/// under one idempotency key. Nothing is stored on the device: a reply still
/// sending when the app is killed is lost. Sign-out stops and forgets
/// everything (nothing of one account is sent as another).
class ReplySender {
  ReplySender({
    required PostsRepository repository,
    SessionEpoch? sessionEpoch,
    UsageReporter usage = const UsageReporter.none(),
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    Uuid? uuid,
    this.maxFailed = 3,
  }) : _repository = repository,
       _session = sessionEpoch ?? SessionEpoch(),
       _usage = usage,
       _onUnexpectedError = onUnexpectedError,
       _uuid = uuid ?? const Uuid() {
    _sub = _session.ended.listen((_) => reset());
  }

  final PostsRepository _repository;
  final SessionEpoch _session;
  final UsageReporter _usage;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;
  final Uuid _uuid;

  /// Failed replies kept for Retry (their attachments stay in memory); the
  /// oldest beyond this many is dropped.
  final int maxFailed;

  StreamSubscription<int>? _sub;
  final Map<String, _Job> _jobs = {};
  final List<Future<void>> _running = [];

  final ValueNotifier<List<PendingReply>> _replies = ValueNotifier(const []);
  final StreamController<PendingReply> _changes =
      StreamController<PendingReply>.broadcast();

  /// Every reply that is sending or failed (and, briefly, sent).
  ValueListenable<List<PendingReply>> get replies => _replies;

  /// Each start (and Retry), success and failure, as it happens; the upload
  /// progress is in [replies] only.
  Stream<PendingReply> get changes => _changes.stream;

  /// Completes when every started send has stopped (tests).
  @visibleForTesting
  Future<void> get idle async {
    while (_running.isNotEmpty) {
      await Future.wait(List.of(_running));
    }
  }

  /// Takes the reply over from its composer and starts sending it.
  void start(ReplySendJob job) {
    final localId = _uuid.v4();
    final j = _Job(localId, job, _session.value, _uuid.v4());
    _jobs[localId] = j;
    job.attachments.retain();
    final items = job.attachments.state;
    _put(
      PendingReply(
        localId: localId,
        replyToPostId: job.replyToPostId,
        text: job.text,
        thumbnails: job.thumbnails,
        photosTotal: items.count,
        video: items.hasVideo,
      ),
    );
    _run(j);
  }

  /// Retry of a failed reply: the same key, finished uploads are reused.
  void retry(String localId) {
    final j = _jobs[localId];
    final row = _row(localId);
    if (j == null || j.running || row?.status != PendingReplyStatus.failed) {
      return;
    }
    final again = _update(
      localId,
      (r) => r.copyWith(status: PendingReplyStatus.sending, clearError: true),
    );
    if (again != null) _changes.add(again);
    _run(j);
  }

  /// A failed reply is given up: its row goes, its attachments are released.
  void dismiss(String localId) {
    final j = _jobs[localId];
    if (j == null || j.running) return;
    _forget(j);
  }

  /// Sign-out or account switch: stop and forget everything.
  void reset() {
    for (final j in _jobs.values.toList()) {
      _release(j);
    }
    _jobs.clear();
    _replies.value = const [];
  }

  Future<void> dispose() async {
    reset();
    await _sub?.cancel();
    await _changes.close();
    _replies.dispose();
  }

  bool _dead(_Job j) => _jobs[j.localId] != j || _session.value != j.session;

  void _run(_Job j) {
    j.running = true;
    final f = _send(j).whenComplete(() => j.running = false);
    _running.add(f);
    unawaited(f.whenComplete(() => _running.remove(f)));
  }

  Future<void> _send(_Job j) async {
    final job = j.job;
    final attachments = job.attachments;
    final gif = attachments.state.hasGif;
    final video = attachments.state.hasVideo;
    final UploadedAttachments uploaded;
    var lastDone = -1;
    final sub = attachments.stream.listen((s) {
      if (_dead(j)) return;
      final done = s.items
          .where((a) => a.status == AttachmentStatus.uploaded)
          .length;
      if (done == lastDone) return;
      lastDone = done;
      _update(
        j.localId,
        (r) => r.copyWith(photosDone: done, photosTotal: s.items.length),
      );
    });
    try {
      uploaded = await attachments.uploadAll(stillWanted: () => !_dead(j));
    } on AppException catch (error) {
      if (_dead(j)) return;
      return _fail(j, uploadErrorMessage(error, gif: gif, video: video));
    } catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      if (_dead(j)) return;
      return _fail(j, 'Something went wrong. Try again.');
    } finally {
      await sub.cancel();
    }
    // No await between this check and the call: the repository reads the
    // session as createPost starts.
    if (_dead(j)) return;
    _update(j.localId, (r) => r.copyWith(photosDone: r.photosTotal));
    try {
      final created = await _repository.createPost(
        idempotencyKey: j.key,
        text: job.text,
        replyToPostId: job.replyToPostId,
        mediaIds: uploaded.mediaIds,
        mediaAltTexts: uploaded.altTexts,
      );
      _usage.log(
        PostCreated(
          kind: PostKind.reply,
          media: uploaded.mediaIds.isEmpty
              ? PostMedia.none
              : gif
              ? PostMedia.gif
              : PostMedia.photo,
          poll: false,
          scheduled: false,
        ),
      );
      if (_dead(j)) return;
      _release(j);
      _jobs.remove(j.localId);
      final sent = _update(
        j.localId,
        (r) => r.copyWith(status: PendingReplyStatus.sent, created: created),
      );
      // The thread has taken the reply in (it listens to [changes]): the row
      // goes.
      _remove(j.localId);
      if (sent != null) _changes.add(sent);
    } on AppException catch (error) {
      if (_dead(j)) return;
      // Uploads that were never posted expire: Retry sends the bytes again.
      if (error is MediaNotReadyException) attachments.markNotUploaded();
      _fail(j, replyErrorMessage(error));
    } catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      if (_dead(j)) return;
      _fail(j, 'Something went wrong. Try again.');
    }
  }

  void _fail(_Job j, String message) {
    j.running = false;
    final failed = _update(
      j.localId,
      (r) => r.copyWith(status: PendingReplyStatus.failed, error: message),
    );
    if (failed != null) _changes.add(failed);
    // Only the newest few failures keep their attachments for Retry.
    final failedJobs = [
      for (final r in _replies.value)
        if (r.status == PendingReplyStatus.failed) ?_jobs[r.localId],
    ];
    for (var i = 0; i < failedJobs.length - maxFailed; i++) {
      _forget(failedJobs[i]);
    }
  }

  void _forget(_Job j) {
    _jobs.remove(j.localId);
    _release(j);
    _remove(j.localId);
  }

  void _release(_Job j) {
    if (j.released) return;
    j.released = true;
    unawaited(j.job.attachments.release());
  }

  PendingReply? _row(String localId) =>
      _replies.value.where((r) => r.localId == localId).firstOrNull;

  void _put(PendingReply reply) {
    _replies.value = [..._replies.value, reply];
    _changes.add(reply);
  }

  PendingReply? _update(
    String localId,
    PendingReply Function(PendingReply) change,
  ) {
    final current = _row(localId);
    if (current == null) return null;
    final next = change(current);
    _replies.value = [
      for (final r in _replies.value) r.localId == localId ? next : r,
    ];
    return next;
  }

  void _remove(String localId) {
    _replies.value = [
      for (final r in _replies.value)
        if (r.localId != localId) r,
    ];
  }
}
