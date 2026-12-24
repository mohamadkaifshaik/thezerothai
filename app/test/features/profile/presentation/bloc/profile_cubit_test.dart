import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_state.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/mock_graph.dart';

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockGraphRepository extends MockGraph {}

void main() {
  late MockIdentityRepository identityRepository;
  late MockGraphRepository graphRepository;

  setUp(() {
    identityRepository = MockIdentityRepository();
    graphRepository = MockGraphRepository();
  });

  ProfileCubit buildCubit({required bool graphEnabled, String? ownUserId}) {
    return ProfileCubit(
      identityRepository: identityRepository,
      graphRepository: graphRepository,
      handle: 'kaif',
      graphEnabled: graphEnabled,
      ownUserId: ownUserId,
    );
  }

  for (final block in [true, false]) {
    test(
      'profile refresh preserves a confirmed ${block ? "block" : "follow"} and its count',
      () async {
        final changes = StreamController<RelationshipChange>.broadcast(
          sync: true,
        );
        when(() => graphRepository.relationshipChanges)
            .thenAnswer((_) => changes.stream);
        final slow = Completer<identity.Profile>();
        final original = identity.Profile(
          userId: 'u',
          followersCount: Int64(10),
        );
        var calls = 0;
        when(() => identityRepository.getProfile(userId: 'u'))
            .thenAnswer((_) async => ++calls == 1 ? original : slow.future);
        when(() => graphRepository.profileRelationshipFor('u')).thenAnswer(
          (_) async => ProfileRelationship(
            relationship: graph.Relationship(
              userId: 'u',
              followState: block
                  ? graph.FollowState.FOLLOW_STATE_FOLLOWING
                  : graph.FollowState.FOLLOW_STATE_NONE,
            ),
            followedBy: true,
          ),
        );
        final cubit = ProfileCubit(
          identityRepository: identityRepository,
          graphRepository: graphRepository,
          userId: 'u',
          graphEnabled: true,
          ownUserId: 'me',
        );
        addTearDown(changes.close);
        addTearDown(cubit.close);
        await cubit.load();
        final pending = cubit.refresh();
        await pumpEventQueue();
        final latest = graph.Relationship(
          userId: 'u',
          blocking: block,
          followState: block
              ? graph.FollowState.FOLLOW_STATE_NONE
              : graph.FollowState.FOLLOW_STATE_FOLLOWING,
        );
        changes.add(
          RelationshipChange(
            userId: 'u',
            relationship: latest,
            followDelta: block ? -1 : 1,
          ),
        );
        slow.complete(
          identity.Profile(
            userId: 'u',
            handle: 'updated',
            followersCount: Int64(block ? 10 : 11),
          ),
        );
        await pending;
        expect(cubit.state.relationship, latest);
        expect(cubit.state.followedBy, !block);
        expect(cubit.state.profile!.followersCount, Int64(block ? 9 : 11));
        expect(cubit.state.profile!.handle, 'updated');
        expect(cubit.state.refreshing, isFalse);
      },
    );
  }

  test(
    'own profile retains both deltas when the snapshot lands between follows',
    () async {
      final changes = StreamController<RelationshipChange>.broadcast(
        sync: true,
      );
      when(() => graphRepository.relationshipChanges)
          .thenAnswer((_) => changes.stream);
      final slow = Completer<identity.Profile>();
      var calls = 0;
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => ++calls == 1
            ? identity.Profile(userId: 'me', followingCount: Int64(8))
            : slow.future,
      );
      final cubit = buildCubit(graphEnabled: true, ownUserId: 'me');
      addTearDown(changes.close);
      addTearDown(cubit.close);
      await cubit.load();
      final pending = cubit.refresh();
      for (final delta in [1, -1]) {
        changes.add(
          RelationshipChange(
            userId: 'other',
            relationship: graph.Relationship(
              userId: 'other',
              followState: delta == 1
                  ? graph.FollowState.FOLLOW_STATE_FOLLOWING
                  : graph.FollowState.FOLLOW_STATE_NONE,
            ),
            followDelta: delta,
          ),
        );
      }
      slow.complete(identity.Profile(userId: 'me', followingCount: Int64(9)));
      await pending;
      expect(cubit.state.profile!.followingCount, Int64(8));
      expect(cubit.state.relationship, isNull);
    },
  );

  blocTest<ProfileCubit, ProfileState>(
    'a validation error for a malformed id or handle is shown as not found',
    build: () {
      when(() => identityRepository.getProfile(userId: 'bad'))
          .thenThrow(const ValidationException('bad id', field: 'user_id'));
      return ProfileCubit(
        identityRepository: identityRepository,
        graphRepository: graphRepository,
        userId: 'bad',
        graphEnabled: true,
        ownUserId: 'viewer-uid',
      );
    },
    act: (cubit) => cubit.load(),
    expect: () => [
      isA<ProfileState>().having(
        (s) => s.status,
        'status',
        ProfileStatus.loading,
      ),
      isA<ProfileState>().having(
        (s) => s.status,
        'status',
        ProfileStatus.notFound,
      ),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'opened by user id it loads GetProfile(user_id), not the handle',
    build: () {
      when(() => identityRepository.getProfile(userId: 'target-uid'))
          .thenAnswer(
            (_) async =>
                identity.Profile(userId: 'target-uid', handle: 'renamed'),
          );
      when(() => graphRepository.cached('target-uid')).thenReturn(null);
      when(() => graphRepository.profileRelationshipFor('target-uid'))
          .thenAnswer(
            (_) async => ProfileRelationship(
              relationship: graph.Relationship(userId: 'target-uid'),
            ),
          );
      return ProfileCubit(
        identityRepository: identityRepository,
        graphRepository: graphRepository,
        userId: 'target-uid',
        graphEnabled: true,
        ownUserId: 'viewer-uid',
      );
    },
    act: (cubit) => cubit.load(),
    verify: (_) {
      verify(() => identityRepository.getProfile(userId: 'target-uid'))
          .called(1);
      verifyNever(
        () => identityRepository.getProfile(handle: any(named: 'handle')),
      );
    },
    expect: () => [
      isA<ProfileState>().having(
        (s) => s.status,
        'status',
        ProfileStatus.loading,
      ),
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.profile?.handle, 'handle', 'renamed'),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'loads the profile and the relationship when the flag is on and it is '
    "not the viewer's own profile",
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => identity.Profile(userId: 'target-uid', handle: 'kaif'),
      );
      when(() => graphRepository.cached('target-uid')).thenReturn(null);
      when(() => graphRepository.profileRelationshipFor('target-uid'))
          .thenAnswer(
            (_) async => ProfileRelationship(
              relationship: graph.Relationship(
                userId: 'target-uid',
                followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
              ),
              followedBy: true,
            ),
          );
      return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
    },
    act: (cubit) => cubit.load(),
    expect: () => [
      isA<ProfileState>().having(
        (s) => s.status,
        'status',
        ProfileStatus.loading,
      ),
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.isOwnProfile, 'isOwnProfile', false)
          .having(
            (s) => s.relationship?.followState,
            'relationship.followState',
            graph.FollowState.FOLLOW_STATE_FOLLOWING,
          )
          .having((s) => s.followedBy, 'followedBy', true),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'never fetches a relationship for the own profile',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => identity.Profile(userId: 'viewer-uid', handle: 'kaif'),
      );
      return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
    },
    act: (cubit) => cubit.load(),
    expect: () => [
      isA<ProfileState>(),
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.isOwnProfile, 'isOwnProfile', true)
          .having((s) => s.relationship, 'relationship', isNull),
    ],
    verify: (_) {
      verifyNever(() => graphRepository.profileRelationshipFor(any()));
    },
  );

  blocTest<ProfileCubit, ProfileState>(
    'never fetches a relationship when the graph flag is off',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => identity.Profile(userId: 'target-uid', handle: 'kaif'),
      );
      when(() => graphRepository.cached('target-uid')).thenReturn(null);
      return buildCubit(graphEnabled: false, ownUserId: 'viewer-uid');
    },
    act: (cubit) => cubit.load(),
    expect: () => [
      isA<ProfileState>(),
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.relationship, 'relationship', isNull),
    ],
    verify: (_) {
      verifyNever(() => graphRepository.profileRelationshipFor(any()));
    },
  );

  blocTest<ProfileCubit, ProfileState>(
    'goes to notFound on NotFoundException (missing or blocked-by, '
    'byte-identical per ADR-0008 D9)',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif'))
          .thenThrow(const NotFoundException("doesn't matter which"));
      return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
    },
    act: (cubit) => cubit.load(),
    expect: () => [
      isA<ProfileState>().having(
        (s) => s.status,
        'status',
        ProfileStatus.loading,
      ),
      const ProfileState(status: ProfileStatus.notFound),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'shows the profile even if fetching the relationship fails',
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => identity.Profile(userId: 'target-uid', handle: 'kaif'),
      );
      when(() => graphRepository.cached('target-uid')).thenReturn(null);
      when(() => graphRepository.profileRelationshipFor('target-uid'))
          .thenThrow(const NetworkException('offline'));
      return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
    },
    act: (cubit) => cubit.load(),
    expect: () => [
      isA<ProfileState>(),
      isA<ProfileState>()
          .having((s) => s.status, 'status', ProfileStatus.ready)
          .having((s) => s.relationship, 'relationship', isNull),
    ],
  );

  blocTest<ProfileCubit, ProfileState>(
    'profileUpdated shows the edited profile without another GetProfile, and '
    "ignores someone else's",
    build: () {
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => identity.Profile(
          userId: 'viewer-uid',
          handle: 'kaif',
          displayName: 'Old',
        ),
      );
      return buildCubit(graphEnabled: false, ownUserId: 'viewer-uid');
    },
    act: (cubit) async {
      await cubit.load();
      cubit.profileUpdated(
        identity.Profile(
          userId: 'viewer-uid',
          handle: 'kaif',
          displayName: 'New',
          bio: 'new bio',
        ),
      );
      cubit.profileUpdated(
        identity.Profile(userId: 'someone-else', displayName: 'Nope'),
      );
    },
    verify: (cubit) {
      expect(cubit.state.status, ProfileStatus.ready);
      expect(cubit.state.profile!.displayName, 'New');
      expect(cubit.state.profile!.bio, 'new bio');
      expect(cubit.state.isOwnProfile, isTrue);
      verify(() => identityRepository.getProfile(handle: 'kaif')).called(1);
    },
  );

  blocTest<ProfileCubit, ProfileState>(
    'profileUpdated before the profile loaded does nothing',
    build: () => buildCubit(graphEnabled: false, ownUserId: 'viewer-uid'),
    act: (cubit) => cubit.profileUpdated(
      identity.Profile(userId: 'viewer-uid', handle: 'kaif'),
    ),
    expect: () => <ProfileState>[],
  );

  group('followedBy (GetProfileRelationship, ADR-0024 D7)', () {
    void stubProfile() {
      when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
        (_) async => identity.Profile(userId: 'target-uid', handle: 'kaif'),
      );
      when(() => graphRepository.cached('target-uid')).thenReturn(null);
    }

    blocTest<ProfileCubit, ProfileState>(
      'a user who does not follow the viewer back leaves followedBy false',
      build: () {
        stubProfile();
        when(() => graphRepository.profileRelationshipFor('target-uid'))
            .thenAnswer(
              (_) async => ProfileRelationship(
                relationship: graph.Relationship(userId: 'target-uid'),
                followedBy: false,
              ),
            );
        return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
      },
      act: (cubit) => cubit.load(),
      verify: (cubit) {
        expect(cubit.state.status, ProfileStatus.ready);
        expect(cubit.state.followedBy, isFalse);
        expect(cubit.state.relationship, isNotNull);
      },
    );

    blocTest<ProfileCubit, ProfileState>(
      'unknown followed_by (the RPC is not live yet) keeps the relationship, '
      'shows no "follows you" and raises no error',
      build: () {
        stubProfile();
        when(() => graphRepository.profileRelationshipFor('target-uid'))
            .thenAnswer(
              (_) async => ProfileRelationship(
                relationship: graph.Relationship(
                  userId: 'target-uid',
                  followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
                ),
              ),
            );
        return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
      },
      act: (cubit) => cubit.load(),
      verify: (cubit) {
        expect(cubit.state.status, ProfileStatus.ready);
        expect(cubit.state.error, isNull);
        expect(cubit.state.followedBy, isFalse);
        expect(
          cubit.state.relationship!.followState,
          graph.FollowState.FOLLOW_STATE_FOLLOWING,
        );
        verify(() => graphRepository.profileRelationshipFor('target-uid'))
            .called(1);
      },
    );

    blocTest<ProfileCubit, ProfileState>(
      'a failed call falls back to the session cache and no "follows you"',
      build: () {
        when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
          (_) async => identity.Profile(userId: 'target-uid', handle: 'kaif'),
        );
        when(() => graphRepository.cached('target-uid')).thenReturn(
          graph.Relationship(
            userId: 'target-uid',
            followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
          ),
        );
        when(() => graphRepository.profileRelationshipFor('target-uid'))
            .thenThrow(const NetworkException('offline'));
        return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
      },
      act: (cubit) => cubit.load(),
      verify: (cubit) {
        expect(cubit.state.status, ProfileStatus.ready);
        expect(cubit.state.followedBy, isFalse);
        expect(
          cubit.state.relationship!.followState,
          graph.FollowState.FOLLOW_STATE_FOLLOWING,
        );
      },
    );

    blocTest<ProfileCubit, ProfileState>(
      'blocking the user clears followedBy; follow, unfollow and mute keep it',
      build: () {
        stubProfile();
        when(() => graphRepository.profileRelationshipFor('target-uid'))
            .thenAnswer(
              (_) async => ProfileRelationship(
                relationship: graph.Relationship(userId: 'target-uid'),
                followedBy: true,
              ),
            );
        return buildCubit(graphEnabled: true, ownUserId: 'viewer-uid');
      },
      act: (cubit) async {
        await cubit.load();
        cubit.relationshipChanged(
          graph.Relationship(
            userId: 'target-uid',
            followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
          ),
        );
        expect(cubit.state.followedBy, isTrue);
        cubit.relationshipChanged(
          graph.Relationship(userId: 'target-uid', muting: true),
        );
        expect(cubit.state.followedBy, isTrue);
        cubit.relationshipChanged(
          graph.Relationship(userId: 'target-uid', blocking: true),
        );
      },
      verify: (cubit) {
        expect(cubit.state.followedBy, isFalse);
        expect(cubit.state.relationship!.blocking, isTrue);
      },
    );

    blocTest<ProfileCubit, ProfileState>(
      'graph flag off: no call and no "follows you"',
      build: () {
        stubProfile();
        return buildCubit(graphEnabled: false, ownUserId: 'viewer-uid');
      },
      act: (cubit) => cubit.load(),
      verify: (cubit) {
        expect(cubit.state.followedBy, isFalse);
        verifyNever(() => graphRepository.profileRelationshipFor(any()));
      },
    );
  });
}
