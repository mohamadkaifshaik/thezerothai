import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_state.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/mock_graph.dart';

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockGraphRepository extends MockGraph {}

/// Profile audit (Phase 4): offline saved copy, refresh over a ready profile,
/// the relationship banner, and the parallel load by id.
void main() {
  late MockIdentityRepository identityRepository;
  late MockGraphRepository graphRepository;

  const network = NetworkException('offline');
  final target = identity.Profile(
    userId: 'target-uid',
    handle: 'kaif',
    followersCount: Int64(3),
  );

  setUp(() {
    identityRepository = MockIdentityRepository();
    graphRepository = MockGraphRepository();
    when(() => graphRepository.cached(any())).thenReturn(null);
  });

  ProfileCubit byHandle({bool graphEnabled = false}) => ProfileCubit(
    identityRepository: identityRepository,
    graphRepository: graphRepository,
    handle: 'kaif',
    graphEnabled: graphEnabled,
    ownUserId: 'viewer-uid',
  );

  blocTest<ProfileCubit, ProfileState>(
    'offline, a profile seen before is shown from the cache, marked stale',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenThrow(network);
      when(() => identityRepository.cachedProfile(handle: 'kaif'))
          .thenAnswer((_) async => target);
      return byHandle();
    },
    act: (cubit) => cubit.load(),
    skip: 1,
    expect: () => [
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.profile, 'profile', target)
          .having((s) => s.stale, 'stale', true)
          .having((s) => s.notice, 'notice', ProfileNotice.showingSaved),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'offline with nothing saved is the error page',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenThrow(network);
      when(() => identityRepository.cachedProfile(handle: 'kaif'))
          .thenAnswer((_) async => null);
      return byHandle();
    },
    act: (cubit) => cubit.load(),
    skip: 1,
    expect: () => [
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.error)
          .having((s) => s.error, 'error', network),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'a server error never falls back to the cache',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenThrow(const UnknownApiException('boom'));
      return byHandle();
    },
    act: (cubit) => cubit.load(),
    skip: 1,
    verify: (_) => verifyNever(
      () => identityRepository.cachedProfile(handle: any(named: 'handle')),
    ),
    expect: () => [
      isA<ProfileState>().having(
        (s) => s.status,
        'status',
        ProfileStatus.error,
      ),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'refresh reloads over the ready profile without a skeleton',
    build: () {
      var calls = 0;
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => calls++ == 0
            ? target
            : identity.Profile(
                userId: 'target-uid',
                handle: 'kaif',
                followersCount: Int64(4),
              ),
      );
      return byHandle();
    },
    act: (cubit) async {
      await cubit.load();
      await cubit.refresh();
    },
    skip: 2,
    expect: () => [
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.refreshing, 'refreshing', true),
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.refreshing, 'refreshing', false)
          .having((s) => s.profile?.followersCount, 'followers', Int64(4))
          .having((s) => s.notice, 'notice', isNull),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'a failed refresh keeps the profile and shows the refresh banner',
    build: () {
      var calls = 0;
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenAnswer((_) async {
            if (calls++ == 0) return target;
            throw network;
          });
      return byHandle();
    },
    act: (cubit) async {
      await cubit.load();
      await cubit.refresh();
    },
    skip: 3,
    expect: () => [
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.profile, 'profile', target)
          .having((s) => s.refreshing, 'refreshing', false)
          .having((s) => s.notice, 'notice', ProfileNotice.refreshFailed)
          .having((s) => s.error, 'error', network),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'a relationship that fails with nothing known shows the actions banner',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenAnswer((_) async => target);
      when(() => graphRepository.profileRelationshipFor('target-uid'))
          .thenThrow(network);
      return byHandle(graphEnabled: true);
    },
    act: (cubit) => cubit.load(),
    skip: 1,
    expect: () => [
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.relationship, 'relationship', isNull)
          .having(
            (s) => s.notice,
            'notice',
            ProfileNotice.relationshipUnavailable,
          ),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'a relationship that fails with one cached keeps it and shows no banner',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenAnswer((_) async => target);
      when(() => graphRepository.profileRelationshipFor('target-uid'))
          .thenThrow(network);
      when(() => graphRepository.cached('target-uid'))
          .thenReturn(graph.Relationship(userId: 'target-uid'));
      return byHandle(graphEnabled: true);
    },
    act: (cubit) => cubit.load(),
    skip: 1,
    expect: () => [
      isA<ProfileState>()
          .having((s) => s.relationship?.userId, 'relationship', 'target-uid')
          .having((s) => s.notice, 'notice', isNull),
    ],
  );

  test('opened by id, the relationship is requested before the profile '
      'arrives', () async {
    final profile = Completer<identity.Profile>();
    when(() => identityRepository.getProfile(userId: 'target-uid'))
        .thenAnswer((_) => profile.future);
    when(() => graphRepository.profileRelationshipFor('target-uid')).thenAnswer(
      (_) async => ProfileRelationship(
        relationship: graph.Relationship(userId: 'target-uid'),
      ),
    );
    final cubit = ProfileCubit(
      identityRepository: identityRepository,
      graphRepository: graphRepository,
      userId: 'target-uid',
      graphEnabled: true,
      ownUserId: 'viewer-uid',
    );
    final loading = cubit.load();
    await Future<void>.delayed(Duration.zero);
    verify(() => graphRepository.profileRelationshipFor('target-uid'))
        .called(1);
    profile.complete(target);
    await loading;
    expect(cubit.state.status, ProfileStatus.ready);
    expect(cubit.state.relationship?.userId, 'target-uid');
    verifyNever(() => graphRepository.profileRelationshipFor('target-uid'));
    await cubit.close();
  });

  test('banner copy', () {
    expect(
      profileNoticeMessage(ProfileNotice.showingSaved, network),
      "You're offline. Showing saved profile.",
    );
    expect(
      profileNoticeMessage(ProfileNotice.relationshipUnavailable, network),
      "Couldn't load Follow and other actions for this profile.",
    );
  });
}
