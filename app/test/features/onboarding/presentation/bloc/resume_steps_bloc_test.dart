import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/data/onboarding_step_store.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart'
    show HandleCheckStatus;
import 'package:dzeroth/features/onboarding/domain/onboarding_steps.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements IdentityRepository {}

class _MemoryStore implements OnboardingStepStore {
  final Map<String, Set<OnboardingStep>> steps = {};

  @override
  Future<Set<OnboardingStep>> read(String uid) async => {...?steps[uid]};

  @override
  Future<void> write(String uid, Set<OnboardingStep> next) async {
    if (next.isEmpty) {
      steps.remove(uid);
    } else {
      steps[uid] = {...next};
    }
  }
}

/// The steps of a device whose disk is full.
class _FullDiskStore extends _MemoryStore {
  @override
  Future<void> write(String uid, Set<OnboardingStep> next) async =>
      throw StateError('the disk is full');
}

/// A sign-up the app was closed in picks up its optional steps (area, communities)
/// on the next start, as long as their flags are on.
void main() {
  late _MockRepo repo;
  late _MemoryStore store;

  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  final profile = identity.Profile(userId: 'uid-1', handle: 'kaif');

  void getMeWith(List<String> features) => when(() => repo.getMe()).thenAnswer(
    (_) async =>
        identity.GetMeResponse(profile: profile, enabledFeatures: features),
  );

  setUp(() {
    repo = _MockRepo();
    store = _MemoryStore();
    when(() => repo.cachedOwnProfile(any())).thenAnswer((_) async => null);
    when(
      () => repo.createProfile(
        handle: any(named: 'handle'),
        displayName: any(named: 'displayName'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => profile);
  });

  OnboardingBloc build() =>
      OnboardingBloc(identityRepository: repo, stepStore: store);

  blocTest<OnboardingBloc, OnboardingState>(
    'CreateProfile remembers both optional steps',
    setUp: () {
      var calls = 0;
      when(() => repo.getMe()).thenAnswer((_) async {
        if (calls++ == 0) throw const ProfileRequiredException('no profile');
        return identity.GetMeResponse(
          profile: profile,
          enabledFeatures: ['location', 'communities'],
        );
      });
    },
    build: build,
    seed: () => const OnboardingState(
      handle: 'kaif',
      displayName: 'Kaif',
      handleCheckStatus: HandleCheckStatus.available,
    ),
    act: (b) async {
      b.add(const OnboardingUserAuthenticated(user));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      b.add(const OnboardingProfileSubmitted());
      await Future<void>.delayed(const Duration(milliseconds: 20));
    },
    verify: (b) {
      expect(b.state.status, OnboardingStatus.ready);
      expect(b.state.communitiesStepPending, isTrue);
      // Else the router leaves it for the communities step.
      expect(b.state.areaStepPending, isTrue);
      expect(store.steps['uid-1'], {
        OnboardingStep.area,
        OnboardingStep.communities,
      });
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'a sign-up goes on when the steps cannot be remembered',
    setUp: () {
      store = _FullDiskStore();
      var calls = 0;
      when(() => repo.getMe()).thenAnswer((_) async {
        if (calls++ == 0) throw const ProfileRequiredException('no profile');
        return identity.GetMeResponse(
          profile: profile,
          enabledFeatures: ['location', 'communities'],
        );
      });
    },
    build: build,
    seed: () => const OnboardingState(
      handle: 'kaif',
      displayName: 'Kaif',
      handleCheckStatus: HandleCheckStatus.available,
    ),
    act: (b) async {
      b.add(const OnboardingUserAuthenticated(user));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      b.add(const OnboardingProfileSubmitted());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      b.add(const OnboardingCommunitiesStepFinished());
      await Future<void>.delayed(const Duration(milliseconds: 20));
    },
    verify: (b) {
      expect(b.state.status, OnboardingStatus.ready);
      expect(b.state.isSubmitting, isFalse);
      expect(b.state.communitiesStepPending, isFalse);
      expect(b.state.areaStepPending, isTrue);
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'a restart before either step shows both again',
    setUp: () {
      getMeWith(['location', 'communities']);
      store.steps['uid-1'] = {OnboardingStep.area, OnboardingStep.communities};
    },
    build: build,
    act: (b) => b.add(const OnboardingUserAuthenticated(user)),
    verify: (b) {
      expect(b.state.status, OnboardingStatus.ready);
      expect(b.state.communitiesStepPending, isTrue);
      expect(b.state.areaStepPending, isTrue);
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'a step whose flag is off is not shown and is forgotten',
    setUp: () {
      getMeWith(['location']);
      store.steps['uid-1'] = {OnboardingStep.area, OnboardingStep.communities};
    },
    build: build,
    act: (b) async {
      b.add(const OnboardingUserAuthenticated(user));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    },
    verify: (b) {
      expect(b.state.communitiesStepPending, isFalse);
      expect(b.state.areaStepPending, isTrue);
      expect(store.steps['uid-1'], {OnboardingStep.area});
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'finishing each step clears it and the device forgets it',
    setUp: () {
      getMeWith(['location', 'communities']);
      store.steps['uid-1'] = {OnboardingStep.area, OnboardingStep.communities};
    },
    build: build,
    act: (b) async {
      b.add(const OnboardingUserAuthenticated(user));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      b.add(const OnboardingCommunitiesStepFinished());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      b.add(const OnboardingAreaStepFinished());
      await Future<void>.delayed(const Duration(milliseconds: 20));
    },
    verify: (b) {
      expect(b.state.communitiesStepPending, isFalse);
      expect(b.state.areaStepPending, isFalse);
      expect(store.steps, isEmpty);
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'an account with nothing remembered starts as before',
    setUp: () => getMeWith(['location', 'communities']),
    build: build,
    act: (b) => b.add(const OnboardingUserAuthenticated(user)),
    verify: (b) {
      expect(b.state.communitiesStepPending, isFalse);
      expect(b.state.areaStepPending, isFalse);
    },
  );
}
