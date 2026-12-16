import 'package:dzeroth/features/engagement/domain/engagement_entry.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

pb.PostView _row({
  PostKind kind = PostKind.POST_KIND_POST,
  bool liked = false,
  int likes = 4,
}) => pb.PostView(
  likedByViewer: liked,
  post: pb.Post(
    postId: 'p1',
    kind: kind,
    likeCount: Int64(likes),
    repostCount: Int64(2),
    shareCount: Int64(1),
  ),
);

void main() {
  final acted = DateTime.utc(2026, 12, 16, 10);

  group('agreesWith (audit E-06)', () {
    test('a REPOST row (no counts) agrees with the original row', () {
      final repostRow = EngagementEntry.fromView(
        _row(kind: PostKind.POST_KIND_REPOST),
      );
      final original = EngagementEntry.fromView(_row());
      expect(repostRow.agreesWith(original), isTrue);
      expect(original.agreesWith(repostRow), isTrue);
    });

    test('other flags or another known count disagree', () {
      final original = EngagementEntry.fromView(_row());
      expect(
        original.agreesWith(EngagementEntry.fromView(_row(liked: true))),
        isFalse,
      );
      expect(
        original.agreesWith(EngagementEntry.fromView(_row(likes: 5))),
        isFalse,
      );
    });

    test('a like made from a REPOST row survives the original row', () {
      final entry = EngagementEntry(
        liked: true,
        reposted: false,
        likeCount: 5,
        base: EngagementEntry.fromView(_row(kind: PostKind.POST_KIND_REPOST)),
      );
      // Long after the action, the original's row (not liked, 4 likes, the
      // same server state the REPOST row stood for) arrives.
      final later = acted.add(const Duration(hours: 1));
      expect(entry.matches(_row(), now: later), isTrue);
      expect(entry.rowIsNewer(_row()), isFalse);
    });
  });

  group('hold after an action (audit E-09)', () {
    final entry = EngagementEntry(
      liked: true,
      reposted: false,
      likeCount: 5,
      base: EngagementEntry.fromView(_row()),
      actedAt: acted,
    );
    // A row read from a cache that predates the like, with another count.
    final stale = _row(likes: 6);

    test('the entry wins over any row within the hold', () {
      final soon = acted.add(const Duration(seconds: 30));
      expect(entry.matches(stale, now: soon), isTrue);
      // The row is newer for the counts all the same.
      expect(entry.rowIsNewer(stale), isTrue);
    });

    test('after the hold a row that changed wins again', () {
      final later = acted.add(EngagementEntry.holdAfterAction);
      expect(entry.matches(stale, now: later), isFalse);
      expect(entry.matches(_row(), now: later), isTrue);
    });

    test('an entry without an action is never held', () {
      final untouched = EngagementEntry(
        liked: false,
        reposted: false,
        base: EngagementEntry.fromView(_row()),
      );
      expect(untouched.heldAt(acted), isFalse);
      expect(untouched.matches(stale, now: acted), isFalse);
    });
  });
}
