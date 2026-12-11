import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/rankings/data/content_signal_reporter.dart';
import 'package:dzeroth/features/rankings/data/rankings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo implements RankingsRepository {
  final calls = <String>[];
  Object? failWith;

  @override
  Future<bool> recordContentSignal({
    required String postId,
    required bool isVideoWatch,
  }) async {
    calls.add('${isVideoWatch ? 'video' : 'article'}:$postId');
    if (failWith != null) throw failWith!;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('watch threshold is 85% of a known duration', () {
    const d = Duration(seconds: 100);
    expect(
      ContentSignalReporter.reachedWatchThreshold(
        const Duration(seconds: 84),
        d,
      ),
      isFalse,
    );
    expect(
      ContentSignalReporter.reachedWatchThreshold(
        const Duration(seconds: 85),
        d,
      ),
      isTrue,
    );
    expect(
      ContentSignalReporter.reachedWatchThreshold(
        const Duration(seconds: 5),
        Duration.zero,
      ),
      isFalse,
    );
  });

  test('each post is reported once per kind', () async {
    final repo = _Repo();
    final r = ContentSignalReporter(repo);
    r
      ..videoWatched('1')
      ..videoWatched('1')
      ..articleRead('1')
      ..videoWatched('')
      ..videoWatched('2');
    await Future<void>.delayed(Duration.zero);
    expect(repo.calls, ['video:1', 'article:1', 'video:2']);
  });

  test('a disabled feature stops further calls; other errors do not', () async {
    final repo = _Repo()..failWith = const NetworkException('offline');
    final r = ContentSignalReporter(repo)..videoWatched('1');
    await Future<void>.delayed(Duration.zero);
    repo.failWith = const FeatureDisabledException('off');
    r.videoWatched('2');
    await Future<void>.delayed(Duration.zero);
    r.videoWatched('3');
    await Future<void>.delayed(Duration.zero);
    expect(repo.calls, ['video:1', 'video:2']);
  });
}
