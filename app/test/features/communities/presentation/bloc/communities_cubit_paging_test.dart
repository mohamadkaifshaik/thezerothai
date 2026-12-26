import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/domain/community_search.dart';
import 'package:dzeroth/features/communities/presentation/bloc/communities_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/communities_state.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

pb.Community _c(int i) => pb.Community(communityId: 'c$i', name: 'C$i');

const _new = pb.CommunityDirectorySort.COMMUNITY_DIRECTORY_SORT_NEW;

void main() {
  late _MockCommunities repo;

  setUp(() {
    repo = _MockCommunities();
    when(() => repo.enabled).thenReturn(true);
    when(
      () => repo.listMyCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => const MyCommunities(communities: [], canCreate: false),
    );
  });

  void stubPage({
    pb.CommunityDirectorySort? sort,
    String token = '',
    required List<pb.Community> rows,
    String next = '',
  }) {
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: token,
        sort: sort,
      ),
    ).thenAnswer(
      (_) async => CommunitiesPage(communities: rows, nextPageToken: next),
    );
  }

  test('Show more appends the next page without repeats', () async {
    stubPage(rows: [_c(1), _c(2)], next: 't1');
    stubPage(token: 't1', rows: [_c(2), _c(3)]);
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state.directoryHasMore, isTrue);

    expect(await cubit.loadMoreDirectory(), isNull);
    expect(cubit.state.directory.map((c) => c.communityId), ['c1', 'c2', 'c3']);
    expect(cubit.state.directoryHasMore, isFalse);
    expect(cubit.state.directoryLoadingMore, isFalse);
    // The last page: nothing more is asked.
    expect(await cubit.loadMoreDirectory(), isNull);
    verify(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: 't1',
        sort: null,
      ),
    ).called(1);
  });

  test(
    'the viewer\'s own are not listed again; one joined here stays',
    () async {
      stubPage(
        rows: [
          _c(1)..viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR,
          _c(2),
        ],
        next: 't1',
      );
      when(
        () => repo.joinCommunity(
          idempotencyKey: any(named: 'idempotencyKey'),
          communityId: 'c2',
        ),
      ).thenAnswer(
        (_) async => _c(2)..viewerRole = pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
      );
      final cubit = CommunitiesCubit(repository: repo);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.directory.map((c) => c.communityId), ['c2']);

      await cubit.join(cubit.state.directory.single);
      expect(cubit.state.directory.map((c) => c.communityId), ['c2']);
      expect(cubit.state.mine.map((c) => c.communityId), ['c2']);
    },
  );

  test('a failed Show more keeps the list and its token', () async {
    stubPage(rows: [_c(1)], next: 't1');
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: 't1',
        sort: null,
      ),
    ).thenThrow(const NetworkException('offline'));
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();

    expect(await cubit.loadMoreDirectory(), isA<NetworkException>());
    expect(cubit.state.directory.map((c) => c.communityId), ['c1']);
    expect(cubit.state.directoryHasMore, isTrue);
    expect(cubit.state.directoryLoadingMore, isFalse);

    stubPage(token: 't1', rows: [_c(2)]);
    expect(await cubit.loadMoreDirectory(), isNull);
    expect(cubit.state.directory.map((c) => c.communityId), ['c1', 'c2']);
  });

  test(
    'New loads its own first page; a page of the old order is dropped',
    () async {
      stubPage(rows: [_c(1)], next: 't1');
      stubPage(sort: _new, rows: [_c(9), _c(8)], next: 'n1');
      final cubit = CommunitiesCubit(repository: repo);
      addTearDown(cubit.close);
      await cubit.load();

      final held = Completer<CommunitiesPage>();
      when(
        () => repo.listCommunities(
          pageSize: any(named: 'pageSize'),
          pageToken: 't1',
          sort: null,
        ),
      ).thenAnswer((_) => held.future);
      final more = cubit.loadMoreDirectory();

      final switched = cubit.setSort(CommunitiesSort.newest);
      expect(cubit.state.sort, CommunitiesSort.newest);
      expect(cubit.state.directoryStatus, CommunitiesLoad.loading);
      await switched;
      held.complete(CommunitiesPage(communities: [_c(2)]));
      await more;

      expect(cubit.state.directory.map((c) => c.communityId), ['c9', 'c8']);
      expect(cubit.state.directoryHasMore, isTrue);

      stubPage(sort: _new, token: 'n1', rows: [_c(7)]);
      await cubit.loadMoreDirectory();
      expect(cubit.state.directory.map((c) => c.communityId), [
        'c9',
        'c8',
        'c7',
      ]);
    },
  );

  test('the same sort again asks nothing', () async {
    stubPage(rows: [_c(1)]);
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();
    await cubit.setSort(CommunitiesSort.top);
    verify(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
        sort: any(named: 'sort'),
      ),
    ).called(1);
  });

  test('a category asks the server for it and pages within it', () async {
    stubPage(rows: [_c(1), _c(2)]);
    const tech = pb.CommunityCategory.COMMUNITY_CATEGORY_TECH;
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: '',
        category: tech,
      ),
    ).thenAnswer(
      (_) async => CommunitiesPage(communities: [_c(2)], nextPageToken: 'k1'),
    );
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: 'k1',
        category: tech,
      ),
    ).thenAnswer((_) async => CommunitiesPage(communities: [_c(5)]));
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.setCategory(CommunityTopic.tech);
    expect(cubit.state.category, CommunityTopic.tech);
    expect(cubit.state.directory.map((c) => c.communityId), ['c2']);
    await cubit.loadMoreDirectory();
    expect(cubit.state.directory.map((c) => c.communityId), ['c2', 'c5']);

    await cubit.setCategory(CommunityTopic.forYou);
    expect(cubit.state.directory.map((c) => c.communityId), ['c1', 'c2']);
  });

  test('labels and filters follow the wire category', () {
    final music = pb.Community(
      communityId: 'm',
      category: pb.CommunityCategory.COMMUNITY_CATEGORY_MUSIC,
    );
    final other = pb.Community(
      communityId: 'o',
      category: pb.CommunityCategory.COMMUNITY_CATEGORY_OTHER,
    );
    expect(CommunityTopic.of(music), CommunityTopic.music);
    expect(CommunityTopic.of(other), CommunityTopic.forYou);
    expect(CommunityTopic.of(pb.Community()), CommunityTopic.forYou);
    expect(CommunityTopic.music.matches(music), isTrue);
    expect(CommunityTopic.tech.matches(music), isFalse);
    expect(CommunityTopic.forYou.matches(other), isTrue);
    expect(CommunityTopic.forYou.label, 'For you');
    expect(
      communityCategoryLabel(pb.CommunityCategory.COMMUNITY_CATEGORY_OTHER),
      'Other',
    );
    expect(
      communityCategoryLabel(
        pb.CommunityCategory.COMMUNITY_CATEGORY_UNSPECIFIED,
      ),
      isNull,
    );
    expect(kCommunityCategoryChoices, hasLength(8));
  });

  void stubJoin(pb.CommunityRole role) => when(
    () => repo.joinCommunity(
      idempotencyKey: any(named: 'idempotencyKey'),
      communityId: any(named: 'communityId'),
    ),
  ).thenAnswer((_) async => _c(1)..viewerRole = role);

  test('asking to join a private community does not make it one of mine, and '
      'asks once', () async {
    stubPage(rows: [_c(1)]);
    stubJoin(pb.CommunityRole.COMMUNITY_ROLE_REQUESTED);
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();
    await cubit.join(cubit.state.directory.single);
    expect(cubit.state.mine, isEmpty);
    expect(
      cubit.state.directory.single.viewerRole,
      pb.CommunityRole.COMMUNITY_ROLE_REQUESTED,
    );

    await cubit.join(cubit.state.directory.single);
    verify(
      () => repo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: 'c1',
      ),
    ).called(1);
  });

  test('a refresh that fails keeps both lists', () async {
    when(
      () => repo.listMyCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => MyCommunities(communities: [_c(9)], canCreate: true),
    );
    stubPage(rows: [_c(1)], next: 't1');
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();

    when(
      () => repo.listMyCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenThrow(const NetworkException('offline'));
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: '',
        sort: null,
      ),
    ).thenThrow(const NetworkException('offline'));
    await cubit.load();
    expect(cubit.state.mine.single.communityId, 'c9');
    expect(cubit.state.mineStatus, CommunitiesLoad.ready);
    expect(cubit.state.canCreate, isTrue);
    expect(cubit.state.directory.single.communityId, 'c1');
    expect(cubit.state.directoryStatus, CommunitiesLoad.ready);
    expect(cubit.state.directoryHasMore, isTrue);
  });

  test('Show more with an expired token starts the list again', () async {
    stubPage(rows: [_c(1)], next: 'old');
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: 'old',
        sort: null,
      ),
    ).thenThrow(const ValidationException('expired', field: 'page_token'));
    stubPage(rows: [_c(2)]);
    expect(await cubit.loadMoreDirectory(), isNull);
    expect(cubit.state.directory.single.communityId, 'c2');
    expect(cubit.state.directoryLoadingMore, isFalse);
  });

  test('a refresh that fails while the next page loads leaves Show more '
      'working', () async {
    stubPage(rows: [_c(1)], next: 't1');
    final cubit = CommunitiesCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.load();

    final page = Completer<CommunitiesPage>();
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: 't1',
        sort: null,
      ),
    ).thenAnswer((_) => page.future);
    when(
      () => repo.listCommunities(
        pageSize: any(named: 'pageSize'),
        pageToken: '',
        sort: null,
      ),
    ).thenThrow(const NetworkException('offline'));
    final more = cubit.loadMoreDirectory();
    await cubit.load();
    page.complete(const CommunitiesPage(communities: [], nextPageToken: ''));
    await more;
    expect(cubit.state.directoryLoadingMore, isFalse);

    stubPage(token: 't1', rows: [_c(2)]);
    await cubit.loadMoreDirectory();
    expect(cubit.state.directory.map((c) => c.communityId), ['c1', 'c2']);
  });
}
