import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/data/lists_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/features/lists/presentation/bloc/list_detail_cubit.dart';
import 'package:dzeroth/features/lists/presentation/bloc/list_detail_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockLists extends Mock implements ListsRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

graph.UserListItem _u(String id) => graph.UserListItem(
  user: common.AuthorSnapshot(userId: id, handle: 'h$id'),
);

void main() {
  late _MockLists lists;

  setUpAll(() => registerFallbackValue(HomeTabKind.list));

  ListDetailCubit make({int members = 4}) {
    lists = _MockLists();
    final tabs = _MockTabs();
    when(() => lists.header('77'))
        .thenReturn(pb.ListInfo(listId: '77', memberCount: members));
    when(() => lists.headerChanges).thenAnswer((_) => const Stream.empty());
    when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
    when(() => tabs.isPinned(any(), any())).thenReturn(false);
    when(() => tabs.isFull).thenReturn(false);
    when(() => tabs.writeUnavailable).thenReturn(false);
    return ListDetailCubit(listId: '77', lists: lists, tabs: tabs);
  }

  test('asks for one page of three and keeps them in order', () async {
    final cubit = make();
    addTearDown(cubit.close);
    when(() => lists.listMembers(listId: '77', pageSize: 3)).thenAnswer(
      (_) async => ListMembersPage(users: [_u('a'), _u('b'), _u('c')]),
    );

    await cubit.loadRecentMembers();

    expect(cubit.state.recentMembers.map((m) => m.user.userId), [
      'a',
      'b',
      'c',
    ]);
    verify(() => lists.listMembers(listId: '77', pageSize: 3)).called(1);
  });

  test('a failure is silent: no faces, nothing else moves', () async {
    final cubit = make();
    addTearDown(cubit.close);
    when(() => lists.listMembers(listId: '77', pageSize: 3))
        .thenThrow(const NetworkException('off'));

    await cubit.loadRecentMembers();

    expect(cubit.state.recentMembers, isEmpty);
    expect(cubit.state.status, ListDetailStatus.ready);
    expect(cubit.state.headerFailed, isFalse);
  });

  test('no call for a List with no members', () async {
    final cubit = make(members: 0);
    addTearDown(cubit.close);

    await cubit.loadRecentMembers();

    verifyNever(
      () => lists.listMembers(
        listId: any(named: 'listId'),
        pageSize: any(named: 'pageSize'),
      ),
    );
  });
}
