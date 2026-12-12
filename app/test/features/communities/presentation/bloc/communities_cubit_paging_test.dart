import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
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
}
