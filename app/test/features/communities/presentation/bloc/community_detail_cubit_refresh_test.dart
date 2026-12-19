import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_detail_cubit.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_detail_state.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

/// `load()` answers the failure of a refresh that kept the header (the About
/// tab's snackbar), and null for a first load (the error state shows it).
void main() {
  late _MockCommunities communities;
  late _MockTabs tabs;

  setUpAll(() => registerFallbackValue(HomeTabKind.community));

  setUp(() {
    communities = _MockCommunities();
    tabs = _MockTabs();
    when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
    when(() => tabs.isPinned(any(), any())).thenReturn(false);
    when(() => tabs.isFull).thenReturn(false);
    when(() => tabs.writeUnavailable).thenReturn(false);
  });

  CommunityDetailCubit build() => CommunityDetailCubit(
    communityId: '77',
    communities: communities,
    tabs: tabs,
  );

  for (final event in ['leave', 'demote', 'unavailable', 'late error']) {
    test('old detail cannot restore access after $event', () async {
      final updates = StreamController<pb.Community>.broadcast(sync: true);
      when(() => communities.changes).thenAnswer((_) => updates.stream);
      final cubit = build();
      addTearDown(updates.close);
      addTearDown(cubit.close);
      pb.Community community(pb.CommunityRole role) => pb.Community(
        communityId: '77',
        visibility: pb.CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE,
        viewerRole: role,
      );
      final old = pb.GetCommunityResponse(
        community: community(pb.CommunityRole.COMMUNITY_ROLE_MODERATOR),
        rules: [pb.CommunityRule()],
      );
      when(() => communities.getCommunity('77')).thenAnswer((_) async => old);
      await cubit.load();
      final pending = Completer<pb.GetCommunityResponse>();
      when(() => communities.getCommunity('77'))
          .thenAnswer((_) => pending.future);
      final read = cubit.load();
      final faces = Completer<CommunityMembersPage>();
      when(
        () => communities.listMembers(
          communityId: '77',
          pageSize: kCommunityFacepileMembers,
        ),
      ).thenAnswer((_) => faces.future);
      final preview = cubit.loadRecentMembers();
      if (event == 'leave') {
        when(
          () => communities.leaveCommunity(
            communityId: '77',
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => community(pb.CommunityRole.COMMUNITY_ROLE_UNSPECIFIED),
        );
        await cubit.leave();
      } else if (event == 'demote') {
        updates.add(community(pb.CommunityRole.COMMUNITY_ROLE_MEMBER));
      } else {
        cubit.markUnavailable();
      }
      pending.complete(old);
      await read;
      if (event == 'late error') {
        faces.completeError(const NetworkException('offline'));
      } else {
        faces.complete(CommunityMembersPage(members: [pb.CommunityMember()]));
      }
      await preview;
      expect(cubit.state.recentMembers, isEmpty);
      expect(
        cubit.state.community?.viewerRole,
        isNot(pb.CommunityRole.COMMUNITY_ROLE_MODERATOR),
      );
      if (event != 'demote') {
        expect(cubit.state.rules, isEmpty);
        expect(cubit.state.owner, isNull);
      }
      if (event == 'unavailable') {
        expect(cubit.state.status, CommunityDetailStatus.unavailable);
      }
    });
  }

  test('a role change on refresh invalidates an older preview', () async {
    final cubit = build();
    addTearDown(cubit.close);
    var role = pb.CommunityRole.COMMUNITY_ROLE_MODERATOR;
    when(() => communities.getCommunity('77')).thenAnswer(
      (_) async => pb.GetCommunityResponse(
        community: pb.Community(communityId: '77', viewerRole: role),
      ),
    );
    await cubit.load();
    final faces = Completer<CommunityMembersPage>();
    when(
      () => communities.listMembers(
        communityId: '77',
        pageSize: kCommunityFacepileMembers,
      ),
    ).thenAnswer((_) => faces.future);
    final preview = cubit.loadRecentMembers();
    role = pb.CommunityRole.COMMUNITY_ROLE_MEMBER;
    await cubit.load();
    faces.complete(CommunityMembersPage(members: [pb.CommunityMember()]));
    await preview;
    expect(cubit.state.recentMembers, isEmpty);
  });

  test('a failed refresh keeps the header and returns the failure', () async {
    final cubit = build();
    addTearDown(cubit.close);
    when(() => communities.getCommunity('77')).thenAnswer(
      (_) async => pb.GetCommunityResponse(
        community: pb.Community(communityId: '77', name: 'Chess club'),
      ),
    );
    expect(await cubit.load(), isNull);
    when(() => communities.getCommunity('77'))
        .thenThrow(const NetworkException('offline'));

    final error = await cubit.load();

    expect(error, isA<NetworkException>());
    expect(cubit.state.status, CommunityDetailStatus.ready);
    expect(cubit.state.community?.name, 'Chess club');
  });

  test('a failed first load shows the error state and returns null', () async {
    final cubit = build();
    addTearDown(cubit.close);
    when(() => communities.getCommunity('77'))
        .thenThrow(const NetworkException('offline'));

    expect(await cubit.load(), isNull);
    expect(cubit.state.status, CommunityDetailStatus.error);
  });
}
