import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/app_exception.dart';
import '../../auth/presentation/bloc/auth_bloc.dart';
import 'rankings_repository.dart';

/// Sends the two engagement signals only the client can observe: a video
/// watched to [videoWatchFraction], and an article read for [articleDwell].
/// Each post is reported at most once per kind per app session; the server
/// deduplicates again and ignores self-engagement. Fire and forget: a failure
/// never reaches the user, and a disabled feature stops further calls.
class ContentSignalReporter {
  ContentSignalReporter(this._repository, {String? uid}) : _uid = uid;

  static const double videoWatchFraction = 0.85;
  static const Duration articleDwell = Duration(seconds: 20);

  final RankingsRepository _repository;

  /// Whose session it is: another account has reported nothing yet.
  final String? _uid;
  final Set<String> _sent = <String>{};
  bool _off = false;

  static final Expando<ContentSignalReporter> _byRepository =
      Expando<ContentSignalReporter>('ContentSignalReporter');

  /// The session's reporter, or null where rankings is not wired.
  static ContentSignalReporter? maybeOf(BuildContext context) {
    final RankingsRepository repository;
    try {
      repository = context.read<RankingsRepository>();
    } on ProviderNotFoundException {
      return null;
    }
    final uid = context.read<AuthBloc?>()?.state.user?.uid;
    final current = _byRepository[repository];
    if (current != null && current._uid == uid) return current;
    return _byRepository[repository] = ContentSignalReporter(
      repository,
      uid: uid,
    );
  }

  /// Whether [position] of a clip [duration] long counts as a watch.
  static bool reachedWatchThreshold(Duration position, Duration duration) =>
      duration > Duration.zero &&
      position.inMilliseconds >= duration.inMilliseconds * videoWatchFraction;

  void videoWatched(String postId) => _send(postId, isVideoWatch: true);

  void articleRead(String postId) => _send(postId, isVideoWatch: false);

  void _send(String postId, {required bool isVideoWatch}) {
    if (_off || postId.isEmpty) return;
    if (!_sent.add('${isVideoWatch ? 'v' : 'a'}:$postId')) return;
    unawaited(
      _repository
          .recordContentSignal(postId: postId, isVideoWatch: isVideoWatch)
          .then<void>(
            (_) {},
            onError: (Object e) {
              if (e is FeatureDisabledException) _off = true;
            },
          ),
    );
  }
}
