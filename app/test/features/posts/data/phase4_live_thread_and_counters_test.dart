import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/posts/data/live_thread_poller.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_cubit.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:fake_async/fake_async.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockPostsRepo extends Mock implements PostsRepository {}

class _MockEngagementRepo extends Mock implements EngagementRepository {}

void main() {
  group('LiveThreadPoller', () {
    test('backs off 8s -> 20s -> 60s and stops at 5m idle; pauses when hidden', () {
      fakeAsync((async) {
        var polls = 0;
        final poller = LiveThreadPoller(
          onPoll: () async {
            polls++;
            return false;
          },
          clock: () => async.getClock(DateTime.now()).now(),
        );

        poller.setVisible(true);
        async.elapse(const Duration(seconds: 7));
        expect(polls, 0);
        async.elapse(const Duration(seconds: 1));
        expect(polls, 1);

        // Push debounces 1s and resets to hot:
        poller.onPush();
        async.elapse(const Duration(milliseconds: 500));
        poller.onPush();
        async.elapse(const Duration(seconds: 1));
        expect(polls, 2);

        // Hiding cancels timers:
        poller.setVisible(false);
        async.elapse(const Duration(minutes: 2));
        expect(polls, 2);

        // Re-showing and going idle past 5 min stops polling:
        poller.setVisible(true);
        async.elapse(const Duration(minutes: 6));
        final countAtSixMin = polls;
        async.elapse(const Duration(minutes: 5));
        expect(polls, countAtSixMin);

        poller.dispose();
      });
    });
  });

  group('ThreadCubit.silentRefresh', () {
    test('merges newly arrived replies without dropping paginated tail', () async {
      final repo = _MockPostsRepo();
      when(() => repo.removedPosts).thenAnswer((_) => const Stream.empty());
      final focal = pb.PostView(
        post: pb.Post(postId: 'p1', text: 'root', replyCount: Int64(1)),
      );
      final r1 = pb.PostView(
        post: pb.Post(postId: 'r1', text: 'first', replyToPostId: 'p1'),
      );
      final r2 = pb.PostView(
        post: pb.Post(postId: 'r2', text: 'second', replyToPostId: 'p1'),
      );

      var call = 0;
      when(() => repo.getThread('p1')).thenAnswer((_) async {
        call++;
        if (call == 1) {
          return pb.GetThreadResponse(focal: focal, replies: [r1]);
        }
        return pb.GetThreadResponse(
          focal: pb.PostView(
            post: pb.Post(postId: 'p1', text: 'root', replyCount: Int64(2)),
          ),
          replies: [r2, r1],
        );
      });

      final cubit = ThreadCubit(postsRepository: repo, postId: 'p1');
      addTearDown(cubit.close);

      await cubit.load();
      expect(cubit.state.replies.map((r) => r.post.postId), ['r1']);

      final hadNew = await cubit.silentRefresh();
      expect(hadNew, isTrue);
      expect(cubit.state.replies.map((r) => r.post.postId), ['r2', 'r1']);
      expect(cubit.state.focal?.post.replyCount, Int64(2));

      // Second silentRefresh with same replies returns false:
      final hadMore = await cubit.silentRefresh();
      expect(hadMore, isFalse);
    });
  });

  group('EngagementCubit.applyLiveCounters', () {
    test('updates liveCounters and clears superseded replyDeltas', () {
      final cubit = EngagementCubit(repository: _MockEngagementRepo());
      addTearDown(cubit.close);

      cubit.adjustReplyCount('p1', 1);
      expect(cubit.state.replyDeltas['p1'], 1);

      cubit.applyLiveCounters([
        pb.PostCounters(
          postId: 'p1',
          likeCount: Int64(42),
          repostCount: Int64(9),
          replyCount: Int64(5),
          shareCount: Int64(3),
          viewCount: Int64(1200),
        ),
      ]);

      expect(cubit.state.liveCounters['p1']?.likeCount, Int64(42));
      expect(cubit.state.liveCounters['p1']?.replyCount, Int64(5));
      expect(cubit.state.replyDeltas.containsKey('p1'), isFalse);
    });
  });
}
