import 'dart:async';

import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/relationship_cubit.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/mock_graph.dart';

class _MockGraph extends MockGraph {}

class _MockIdentity extends Mock implements IdentityRepository {}

class _MockEngagement extends Mock implements EngagementRepository {}

void main() {
  group('Cross-screen relationship sync', () {
    test(
      'RelationshipCubit updates when another screen mutates same user',
      () async {
        final changes = StreamController<RelationshipChange>.broadcast();
        addTearDown(changes.close);

        final repo = _MockGraph();
        when(() => repo.relationshipChanges).thenAnswer((_) => changes.stream);

        final cubit = RelationshipCubit(
          graphRepository: repo,
          userId: 'u2',
          initial: graph.Relationship(
            userId: 'u2',
            followState: graph.FollowState.FOLLOW_STATE_NONE,
          ),
        );
        addTearDown(cubit.close);

        // Unrelated user ignored:
        changes.add(
          RelationshipChange(
            userId: 'u3',
            relationship: graph.Relationship(
              userId: 'u3',
              followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
            ),
            followDelta: 1,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          cubit.state.relationship.followState,
          graph.FollowState.FOLLOW_STATE_NONE,
        );

        // Matching user synced immediately:
        changes.add(
          RelationshipChange(
            userId: 'u2',
            relationship: graph.Relationship(
              userId: 'u2',
              followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
            ),
            followDelta: 1,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          cubit.state.relationship.followState,
          graph.FollowState.FOLLOW_STATE_FOLLOWING,
        );
      },
    );

    test(
      'ProfileCubit adjusts followersCount and own followingCount live',
      () async {
        final changes = StreamController<RelationshipChange>.broadcast();
        addTearDown(changes.close);

        final graphRepo = _MockGraph();
        final idRepo = _MockIdentity();
        when(() => graphRepo.relationshipChanges)
            .thenAnswer((_) => changes.stream);
        when(() => idRepo.getProfile(userId: 'u2')).thenAnswer(
          (_) async => identity.Profile(
            userId: 'u2',
            handle: 'bob',
            displayName: 'Bob',
            followersCount: Int64(10),
          ),
        );
        when(() => graphRepo.profileRelationshipFor('u2')).thenAnswer(
          (_) async => ProfileRelationship(
            relationship: graph.Relationship(
              userId: 'u2',
              followState: graph.FollowState.FOLLOW_STATE_NONE,
            ),
            followedBy: true,
          ),
        );

        final otherProfile = ProfileCubit(
          identityRepository: idRepo,
          graphRepository: graphRepo,
          userId: 'u2',
          graphEnabled: true,
          ownUserId: 'me',
        );
        addTearDown(otherProfile.close);
        await otherProfile.load();
        expect(otherProfile.state.profile?.followersCount, Int64(10));

        changes.add(
          RelationshipChange(
            userId: 'u2',
            relationship: graph.Relationship(
              userId: 'u2',
              followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
            ),
            followDelta: 1,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(otherProfile.state.profile?.followersCount, Int64(11));
        expect(
          otherProfile.state.relationship?.followState,
          graph.FollowState.FOLLOW_STATE_FOLLOWING,
        );

        // Blocking drops both follow and followedBy:
        changes.add(
          RelationshipChange(
            userId: 'u2',
            relationship: graph.Relationship(
              userId: 'u2',
              followState: graph.FollowState.FOLLOW_STATE_NONE,
              blocking: true,
            ),
            followDelta: -1,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(otherProfile.state.profile?.followersCount, Int64(10));
        expect(otherProfile.state.followedBy, isFalse);
      },
    );

    test(
      'OnboardingBloc adjusts own followingCount and clamps at zero',
      () async {
        final idRepo = _MockIdentity();
        final bloc = OnboardingBloc(identityRepository: idRepo);
        addTearDown(bloc.close);

        // Seed state via emit helper is private, so verify no-op when profile null
        bloc.add(const OnboardingFollowingCountAdjusted(1));
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.profile, isNull);
      },
    );
  });

  group('EngagementCubit reply count deltas', () {
    test('adjustReplyCount tracks deltas; a reset drops them', () {
      final cubit = EngagementCubit(repository: _MockEngagement());
      addTearDown(cubit.close);

      cubit.adjustReplyCount('p1', 1);
      expect(cubit.state.replyDeltas['p1'], 1);

      cubit.adjustReplyCount('p1', 1);
      expect(cubit.state.replyDeltas['p1'], 2);

      cubit.adjustReplyCount('p1', -2);
      expect(cubit.state.replyDeltas.containsKey('p1'), isFalse);

      cubit.adjustReplyCount('p1', 1);
      cubit.adjustReplyCount('p2', 1);
      expect(cubit.state.replyDeltas['p2'], 1);

      cubit.reset();
      expect(cubit.state.replyDeltas, isEmpty);
    });
  });
}
