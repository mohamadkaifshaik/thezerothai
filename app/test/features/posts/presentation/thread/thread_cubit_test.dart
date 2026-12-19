import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_cubit.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';

pb.GetThreadResponse thread({
  int focal = 1,
  List<int> replies = const [],
  String next = '',
  pb.PostView? parent,
  pb.PostView? root,
  bool parentUnavailable = false,
  bool rootUnavailable = false,
}) => pb.GetThreadResponse(
  focal: postView(focal),
  parent: parent,
  root: root,
  replies: [for (final n in replies) postView(n)],
  nextPageToken: next,
  parentUnavailable: parentUnavailable,
  rootUnavailable: rootUnavailable,
);

void main() {
  late MockPostsRepository repo;
  late ThreadCubit cubit;
  late StreamController<String> removed;

  setUp(() {
    removed = StreamController<String>.broadcast();
    repo = MockPostsRepository();
    when(() => repo.removedPosts).thenAnswer((_) => removed.stream);
    cubit = ThreadCubit(postsRepository: repo, postId: postId(1));
  });

  tearDown(() async {
    await cubit.close();
    await removed.close();
  });

  void stub(Future<pb.GetThreadResponse> Function(String token) answer) {
    when(
      () => repo.getThread(
        postId(1),
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((i) => answer(i.namedArguments[#pageToken] as String));
  }

  for (final failOld in [true, false]) {
    test(
      'latest sort owns replies and cursor despite stale page and sort (error=$failOld)',
      () async {
        final page = Completer<pb.GetThreadResponse>();
        final top = Completer<pb.GetThreadResponse>();
        final newest = Completer<pb.GetThreadResponse>();
        stub(
          (token) async =>
              token.isEmpty ? thread(replies: [2], next: 'old') : page.future,
        );
        const a = pb.ReplySort.REPLY_SORT_TOP;
        const b = pb.ReplySort.REPLY_SORT_NEWEST;
        when(() => repo.getThread(postId(1), sort: a))
            .thenAnswer((_) => top.future);
        when(() => repo.getThread(postId(1), sort: b))
            .thenAnswer((_) => newest.future);
        await cubit.load();
        final more = cubit.loadMore();
        final first = cubit.changeSort(a);
        final last = cubit.changeSort(b);
        cubit.replyPosted(postView(5));
        cubit.replyPosted(postView(6));
        page.completeError(const NetworkException('old page'));
        await more;
        expect(cubit.state.loadingMore, isFalse);
        expect(cubit.state.loadMoreError, isNull);
        newest.complete(thread(replies: [5, 4], next: 'fresh'));
        await last;
        if (failOld) {
          top.completeError(const NotFoundException('old'));
        } else {
          top.complete(thread(replies: [3]));
        }
        await first;
        expect(cubit.state.sort, b);
        expect(cubit.state.nextPageToken, 'fresh');
        expect(cubit.state.replies.map((r) => r.post.postId), [
          postId(5),
          postId(4),
          postId(6),
        ]);
      },
    );
  }

  test('pull during sorting requests the selected sort', () async {
    stub((_) async => thread(replies: [2]));
    await cubit.load();
    final slow = Completer<pb.GetThreadResponse>();
    const sort = pb.ReplySort.REPLY_SORT_TOP;
    var calls = 0;
    when(() => repo.getThread(postId(1), sort: sort)).thenAnswer(
      (_) async => ++calls == 1 ? slow.future : thread(replies: [4]),
    );
    final first = cubit.changeSort(sort);
    await cubit.refresh();
    slow.complete(thread(replies: [3]));
    await first;
    expect(cubit.state.sort, sort);
    expect(cubit.state.replies.single.post.postId, postId(4));
  });

  test('loads the focal post, context flags and first page', () async {
    stub(
      (_) async => thread(
        replies: [2, 3],
        next: 'n1',
        parentUnavailable: true,
        rootUnavailable: true,
      ),
    );

    await cubit.load();

    final s = cubit.state;
    expect(s.status, ThreadStatus.ready);
    expect(s.focal!.post.postId, postId(1));
    expect(s.parentUnavailable, isTrue);
    expect(s.rootUnavailable, isTrue);
    expect(s.parent, isNull);
    expect(s.replies.map((r) => r.post.postId), [postId(2), postId(3)]);
    expect(s.hasMore, isTrue);
  });

  test(
    'loadMore follows the token, dedupes and drops the focal post',
    () async {
      stub(
        (token) async => token.isEmpty
            ? thread(replies: [2], next: 'n1')
            : thread(replies: [2, 3, 1], next: ''),
      );
      await cubit.load();

      await cubit.loadMore();

      expect(cubit.state.replies.map((r) => r.post.postId), [
        postId(2),
        postId(3),
      ]);
      expect(cubit.state.hasMore, isFalse);
      // Exhausted: no further request.
      await cubit.loadMore();
      verify(
        () => repo.getThread(
          postId(1),
          pageToken: any(named: 'pageToken'),
          pageSize: any(named: 'pageSize'),
        ),
      ).called(2);
    },
  );

  test('concurrent loadMore calls send one request', () async {
    final page = Completer<pb.GetThreadResponse>();
    stub(
      (token) => token.isEmpty
          ? Future.value(thread(replies: [2], next: 'n1'))
          : page.future,
    );
    await cubit.load();

    final a = cubit.loadMore();
    final b = cubit.loadMore();
    page.complete(thread(replies: [3]));
    await Future.wait([a, b]);

    verify(
      () => repo.getThread(
        postId(1),
        pageToken: 'n1',
        pageSize: any(named: 'pageSize'),
      ),
    ).called(1);
    expect(cubit.state.replies, hasLength(2));
  });

  test('a failed page keeps the replies and offers a retry', () async {
    var fail = true;
    stub((token) async {
      if (token.isEmpty) return thread(replies: [2], next: 'n1');
      if (fail) throw const NetworkException('offline');
      return thread(replies: [3]);
    });
    await cubit.load();

    await cubit.loadMore();
    expect(cubit.state.loadMoreError, isA<NetworkException>());
    expect(cubit.state.replies, hasLength(1));
    expect(cubit.state.loadingMore, isFalse);

    // Scrolling must not retry a failing page; only Retry does.
    await cubit.loadMore();
    verify(
      () => repo.getThread(
        postId(1),
        pageToken: 'n1',
        pageSize: any(named: 'pageSize'),
      ),
    ).called(1);

    fail = false;
    await cubit.retryLoadMore();
    expect(cubit.state.loadMoreError, isNull);
    expect(cubit.state.replies, hasLength(2));
  });

  test('a rejected page token restarts the thread once', () async {
    var calls = 0;
    stub((token) async {
      calls++;
      if (token == 'old') throw const ValidationException('page_token');
      return thread(
        replies: [2],
        next: token.isEmpty && calls == 1 ? 'old' : '',
      );
    });
    await cubit.load();
    expect(cubit.state.nextPageToken, 'old');

    await cubit.loadMore();

    expect(cubit.state.status, ThreadStatus.ready);
    expect(cubit.state.replies, hasLength(1));
    expect(cubit.state.hasMore, isFalse);
  });

  test('a token rejected again after the restart stops with a retry', () async {
    var restarts = 0;
    stub((token) async {
      if (token == 'old') {
        restarts++;
        throw const ValidationException('page_token');
      }
      return thread(replies: [2], next: 'old');
    });
    await cubit.load();

    await cubit.loadMore(); // rejected -> one restart -> 'old' again
    expect(cubit.state.status, ThreadStatus.ready);
    await cubit.loadMore(); // rejected again: capped
    expect(cubit.state.loadMoreError, isA<ValidationException>());
    expect(restarts, 2);

    await cubit.loadMore(); // no automatic retry
    expect(restarts, 2);
  });

  test('a held RATE_LIMITED answer shows inline and Retry sends again once '
      'the repository lets it through', () async {
    var held = true;
    stub((token) async {
      if (token.isEmpty) return thread(replies: [2], next: 'n1');
      if (held) {
        throw const RateLimitedException(
          'slow down',
          retryAfter: Duration(seconds: 30),
          limitName: 'search_daily',
        );
      }
      return thread(replies: [3]);
    });
    await cubit.load();

    await cubit.loadMore();
    expect(cubit.state.loadMoreError, isA<RateLimitedException>());
    await cubit.loadMore(); // scrolling does not retry
    verify(
      () => repo.getThread(
        postId(1),
        pageToken: 'n1',
        pageSize: any(named: 'pageSize'),
      ),
    ).called(1);

    held = false;
    await cubit.retryLoadMore();
    expect(cubit.state.replies, hasLength(2));
    expect(cubit.state.loadMoreError, isNull);
  });

  test('a reply added locally keeps the server position when its page '
      'arrives', () async {
    stub(
      (token) async => token.isEmpty
          ? thread(replies: [2], next: 'n1')
          : thread(replies: [3, 9, 4]),
    );
    await cubit.load();

    cubit.replyPosted(postView(9, authorId: 'me'));
    await cubit.loadMore();

    expect(cubit.state.replies.map((r) => r.post.postId), [
      postId(2),
      postId(3),
      postId(9),
      postId(4),
    ]);
  });

  test('a stale page cannot overwrite a refreshed thread', () async {
    final page = Completer<pb.GetThreadResponse>();
    var firsts = 0;
    stub((token) {
      if (token.isEmpty) {
        firsts++;
        return Future.value(
          firsts == 1
              ? thread(replies: [2], next: 'n1')
              : thread(replies: [2, 4], next: 'fresh'),
        );
      }
      return page.future;
    });
    await cubit.load();

    final more = cubit.loadMore();
    await cubit.refresh();
    page.complete(thread(replies: [3], next: 'stale'));
    await more;

    expect(cubit.state.nextPageToken, 'fresh');
    expect(cubit.state.replies.map((r) => r.post.postId), [
      postId(2),
      postId(4),
    ]);
    expect(cubit.state.loadingMore, isFalse);
  });

  test('refresh keeps hidden authors and a disabled composer', () async {
    stub((_) async => thread(replies: [2]));
    await cubit.load();
    cubit.setAuthorHidden('u1', hidden: true);
    cubit.repliesBecameUnavailable();

    await cubit.refresh();

    expect(cubit.state.hiddenAuthors, {'u1'});
    expect(cubit.state.repliesDisabled, isTrue);
  });

  test('a removed post leaves the replies; a removed parent is a '
      'tombstone', () async {
    stub(
      (_) async =>
          thread(replies: [2, 3], parent: postView(5), root: postView(6)),
    );
    await cubit.load();

    removed.add(postId(2));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.replies.map((r) => r.post.postId), [postId(3)]);

    removed.add(postId(5));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.parent, isNull);
    expect(cubit.state.parentUnavailable, isTrue);
    expect(cubit.state.root, isNotNull);
    expect(cubit.state.rootUnavailable, isFalse);

    removed.add(postId(6));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.rootUnavailable, isTrue);

    // The focal post itself is handled by delete/NOT_FOUND, not here.
    removed.add(postId(1));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.status, ThreadStatus.ready);
  });

  test('close cancels the removed-posts subscription', () async {
    expect(removed.hasListener, isTrue);
    await cubit.close();
    expect(removed.hasListener, isFalse);
  });

  test('NOT_FOUND is final; FEATURE_DISABLED degrades; others retry', () async {
    stub((_) async => throw const NotFoundException('gone'));
    await cubit.load();
    expect(cubit.state.status, ThreadStatus.notFound);

    stub((_) async => throw const FeatureDisabledException('off'));
    await cubit.load();
    expect(cubit.state.status, ThreadStatus.disabled);

    stub((_) async => throw const NetworkException('offline'));
    await cubit.load();
    expect(cubit.state.status, ThreadStatus.error);

    stub((_) async => thread());
    await cubit.load();
    expect(cubit.state.status, ThreadStatus.ready);
  });

  test('refresh keeps the thread on a failed refetch', () async {
    stub((_) async => thread(replies: [2]));
    await cubit.load();

    stub((_) async => throw const NetworkException('offline'));
    await cubit.refresh();

    expect(cubit.state.status, ThreadStatus.ready);
    expect(cubit.state.replies, hasLength(1));
    expect(cubit.state.refreshError, isA<NetworkException>());

    cubit.refreshErrorShown();
    expect(cubit.state.refreshError, isNull);
  });

  test('replyPosted appends once; blocked authors are hidden', () async {
    stub((_) async => thread(replies: [2]));
    await cubit.load();

    cubit.replyPosted(postView(9, authorId: 'me'));
    cubit.replyPosted(postView(9, authorId: 'me'));
    expect(cubit.state.replies.map((r) => r.post.postId), [
      postId(2),
      postId(9),
    ]);

    cubit.setAuthorHidden('me', hidden: true);
    expect(cubit.state.visibleReplies.map((r) => r.post.postId), [postId(2)]);
    cubit.setAuthorHidden('me', hidden: false);
    expect(cubit.state.visibleReplies, hasLength(2));
  });

  test('deleting a reply removes it; deleting the focal post leaves', () async {
    stub((_) async => thread(replies: [2, 3]));
    when(
      () => repo.deletePost(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async {});
    await cubit.load();

    await cubit.deletePost(postId(2));
    expect(cubit.state.replies.map((r) => r.post.postId), [postId(3)]);
    expect(cubit.state.status, ThreadStatus.ready);

    await cubit.deletePost(postId(1));
    expect(cubit.state.status, ThreadStatus.deleted);
  });

  test('a failed delete is rethrown and its retry reuses the key', () async {
    stub((_) async => thread(replies: [2]));
    final keys = <String>[];
    var fail = true;
    when(
      () => repo.deletePost(
        postId: any(named: 'postId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((i) async {
      keys.add(i.namedArguments[#idempotencyKey] as String);
      if (fail) throw const NetworkException('offline');
    });
    await cubit.load();

    await expectLater(
      cubit.deletePost(postId(2)),
      throwsA(isA<NetworkException>()),
    );
    fail = false;
    await cubit.deletePost(postId(2));

    expect(keys, hasLength(2));
    expect(keys[0], keys[1]);
    expect(cubit.state.replies, isEmpty);
  });
}
