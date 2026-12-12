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
