import 'package:flutter/foundation.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacon_text_rules.dart' show isBeaconId;
import '../../posts/data/posts_repository.dart';
import '../data/notifications_repository.dart';
import '../data/notifications_store.dart' show NotificationEntry;

/// What a notification is about, read live: the text of its post, or its
/// plan. The server decides per viewer; something they may no longer see has
/// neither.
class NotificationSubject {
  const NotificationSubject.none() : text = null, plan = null;
  const NotificationSubject.post(String this.text) : plan = null;
  const NotificationSubject.plan(beacons.BeaconView this.plan) : text = null;

  final String? text;
  final beacons.BeaconView? plan;
}

/// The subjects already read, kept with the repository for the session so
/// that coming back to the page asks nothing again.
class _Cache {
  static const _max = 250;

  final Map<String, NotificationSubject> _read = {};

  NotificationSubject? operator [](String key) => _read[key];

  void operator []=(String key, NotificationSubject subject) {
    if (!_read.containsKey(key) && _read.length >= _max) {
      _read.remove(_read.keys.first);
    }
    _read[key] = subject;
  }
}

final _caches = Expando<_Cache>('notification_subjects');

_Cache _cacheFor(NotificationsRepository repository) {
  final existing = _caches[repository];
  if (existing != null) return existing;
  final created = _Cache();
  _caches[repository] = created;
  try {
    repository.addSessionResetListener(created._read.clear);
  } catch (_) {}
  return created;
}

/// Reads the posts and plans the rows are about, a page at a time and
/// [_atOnce] together, and notifies when a batch has arrived. Without a
/// repository for a kind, its rows go without a subject.
class NotificationSubjects extends ChangeNotifier {
  NotificationSubjects({
    required NotificationsRepository notifications,
    required PostsRepository? posts,
    required BeaconsRepository? beacons,
    required UnexpectedErrorReporter onUnexpectedError,
  }) : _cache = _cacheFor(notifications),
       _posts = posts,
       _beacons = beacons,
       _report = onUnexpectedError;

  static const _atOnce = 4;

  final _Cache _cache;
  final PostsRepository? _posts;
  final BeaconsRepository? _beacons;
  final UnexpectedErrorReporter _report;
  final Set<String> _inFlight = {};

  /// Asked, and lost to the connection or a busy server.
  final Set<String> _failed = {};
  bool _disposed = false;

  /// What [n]'s subject is kept under, or null when it has none. A change to
  /// a plan reads the plan again: the answer of an earlier row is out of date.
  static String? _keyOf(pb.Notification n, {required bool plans}) =>
      switch (n.type) {
        NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST ||
        NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED =>
          plans && isBeaconId(n.beaconId) ? 'plan/${n.beaconId}' : null,
        NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED ||
        NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED =>
          plans && isBeaconId(n.beaconId) ? 'plan/${n.beaconId}/${n.id}' : null,
        NotificationType.NOTIFICATION_TYPE_REPLY ||
        NotificationType.NOTIFICATION_TYPE_MENTION ||
        NotificationType.NOTIFICATION_TYPE_QUOTE ||
        NotificationType.NOTIFICATION_TYPE_REPOST ||
        NotificationType.NOTIFICATION_TYPE_LIKE ||
        NotificationType.NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST ||
        NotificationType.NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED ||
        NotificationType.NOTIFICATION_TYPE_STORY_NOTE_DECLINED =>
          n.postId.isEmpty ? null : 'post/${n.postId}',
        _ => null,
      };

  /// The subject of [n]; null while it is not known.
  NotificationSubject? of(pb.Notification n, {required bool plans}) =>
      switch (_keyOf(n, plans: plans)) {
        final key? => _cache[key],
        null => null,
      };

  /// Reads what [entries] are about and is not known yet.
  ///
  /// A page that lands asks again for what a lost connection left out; a
  /// rebuild ([retryFailed] false) never does, so a failure is not asked on
  /// every frame.
  Future<void> resolve(
    Iterable<NotificationEntry> entries, {
    required bool plans,
    bool retryFailed = true,
  }) async {
    final wanted = <String, pb.Notification>{};
    for (final entry in entries) {
      final n = entry.value;
      final key = n == null ? null : _keyOf(n, plans: plans);
      if (key == null || _cache[key] != null || _inFlight.contains(key)) {
        continue;
      }
      if (!retryFailed && _failed.contains(key)) continue;
      if ((key.startsWith('plan/') ? _beacons : _posts) == null) continue;
      wanted[key] = n!;
    }
    _inFlight.addAll(wanted.keys);
    final all = wanted.entries.toList();
    for (var i = 0; i < all.length && !_disposed; i += _atOnce) {
      await Future.wait([
        for (final item in all.skip(i).take(_atOnce))
          _read(item.key, item.value),
      ]);
      if (!_disposed) notifyListeners();
    }
    _inFlight.removeAll(wanted.keys);
  }

  Future<void> _read(String key, pb.Notification n) async {
    try {
      _cache[key] = key.startsWith('plan/')
          ? NotificationSubject.plan(await _beacons!.getBeacon(n.beaconId))
          : NotificationSubject.post(
              (await _posts!.getPost(n.postId)).post.text
                  .trim()
                  .replaceAll(RegExp(r'\s+'), ' '),
            );
      _failed.remove(key);
    } on NotFoundException {
      // Deleted or out of reach: not asked again this session.
      _cache[key] = const NotificationSubject.none();
    } on AppException {
      _failed.add(key);
    } catch (error, stack) {
      _report(error, stack);
    } finally {
      _inFlight.remove(key);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
