import 'dart:math' as math;
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/media/v1/media.pb.dart' as pb;
import '../../domain/processed_image.dart';
import 'media_repository.dart';
import 'video_parts.dart';

/// One image to upload. [id] is the caller's stable local id.
class UploadJob {
  const UploadJob({
    required this.id,
    required this.image,
    this.scheduled = false,
  });
  final bool scheduled;
  final String id;
  final ProcessedImage image;
}

enum UploadOutcomeStatus {
  /// Published (READY or READY_UNSCREENED); [UploadOutcome.mediaId] is set.
  ready,

  /// Moderation or validation refused it; [UploadOutcome.reason] may say why.
  rejected,

  /// The PUT failed (network / storage); a retry may succeed.
  failed,
}

class UploadOutcome {
  const UploadOutcome({
    required this.id,
    required this.status,
    this.mediaId = '',
    this.reason = '',
    this.error,
  });

  final String id;
  final UploadOutcomeStatus status;
  final String mediaId;
  final String reason;
  final AppException? error;
}

class _Reservation {
  _Reservation({
    required this.target,
    required this.receivedAt,
    required this.intent,
    required this.group,
  });
  final pb.UploadTarget target;

  /// When this device received the URLs (local clock). Expiry is measured
  /// from here, never from the server's `expires_at` against the device
  /// clock, so a skewed device clock cannot kill (or keep) a reservation.
  final DateTime receivedAt;

  /// The CreateUpload intent (and so idempotency key) it was reserved under.
  final String intent;

  /// Local ids reserved together, in request order (a replay must send the
  /// same items).
  final List<String> group;
  bool putDone = false;

  /// Parts of a video in parts that storage has stored. A re-signed
  /// reservation of the same media id keeps them, so a resumed upload PUTs
  /// only the parts still missing.
  final Set<int> partsDone = {};

  /// The signed URLs are known to be unusable (storage refused the PUT).
  bool urlsDead = false;
}

/// Runs CreateUpload -> PUT full + thumb -> FinalizeUpload for a set of
/// images, and remembers enough that **retrying never repeats work or burns
/// the daily upload quota**:
///
/// - one CreateUpload idempotency key per distinct set of images (a dropped
///   response replays the stored targets);
/// - a reservation that is still valid is reused, finished PUTs are not
///   repeated, and a finalized image is never uploaded again;
/// - when the signed URLs have expired (10-minute TTL, measured on this
///   device from the moment they arrived) or storage refused them (4xx),
///   the URLs are dropped and re-signed by **replaying the same key** while
///   the image set is unchanged: the server returns the same media ids with
///   fresh URLs and charges no quota (backend `media/service.go`). A changed
///   set mints a new key;
/// - a video larger than one part ([kUploadPartBytes], 8 MiB) goes up in
///   parts, one signed PUT each: a dropped connection or expired URL costs the
///   part in flight, and the retry (re-signed by the same replay when needed)
///   sends only the parts not yet stored;
/// - a rejected image stays rejected until the caller drops it.
///
/// Create one per screen/intent; it holds no UI state.
class MediaUploader {
  MediaUploader({
    required MediaRepository repository,
    Uuid? uuid,
    DateTime Function()? clock,
    this.expirySlack = const Duration(seconds: 30),
    this.urlTtl = const Duration(minutes: 10),
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    this.gifBusyDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
    ],
    this.screeningRetries = 3,
    Future<void> Function(Duration)? delay,
    math.Random? random,
  }) : _repository = repository,
       _delay = delay ?? Future<void>.delayed,
       _jitter = random ?? math.Random(),
       _onUnexpectedError = onUnexpectedError,
       _uuid = uuid ?? const Uuid(),
       _clock = clock ?? DateTime.now;

  final MediaRepository _repository;
  final Uuid _uuid;
  final DateTime Function() _clock;

  /// Told about contract anomalies this class detects itself. Failures the
  /// repository already reported (CreateUpload, Finalize, PUT 5xx) are not
  /// reported again.
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  /// Waits before each repeat of a GIF FinalizeUpload that found the
  /// server's GIF slot busy; its length is the number of repeats.
  final List<Duration> gifBusyDelays;

  /// How many times a FinalizeUpload that answered "image checks are
  /// temporarily unavailable" is repeated automatically,
  /// after the server's `retry_after`. The same call and media id:
  /// nothing is re-signed or re-PUT, and the server counts it as a retry, not
  /// a screening attempt. After the last repeat the exception is rethrown and
  /// the tile offers a manual Retry.
  final int screeningRetries;
  final Future<void> Function(Duration) _delay;
  final math.Random _jitter;

  /// A reservation closer than this to its expiry is renewed first.
  final Duration expirySlack;

  /// Lifetime of the signed URLs (backend `UploadURLTTL`).
  final Duration urlTtl;

  final Map<String, _Reservation> _reservations = {};
  final Map<String, UploadOutcome> _final = {};
  final Map<String, String> _keys = {};

  /// Part checksums per job, keyed by the file's MD5 so an edited clip is
  /// hashed again (hashing 96 MiB is not free).
  final Map<String, (String, VideoParts)> _parts = {};

  Future<VideoParts?> _partsOf(UploadJob job) async {
    if (!uploadsInParts(job.image)) return null;
    final cached = _parts[job.id];
    if (cached != null && cached.$1 == job.image.fullMd5) return cached.$2;
    final parts = await videoPartsOf(job.image.fullBytes);
    _parts[job.id] = (job.image.fullMd5, parts);
    return parts;
  }

  UploadInterruptedException _anomaly(String message) {
    final error = UploadInterruptedException(message);
    _onUnexpectedError?.call(error, StackTrace.current);
    return error;
  }

  String _key(String intent) => _keys.putIfAbsent(intent, _uuid.v4);

  /// Objects at least this large are streamed with progress.
  static const _streamedPutBytes = 256 * 1024;

  Future<void> _putObject(
    pb.SignedUpload target,
    Uint8List bytes,
    void Function(int sent)? onSent,
  ) => onSent == null
      ? _repository.putObject(target, bytes)
      : _repository.putObject(target, bytes, onSent: onSent);

  bool _unusable(_Reservation r, DateTime now) {
    if (r.putDone) return false; // nothing left to PUT
    if (r.urlsDead) return true;
    return now.difference(r.receivedAt) >= urlTtl - expirySlack;
  }

  /// The local id of the job that reserved [mediaId], if still known (to
  /// mark the right tile when FinalizeUpload names a media id).
  String? jobIdForMedia(String mediaId) {
    for (final entry in _reservations.entries) {
      if (entry.value.target.mediaId == mediaId) return entry.key;
    }
    return null;
  }

  /// Forgets everything remembered about [jobId] (the image was removed).
  void forget(String jobId) {
    _reservations.remove(jobId);
    _final.remove(jobId);
    _parts.remove(jobId);
    // The create keys that named this photo go too: the server replays an
    // answer for a key it has seen, and that answer is signed for the old
    // pixels (an edited photo must reserve afresh).
    _keys.removeWhere(
      (intent, _) =>
          intent.startsWith('c|') &&
          (intent.contains('|$jobId:') || intent.contains(',$jobId:')),
    );
  }

  /// FinalizeUpload. A GIF is screened by one slot per server instance, so
  /// while another GIF holds it the call answers a retryable MEDIA_NOT_READY
  /// with the object safely stored: with [waitForGifSlot] the same call (same
  /// key; nothing is re-signed or re-PUT) is repeated quietly after
  /// [gifBusyDelays] (jittered) before the answer is treated as a missing
  /// object. A photo's MEDIA_NOT_READY is never retried here.
  Future<List<pb.MediaResult>> _finalize({
    required void Function() check,
    required String key,
    required List<FinalizeRequestItem> items,
    required bool waitForGifSlot,
  }) async {
    var screeningAttempts = 0;
    for (var attempt = 0; ; attempt++) {
      check();
      try {
        return await _repository.finalizeUpload(
          idempotencyKey: key,
          items: items,
        );
      } on ScreeningUnavailableException catch (error) {
        if (screeningAttempts >= screeningRetries) rethrow;
        // The server's retry_after (5 s), or 2, 4, 8 s when it sent none,
        // plus up to a quarter of jitter. Capped, so a bad value cannot park
        // the upload for long.
        var base =
            error.retryAfter ?? Duration(seconds: 2 << screeningAttempts);
        if (base > const Duration(seconds: 30)) {
          base = const Duration(seconds: 30);
        }
        screeningAttempts++;
        await _delay(
          base +
              Duration(
                milliseconds: _jitter.nextInt(base.inMilliseconds ~/ 4 + 1),
              ),
        );
      } on MediaNotReadyException {
        if (!waitForGifSlot || attempt >= gifBusyDelays.length) rethrow;
        final base = gifBusyDelays[attempt];
        await _delay(
          base +
              Duration(
                milliseconds: _jitter.nextInt(base.inMilliseconds ~/ 4 + 1),
              ),
        );
      }
    }
  }

  /// How the upload of [jobId] ended, null while it did not. A batch that
  /// failed as a whole says nothing about the ones that went through.
  UploadOutcome? outcomeOf(String jobId) => _final[jobId];

  /// Uploads [jobs] and returns one outcome per job, in order.
  ///
  /// Throws an [AppException] for a failure of the whole call (flag off,
  /// quota, rate limit, degraded mode, network on CreateUpload/Finalize).
  /// Per-image PUT failures are [UploadOutcomeStatus.failed] outcomes.
  /// [onProgress] receives `(jobId, 0..1)` (full and thumb objects, weighted
  /// by size).
  ///
  /// [stillWanted] is asked before every CreateUpload, every PUT and every
  /// FinalizeUpload (repeats included): once it answers false (the session
  /// ended) nothing more is sent and an [UploadInterruptedException] is
  /// thrown. A request already on the wire is not recalled.
  Future<List<UploadOutcome>> upload({
    required pb.MediaPurpose purpose,
    required List<UploadJob> jobs,
    void Function(String jobId, double progress)? onProgress,
    bool Function()? stillWanted,
  }) async {
    void check() {
      if (stillWanted != null && !stillWanted()) throw const _Stopped();
    }

    try {
      // Each reservation and finalization RPC accepts at most four items.
      const batchSize = 4;
      // Two batches run at once, each its own CreateUpload, PUTs and
      // FinalizeUpload. A post of 20 photos then takes three rounds instead of
      // five. Two is the bound because the server counts requests per user
      // (10 a minute for CreateUpload, shared with CreatePost, and 10 for
      // FinalizeUpload), so a third concurrent batch would only add bursts
      // that can hit those limits; the Vision cost is per photo and does not
      // change with concurrency. Two batches also hold at most eight photos'
      // bytes in memory at once.
      const batchesInFlight = 2;
      final batches = [
        for (var start = 0; start < jobs.length; start += batchSize)
          jobs.sublist(start, math.min(start + batchSize, jobs.length)),
      ];
      final outcomes = List<List<UploadOutcome>?>.filled(batches.length, null);
      var next = 0;
      Object? failure;
      StackTrace? failureStack;
      // A batch that fails as a whole stops the others from starting. The
      // ones already in flight are awaited, so nothing is still on the wire
      // when this call reports the failure.
      Future<void> worker() async {
        while (failure == null && next < batches.length) {
          final index = next++;
          try {
            outcomes[index] = await _upload(
              purpose: purpose,
              jobs: batches[index],
              onProgress: onProgress,
              check: check,
            );
          } catch (error, stack) {
            failure ??= error;
            failureStack ??= stack;
          }
        }
      }

      await Future.wait([
        for (var i = 0; i < math.min(batchesInFlight, batches.length); i++)
          worker(),
      ]);
      if (failure != null) {
        Error.throwWithStackTrace(failure!, failureStack ?? StackTrace.current);
      }
      return [for (final batch in outcomes) ...batch!];
    } on _Stopped {
      throw const UploadInterruptedException('The upload was stopped.');
    }
  }

  Future<List<UploadOutcome>> _upload({
    required pb.MediaPurpose purpose,
    required List<UploadJob> jobs,
    required void Function(String jobId, double progress)? onProgress,
    required void Function() check,
  }) async {
    final now = _clock();
    final todo = [
      for (final job in jobs)
        if (!_final.containsKey(job.id)) job,
    ];
    // Every job the caller passed (finished ones included): a replay must
    // send the original group, so a finished sibling must not break it.
    final byId = {for (final job in jobs) job.id: job};

    // 1. Reserve targets for jobs without usable URLs.
    final needIds = <String>{
      for (final job in todo)
        if (_reservations[job.id] == null ||
            _unusable(_reservations[job.id]!, now))
          job.id,
    };
    // Batches to (re)request. A batch of expired reservations replays the
    // original request (same items, same key) so the server re-signs the
    // same media ids without charging quota; the rest form one new batch.
    final batches = <List<UploadJob>>[];
    final batched = <String>{};
    for (final id in needIds) {
      final reservation = _reservations[id];
      if (reservation == null || batched.contains(id)) continue;
      final group = reservation.group;
      final intact = group.every(
        (g) =>
            byId.containsKey(g) &&
            _reservations[g]?.intent == reservation.intent,
      );
      if (!intact) continue;
      batches.add([for (final g in group) byId[g]!]);
      batched.addAll(group);
    }
    final fresh = [
      for (final job in todo)
        if (needIds.contains(job.id) && !batched.contains(job.id)) job,
    ];
    if (fresh.isNotEmpty) batches.add(fresh);

    // Note: a replay after the server's idempotency record expired is a new
    // request and charges the per-uid daily Vision-units cap for the whole group
    // again.
    for (final batch in batches) {
      // The key covers the exact image set (by local id and MD5), so the
      // same retry replays and a changed set mints a new key.
      final scheduled = batch.first.scheduled;
      if (batch.any((job) => job.scheduled != scheduled)) {
        throw StateError('Cannot mix scheduled and ordinary photos.');
      }
      final intent =
          'c|${scheduled ? 'scheduled|' : ''}${purpose.value}|'
          '${[for (final j in batch) '${j.id}:${j.image.fullMd5}:${j.image.thumbMd5}:'
                '${j.image.fullBytes.length}:${j.image.thumbBytes.length}:'
                '${j.image.width}x${j.image.height}'
                '${j.image.videoLabels == 0 ? '' : ':labels=${j.image.videoLabels}'}'].join(',')}';
      check();
      final parts = [for (final job in batch) await _partsOf(job)];
      check();
      final targets = await _repository.createUpload(
        idempotencyKey: _key(intent),
        scheduled: scheduled,
        purpose: purpose,
        images: [for (final job in batch) job.image],
        parts: parts.any((p) => p != null) ? parts : null,
      );
      final received = _clock();
      final group = [for (final job in batch) job.id];
      for (var i = 0; i < batch.length; i++) {
        final existing = _reservations[batch[i].id];
        if (existing != null &&
            existing.putDone &&
            existing.target.mediaId == targets[i].mediaId) {
          continue; // replayed ids: already PUT, keep as is
        }
        final renewed = _Reservation(
          target: targets[i],
          receivedAt: received,
          intent: intent,
          group: group,
        );
        if (existing != null && existing.target.mediaId == targets[i].mediaId) {
          // Fresh URLs for the same media id: the parts already stored stay.
          renewed.partsDone.addAll(existing.partsDone);
        }
        _reservations[batch[i].id] = renewed;
      }
    }

    // 2. PUT what has not been PUT yet: the pictures at the same time, each
    // full file before its thumbnail.
    final failures = <String, AppException>{};
    Future<void> put(UploadJob job) async {
      final reservation = _reservations[job.id];
      if (reservation == null) return;
      if (reservation.putDone) {
        onProgress?.call(job.id, 1);
        return;
      }
      try {
        final full = job.image.fullBytes;
        final thumb = job.image.thumbBytes;
        final total = full.length + thumb.length;
        // A large file reports its bytes as they go out (a video shows
        // steady progress instead of sitting at 0 until it is done).
        void Function(int)? sent(int before, Uint8List bytes) =>
            onProgress == null || bytes.length < _streamedPutBytes
            ? null
            : (n) => onProgress(job.id, (before + n) / total);
        final fullParts = reservation.target.fullParts;
        if (fullParts.isEmpty) {
          check();
          await _putObject(reservation.target.full, full, sent(0, full));
        } else {
          // One part at a time, in order: a failure keeps the parts already
          // stored, and the retry (re-signed if needed) sends only the rest.
          for (var p = 0; p < fullParts.length; p++) {
            if (reservation.partsDone.contains(p)) continue;
            check();
            final part = partOf(full, p);
            await _putObject(
              fullParts[p],
              part,
              sent(p * kUploadPartBytes, part),
            );
            reservation.partsDone.add(p);
            onProgress?.call(
              job.id,
              (p * kUploadPartBytes + part.length) / total,
            );
          }
        }
        onProgress?.call(job.id, full.length / total);
        check();
        await _putObject(
          reservation.target.thumb,
          thumb,
          sent(full.length, thumb),
        );
        onProgress?.call(job.id, 1);
        reservation.putDone = true;
      } on StorageRefusedException catch (error) {
        // Storage said no (expired or altered URL): drop the URLs so the
        // next attempt re-signs them under the same key.
        reservation.urlsDead = true;
        failures[job.id] = UploadInterruptedException(
          'Upload refused (${error.status}).',
        );
      } on UnknownApiException {
        // A 5xx from storage: already reported by the repository.
        failures[job.id] = const UploadInterruptedException(
          'Storage had a problem.',
        );
      } on AppException catch (error) {
        // One image failing must not stop the others; a flag-off or quota
        // answer cannot happen here (PUTs go straight to storage).
        failures[job.id] = error;
      }
    }

    await Future.wait([for (final job in todo) put(job)]);

    // 3. Finalize everything that was PUT and still reserved (not forgotten).
    final toFinalize = <(UploadJob, _Reservation)>[
      for (final job in todo)
        if (_reservations[job.id] case final r? when r.putDone) (job, r),
    ];
    if (toFinalize.isNotEmpty) {
      final ids = [for (final (_, r) in toFinalize) r.target.mediaId];
      // Retrying the same set replays; the key is dropped once it answered.
      final finalizeIntent = 'f|${ids.join(',')}';
      final List<pb.MediaResult> results;
      try {
        results = await _finalize(
          check: check,
          key: _key(finalizeIntent),
          items: [
            for (final (job, r) in toFinalize)
              FinalizeRequestItem(
                mediaId: r.target.mediaId,
                blurhash: job.image.blurhash,
              ),
          ],
          // The server's one GIF slot may be busy (MEDIA_NOT_READY, retry):
          // for a lone GIF that is waited out, not treated as a lost object.
          waitForGifSlot:
              toFinalize.length == 1 &&
              (toFinalize.single.$1.image.isGif ||
                  toFinalize.single.$1.image.contentType == kVideoContentType),
        );
      } on MediaNotReadyException catch (error) {
        // The server did not find the object: PUT it again (re-signed).
        final jobId = jobIdForMedia(error.mediaId ?? '');
        final reservation = jobId == null ? null : _reservations[jobId];
        // A part the server did not find is sent again with the rest (the
        // stored ones answer 412, which is success).
        if (reservation != null) {
          reservation.putDone = false;
          reservation.urlsDead = true;
          reservation.partsDone.clear();
        } else {
          // Unknown media id: any object may be the missing one.
          for (final (_, r) in toFinalize) {
            r.putDone = false;
            r.urlsDead = true;
            r.partsDone.clear();
          }
        }
        rethrow;
      }
      _keys.remove(finalizeIntent);
      final byMedia = {for (final r in results) r.mediaId: r};
      for (final (job, r) in toFinalize) {
        if (!identical(_reservations[job.id], r)) continue;
        final mediaId = r.target.mediaId;
        final result = byMedia[mediaId];
        if (result == null) {
          failures[job.id] = _anomaly('Upload was not confirmed.');
          continue;
        }
        switch (result.status) {
          case pb.MediaStatus.MEDIA_STATUS_READY ||
              pb.MediaStatus.MEDIA_STATUS_READY_UNSCREENED:
            _final[job.id] = UploadOutcome(
              id: job.id,
              status: UploadOutcomeStatus.ready,
              mediaId: mediaId,
            );
          case pb.MediaStatus.MEDIA_STATUS_REJECTED:
            _final[job.id] = UploadOutcome(
              id: job.id,
              status: UploadOutcomeStatus.rejected,
              reason: result.rejectionReason,
            );
          default:
            // Still PENDING (should not happen): finalize again next time.
            failures[job.id] = _anomaly('Upload is not ready yet.');
        }
      }
    }

    return [
      for (final job in jobs)
        _final[job.id] ??
            UploadOutcome(
              id: job.id,
              status: UploadOutcomeStatus.failed,
              error:
                  failures[job.id] ??
                  const UploadInterruptedException('Upload did not finish.'),
            ),
    ];
  }
}

/// Thrown inside [MediaUploader.upload] when its caller no longer wants the
/// upload; not an [AppException], so no per-image handler takes it for a
/// failed image.
class _Stopped implements Exception {
  const _Stopped();
}
