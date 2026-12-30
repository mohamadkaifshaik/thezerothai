import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/bloc/communities_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_detail_cubit.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/data/likes_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_list_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/likes_list_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/presentation/bloc/lists_cubit.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/thread/post_detail_cubit.dart';
import 'package:dzeroth/features/posts/presentation/thread/thread_cubit.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/search_query.dart';
import 'package:dzeroth/features/search/domain/search_results_tab.dart';
import 'package:dzeroth/features/search/presentation/bloc/explore_feed_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_communities_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_results_cubit.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as comm_pb;
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart' as eng_pb;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph_pb;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as lists_pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockTimelineRepo extends Mock implements TimelineRepository {}

class _MockPostsRepo extends Mock implements PostsRepository {}

class _MockEngagementRepo extends Mock implements EngagementRepository {}

class _MockBookmarksRepo extends Mock implements BookmarksRepository {}

class _MockLikesRepo extends Mock implements LikesRepository {}

class _MockExploreFeedRepo extends Mock implements ExploreFeedRepository {}

class _MockSearchRepo extends Mock implements SearchRepository {}

class _MockCommunitiesRepo extends Mock implements CommunitiesRepository {}

class _MockHomeTabsRepo extends Mock implements HomeTabsRepository {}

class _MockListsRepo extends Mock implements ListsRepository {}

posts_pb.PostView _post(
  String id, {
  String authorId = 'u1',
  String replyTo = '',
  bool withPhoto = false,
}) => posts_pb.PostView(
  post: posts_pb.Post(
    postId: id,
    author: common.AuthorSnapshot(userId: authorId, handle: authorId),
    text: 'hello $id',
    replyToPostId: replyTo,
    media: withPhoto
        ? [
            common.MediaRef(
              mediaId: 'm-$id',
              url: 'https://example.com/$id.jpg',
              thumbUrl: 'https://example.com/$id-t.jpg',
              contentType: 'image/webp',
              width: 800,
              height: 800,
            ),
          ]
        : const [],
  ),
);

void main() {
  setUpAll(() {
    registerFallbackValue(const FeedKey.home());
    registerFallbackValue(posts_pb.ReplySort.REPLY_SORT_UNSPECIFIED);
    registerFallbackValue(SearchTab.SEARCH_TAB_LATEST);
    registerFallbackValue(HomeTabKind.community);
    registerFallbackValue(<String>[]);
  });

  test('TimelineCubit.refreshCounters merges live counters into EngagementCubit', () async {
    final timeline = _MockTimelineRepo();
    final posts = _MockPostsRepo();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    final removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    final entry = TimelineEntry.post('k1', '1', _post('p1'));
    final snap = TimelineSnapshot(entries: [entry]);
    when(() => timeline.cached(any())).thenAnswer((_) async => snap);
    when(() => timeline.sinceRefresh(any())).thenReturn(Duration.zero);
    when(() => posts.getPostCounters(['p1'])).thenAnswer(
      (_) async => [
        posts_pb.PostCounters(
          postId: 'p1',
          likeCount: Int64(42),
          repostCount: Int64(7),
          replyCount: Int64(3),
        ),
      ],
    );

    final cubit = TimelineCubit(
      feed: const FeedKey.home(),
      timeline: timeline,
      posts: posts,
      engagement: engagement,
    );
    await cubit.load();
    await cubit.refreshCounters();

    expect(engagement.state.liveCounters['p1']?.likeCount, Int64(42));
    expect(engagement.state.liveCounters['p1']?.repostCount, Int64(7));
    expect(engagement.state.liveCounters['p1']?.replyCount, Int64(3));

    await cubit.close();
    await engagement.close();
    await removed.close();
  });

  test('TimelineCubit.refreshCounters asks only for the rows on screen', () async {
    final timeline = _MockTimelineRepo();
    final posts = _MockPostsRepo();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    final removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    final snap = TimelineSnapshot(
      entries: [
        for (var i = 1; i <= 40; i++)
          TimelineEntry.post('k$i', '$i', _post('p$i')),
      ],
    );
    when(() => timeline.cached(any())).thenAnswer((_) async => snap);
    when(() => timeline.sinceRefresh(any())).thenReturn(Duration.zero);
    when(() => posts.getPostCounters(any())).thenAnswer(
      (_) async => [
        for (final id in ['p35', 'p36', 'p37'])
          posts_pb.PostCounters(postId: id, likeCount: Int64(5)),
      ],
    );

    final cubit = TimelineCubit(
      feed: const FeedKey.home(),
      timeline: timeline,
      posts: posts,
      engagement: engagement,
    );
    await cubit.load();
    // Deep in the feed: rows 35 to 37 are on screen; 99 is out of range.
    await cubit.refreshCounters(onScreen: [34, 35, 36, 99]);

    final asked =
        verify(() => posts.getPostCounters(captureAny())).captured.single
            as List<String>;
    expect(asked, ['p35', 'p36', 'p37']);
    expect(engagement.state.liveCounters['p36']?.likeCount, Int64(5));

    await cubit.close();
    await engagement.close();
    await removed.close();
  });

  test('a repost row gets the counts of its original as it arrives, once', () async {
    final timeline = _MockTimelineRepo();
    final posts = _MockPostsRepo();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    final removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    // The server leaves the counts of a REPOST row at 0: they are the
    // original's, which the row does not carry.
    final repost = posts_pb.PostView(
      post: posts_pb.Post(
        postId: 'r1',
        kind: posts_pb.PostKind.POST_KIND_REPOST,
        author: common.AuthorSnapshot(userId: 'u2', handle: 'u2'),
        embedded: posts_pb.EmbeddedPost(postId: 'p9'),
      ),
    );
    final snap = TimelineSnapshot(
      entries: [
        TimelineEntry.post('k1', '1', _post('p1')),
        TimelineEntry.post('k2', '2', repost),
      ],
    );
    when(() => timeline.cached(any())).thenAnswer((_) async => snap);
    when(() => timeline.sinceRefresh(any())).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => timeline.refresh(any())).thenAnswer((_) async => snap);
    when(() => posts.getPostCounters(any())).thenAnswer(
      (_) async => [
        posts_pb.PostCounters(
          postId: 'p9',
          likeCount: Int64(4),
          repostCount: Int64(1),
        ),
      ],
    );

    final cubit = TimelineCubit(
      feed: const FeedKey.home(),
      timeline: timeline,
      posts: posts,
      engagement: engagement,
    );
    await cubit.load();
    await cubit.refresh();
    await pumpEventQueue();

    // Only the original of the repost is asked for, and not again when the
    // same row comes back.
    final asked = verify(
      () => posts.getPostCounters(captureAny()),
    ).captured.single as List<String>;
    expect(asked, ['p9']);
    expect(engagement.state.liveCounters['p9']?.likeCount, Int64(4));
    expect(engagement.state.liveCounters['p9']?.repostCount, Int64(1));

    await cubit.close();
    await engagement.close();
    await removed.close();
  });

  test('TimelineCubit.refreshCounters with nothing on screen sends no request', () async {
    final timeline = _MockTimelineRepo();
    final posts = _MockPostsRepo();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    final removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    final snap = TimelineSnapshot(
      entries: [TimelineEntry.post('k1', '1', _post('p1'))],
    );
    when(() => timeline.cached(any())).thenAnswer((_) async => snap);
    when(() => timeline.sinceRefresh(any())).thenReturn(Duration.zero);

    final cubit = TimelineCubit(
      feed: const FeedKey.home(),
      timeline: timeline,
      posts: posts,
      engagement: engagement,
    );
    await cubit.load();
    await cubit.refreshCounters(onScreen: const []);

    verifyNever(() => posts.getPostCounters(any()));

    await cubit.close();
    await engagement.close();
    await removed.close();
  });

  test('TimelineCubit.refreshCounters reads a post the counters left out once and drops it when gone', () async {
    final timeline = _MockTimelineRepo();
    final posts = _MockPostsRepo();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    final removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    final snap = TimelineSnapshot(
      entries: [
        TimelineEntry.post('k1', '1', _post('p1')),
        TimelineEntry.post('k2', '2', _post('p2')),
      ],
    );
    when(() => timeline.cached(any())).thenAnswer((_) async => snap);
    when(() => timeline.sinceRefresh(any())).thenReturn(Duration.zero);
    // p2 was deleted by its author: the counters answer leaves it out.
    when(() => posts.getPostCounters(['p1', 'p2'])).thenAnswer(
      (_) async => [posts_pb.PostCounters(postId: 'p1', likeCount: Int64(1))],
    );
    when(() => posts.getPost('p2')).thenAnswer((_) async {
      removed.add('p2'); // what PostsRepository.getPost does on NOT_FOUND
      throw const NotFoundException('gone');
    });

    final cubit = TimelineCubit(
      feed: const FeedKey.home(),
      timeline: timeline,
      posts: posts,
      engagement: engagement,
    );
    await cubit.load();
    await cubit.refreshCounters();
    await pumpEventQueue();

    verify(() => posts.getPost('p2')).called(1);
    verifyNever(() => posts.getPost('p1'));
    expect(
      [for (final e in cubit.state.entries) e.postView?.post.postId],
      ['p1'],
    );

    await cubit.close();
    await engagement.close();
    await removed.close();
  });

  test('ThreadCubit notifies parent reply deletion and hides blocked authors', () async {
    final posts = _MockPostsRepo();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    final removed = StreamController<String>.broadcast();
    final rels = StreamController<RelationshipChange>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    when(
      () => posts.getThread(
        'root1',
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer(
      (_) async => posts_pb.GetThreadResponse(
        focal: _post('root1', authorId: 'authorA')
          ..post.likeCount = Int64(11),
        replies: [
          _post('rep1', authorId: 'me', replyTo: 'root1'),
          _post('rep2', authorId: 'badUser', replyTo: 'root1'),
        ],
      ),
    );
    when(
      () => posts.deletePost(
        postId: 'rep1',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async {});

    final cubit = ThreadCubit(
      postsRepository: posts,
      postId: 'root1',
      engagement: engagement,
      relationshipChanges: rels.stream,
    );
    await cubit.load();

    // Thread load published focal live counters to EngagementCubit.
    expect(engagement.state.liveCounters['root1']?.likeCount, Int64(11));

    // Deleting a reply notifies PostsRepository.notifyReplyDeleted(parentId).
    await cubit.deletePost('rep1');
    verify(() => posts.notifyReplyDeleted('root1')).called(1);

    // Blocking an author immediately hides their reply in the open thread.
    rels.add(
      RelationshipChange(
        userId: 'badUser',
        relationship: graph_pb.Relationship(userId: 'badUser', blocking: true),
        followDelta: 0,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.visibleReplies, isEmpty);

    await cubit.close();
    await engagement.close();
    await removed.close();
    await rels.close();
  });

  test('PostDetailCubit transitions to notFound when post is removed elsewhere', () async {
    final posts = _MockPostsRepo();
    final removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    when(() => posts.getPost('p1')).thenAnswer((_) async => _post('p1'));

    final cubit = PostDetailCubit(postsRepository: posts, postId: 'p1');
    await cubit.load();
    expect(cubit.state.status, PostDetailStatus.ready);

    removed.add('p1');
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.status, PostDetailStatus.notFound);

    await cubit.close();
    await removed.close();
  });

  test('ExploreFeedCubit, BookmarksListCubit, LikesListCubit, SearchResultsCubit react to removedPosts and block/mute', () async {
    final removed = StreamController<String>.broadcast();
    final rels = StreamController<RelationshipChange>.broadcast();

    // 1. ExploreFeedCubit
    final exploreRepo = _MockExploreFeedRepo();
    when(
      () => exploreRepo.load(
        pageToken: any(named: 'pageToken'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer(
      (_) async => ExploreFeedPage(
        items: [
          ExploreFeedItem(
            post: _post('e1', authorId: 'u1', withPhoto: true),
            source: ExploreFeedSource.viral,
          ),
        ],
      ),
    );
    final explore = ExploreFeedCubit(
      repository: exploreRepo,
      removedPosts: removed.stream,
      relationshipChanges: rels.stream,
    );
    await explore.start();
    expect(explore.state.entries.length, 1);

    // 2. BookmarksListCubit
    final bookmarksRepo = _MockBookmarksRepo();
    final bookmarkEvents = StreamController<BookmarkEvent>.broadcast();
    when(() => bookmarksRepo.events).thenAnswer((_) => bookmarkEvents.stream);
    when(() => bookmarksRepo.sessionGeneration).thenReturn(1);
    when(() => bookmarksRepo.isBookmarked(any())).thenReturn(true);
    when(
      () => bookmarksRepo.listBookmarks(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => eng_pb.ListBookmarksResponse(
        bookmarks: [
          eng_pb.Bookmark(post: _post('b1', authorId: 'u1')),
          eng_pb.Bookmark(post: _post('b2', authorId: 'u2')),
        ],
      ),
    );
    final bookmarks = BookmarksListCubit(
      repository: bookmarksRepo,
      removedPosts: removed.stream,
      relationshipChanges: rels.stream,
    );
    await bookmarks.load();
    expect(bookmarks.state.hidden, isEmpty);

    // 3. LikesListCubit
    final likesRepo = _MockLikesRepo();
    final sessionEnds = StreamController<void>.broadcast();
    final engagement = EngagementCubit(repository: _MockEngagementRepo());
    when(() => likesRepo.sessionEnds).thenAnswer((_) => sessionEnds.stream);
    when(() => likesRepo.sessionGeneration).thenReturn(1);
    when(
      () => likesRepo.fetchPage(pageSize: any(named: 'pageSize')),
    ).thenAnswer(
      (_) async => LikesPage(
        posts: [_post('l1', authorId: 'u1'), _post('l2', authorId: 'u2')],
        nextPageToken: '',
      ),
    );
    final likes = LikesListCubit(
      repository: likesRepo,
      engagement: engagement,
      removedPosts: removed.stream,
      relationshipChanges: rels.stream,
    );
    await likes.load();
    expect(likes.state.hidden, isEmpty);

    // 4. SearchResultsCubit
    final searchRepo = _MockSearchRepo();
    when(
      () => searchRepo.searchPosts(
        any(),
        tab: any(named: 'tab'),
        pageSize: any(named: 'pageSize'),
        fromFollowing: any(named: 'fromFollowing'),
      ),
    ).thenAnswer(
      (_) async => SearchPostsPage(
        posts: [_post('s1', authorId: 'u1'), _post('s2', authorId: 'u2')],
      ),
    );
    final search = SearchResultsCubit(
      repository: searchRepo,
      tab: SearchResultsTab.latest,
      query: SearchQuery.parse('hello'),
      removedPosts: removed.stream,
      relationshipChanges: rels.stream,
    );
    await search.load();
    expect(search.state.posts.length, 2);

    // Emit removed posts
    removed
      ..add('e1')
      ..add('b1')
      ..add('l1')
      ..add('s1');
    await Future<void>.delayed(Duration.zero);
    expect(explore.state.entries, isEmpty);
    expect(bookmarks.state.hidden, contains('b1'));
    expect(bookmarks.state.removal, isNull); // no Undo snackbar for delete
    expect(likes.state.hidden, contains('l1'));
    expect(search.state.posts.map((p) => p.post.postId), ['s2']);

    // Emit block on u2
    rels.add(
      RelationshipChange(
        userId: 'u2',
        relationship: graph_pb.Relationship(userId: 'u2', blocking: true),
        followDelta: 0,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(bookmarks.state.hidden, containsAll(['b1', 'b2']));
    expect(likes.state.hidden, containsAll(['l1', 'l2']));
    expect(search.state.posts, isEmpty);

    await explore.close();
    await bookmarks.close();
    await likes.close();
    await search.close();
    await engagement.close();
    await removed.close();
    await rels.close();
    await bookmarkEvents.close();
    await sessionEnds.close();
  });

  test('CommunitiesRepository.changes syncs CommunitiesCubit, CommunityDetailCubit, and SearchCommunitiesCubit', () async {
    final commRepo = _MockCommunitiesRepo();
    final tabsRepo = _MockHomeTabsRepo();
    final searchRepo = _MockSearchRepo();
    final commChanges = StreamController<comm_pb.Community>.broadcast();
    when(() => commRepo.changes).thenAnswer((_) => commChanges.stream);
    when(() => tabsRepo.changes).thenAnswer((_) => const Stream.empty());
    when(() => tabsRepo.isPinned(any(), any())).thenReturn(false);
    when(() => tabsRepo.isFull).thenReturn(false);
    when(() => tabsRepo.writeUnavailable).thenReturn(false);

    final initial = comm_pb.Community(
      communityId: 'c1',
      name: 'Flutter',
      viewerRole: comm_pb.CommunityRole.COMMUNITY_ROLE_UNSPECIFIED,
    );
    when(
      () => commRepo.listMyCommunities(pageSize: any(named: 'pageSize')),
    ).thenAnswer(
      (_) async => const MyCommunities(communities: [], canCreate: false),
    );
    when(
      () => commRepo.listCommunities(pageSize: any(named: 'pageSize')),
    ).thenAnswer((_) async => CommunitiesPage(communities: [initial]));
    when(() => commRepo.getCommunity('c1')).thenAnswer(
      (_) async => comm_pb.GetCommunityResponse(community: initial),
    );
    when(
      () => searchRepo.searchCommunities(
        'flutter',
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((_) async => SearchCommunitiesPage(communities: [initial]));

    final listCubit = CommunitiesCubit(repository: commRepo);
    final detailCubit = CommunityDetailCubit(
      communityId: 'c1',
      communities: commRepo,
      tabs: tabsRepo,
    );
    final searchCubit = SearchCommunitiesCubit(
      repository: searchRepo,
      query: 'flutter',
      communityChanges: commChanges.stream,
    );
    await Future.wait([listCubit.load(), detailCubit.load(), searchCubit.load()]);

    // Join event arrives
    final joined = comm_pb.Community(
      communityId: 'c1',
      name: 'Flutter',
      viewerRole: comm_pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
    );
    commChanges.add(joined);
    await Future<void>.delayed(Duration.zero);

    expect(listCubit.state.mine.map((c) => c.communityId), ['c1']);
    expect(
      listCubit.state.directory.single.viewerRole,
      comm_pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
    );
    expect(
      detailCubit.state.community?.viewerRole,
      comm_pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
    );
    expect(
      searchCubit.state.communities.single.viewerRole,
      comm_pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
    );

    // Leave event arrives
    commChanges.add(initial);
    await Future<void>.delayed(Duration.zero);
    expect(listCubit.state.mine, isEmpty);
    expect(
      detailCubit.state.community?.viewerRole,
      comm_pb.CommunityRole.COMMUNITY_ROLE_UNSPECIFIED,
    );

    await listCubit.close();
    await detailCubit.close();
    await searchCubit.close();
    await commChanges.close();
  });

  test('ListsCubit reacts to headerChanges, createdLists, and deletedLists', () async {
    final listsRepo = _MockListsRepo();
    final headers = StreamController<lists_pb.ListInfo>.broadcast();
    final created = StreamController<lists_pb.ListInfo>.broadcast();
    final deleted = StreamController<String>.broadcast();
    when(() => listsRepo.headerChanges).thenAnswer((_) => headers.stream);
    when(() => listsRepo.createdLists).thenAnswer((_) => created.stream);
    when(() => listsRepo.deletedLists).thenAnswer((_) => deleted.stream);

    final l1 = lists_pb.ListInfo(listId: 'l1', name: 'News', memberCount: 2);
    when(
      () => listsRepo.listUserLists(
        ownerId: any(named: 'ownerId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => ListsPage(lists: [l1]));

    final cubit = ListsCubit(repository: listsRepo);
    await cubit.load();
    expect(cubit.state.lists.map((l) => l.name), ['News']);

    // Header updated (e.g. edited or member added on ListDetailScreen)
    headers.add(
      lists_pb.ListInfo(listId: 'l1', name: 'Tech News', memberCount: 3),
    );
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.lists.single.name, 'Tech News');
    expect(cubit.state.lists.single.memberCount, 3);

    // New list created elsewhere
    created.add(lists_pb.ListInfo(listId: 'l2', name: 'Friends'));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.lists.map((l) => l.listId), ['l1', 'l2']);

    // List deleted elsewhere
    deleted.add('l1');
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.lists.map((l) => l.listId), ['l2']);

    await cubit.close();
    await headers.close();
    await created.close();
    await deleted.close();
  });
}
