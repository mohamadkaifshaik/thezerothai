import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;

/// The feeds of a device whose disk is full: it is read as ever, and what the
/// app stores after a call of its own fails. [tried] names those writes.
class FullDiskTimelineStore extends TimelineStore {
  FullDiskTimelineStore(super.db);

  final List<String> tried = [];

  Future<void> _full(String write) async {
    tried.add(write);
    throw StateError('the disk is full');
  }

  @override
  Future<void> insertOwnPost(
    pb.PostView view, {
    required Iterable<FeedKey> feeds,
    required int session,
  }) => _full('insertOwnPost');

  @override
  Future<void> removePost(String postId) => _full('removePost');
}
