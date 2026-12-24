import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:dzeroth/features/profile/presentation/bloc/profile_state.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/mock_graph.dart';

class _MockIdentity extends Mock implements IdentityRepository {}

class _MockGraph extends MockGraph {}

class _MockBeacons extends Mock implements BeaconsRepository {}

/// The plans a person hosts, read after their profile.
void main() {
  final identityRepository = _MockIdentity();
  final graphRepository = _MockGraph();
  late _MockBeacons beacons;

  setUp(() {
    beacons = _MockBeacons();
    when(() => identityRepository.getProfile(handle: 'kaif'))
        .thenAnswer((_) async => identity.Profile(userId: 'u-kaif'));
    when(() => beacons.listHosted('u-kaif'))
        .thenAnswer((_) async => const HostedPlans(views: [], hosted: 14));
  });

  void blocks({required bool blocking}) =>
      when(() => graphRepository.profileRelationshipFor('u-kaif')).thenAnswer(
        (_) async => ProfileRelationship(
          relationship: graph.Relationship(
            userId: 'u-kaif',
            blocking: blocking,
          ),
          followedBy: false,
        ),
      );

  ProfileCubit cubitOf({bool plans = true}) {
    final cubit = ProfileCubit(
      identityRepository: identityRepository,
      graphRepository: graphRepository,
      beaconsRepository: plans ? beacons : null,
      handle: 'kaif',
      graphEnabled: true,
      ownUserId: 'me',
    );
    addTearDown(cubit.close);
    return cubit;
  }

  test('the count follows the profile, which never waits for it', () async {
    blocks(blocking: false);
    final cubit = cubitOf();
    final states = <ProfileState>[];
    cubit.stream.listen(states.add);
    await cubit.load();
    await pumpEventQueue();

    final ready = states.where((s) => s.status == ProfileStatus.ready);
    expect(ready.first.hosted, isNull);
    expect(cubit.state.hosted?.hosted, 14);
  });

  test('a failure leaves the profile as it is, with no notice', () async {
    blocks(blocking: false);
    when(() => beacons.listHosted('u-kaif'))
        .thenThrow(const NetworkException('offline'));
    final cubit = cubitOf();
    await cubit.load();
    await pumpEventQueue();

    expect(cubit.state.status, ProfileStatus.ready);
    expect(cubit.state.hosted, isNull);
    expect(cubit.state.notice, isNull);
  });

  test('a refresh keeps the last count until the new one', () async {
    blocks(blocking: false);
    final cubit = cubitOf();
    await cubit.load();
    await pumpEventQueue();
    final states = <ProfileState>[];
    cubit.stream.listen(states.add);
    when(() => beacons.listHosted('u-kaif'))
        .thenAnswer((_) async => const HostedPlans(views: [], hosted: 15));
    await cubit.refresh();
    await pumpEventQueue();

    expect(states.every((s) => s.hosted != null), isTrue);
    expect(cubit.state.hosted?.hosted, 15);
  });

  test('not asked for while blocking, nor with plans off', () async {
    blocks(blocking: true);
    await cubitOf().load();
    blocks(blocking: false);
    await cubitOf(plans: false).load();
    await pumpEventQueue();

    verifyNever(() => beacons.listHosted(any()));
  });
}
