import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart'
    show HandleCheckStatus;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements IdentityRepository {}

/// The photo of the first step: kept on the device until the profile exists,
/// then saved on it. It never holds the sign-up up.
void main() {
  late _MockRepo repo;

  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  final profile = identity.Profile(userId: 'uid-1', handle: 'kaif');

  setUp(() {
    repo = _MockRepo();
    when(() => repo.cachedOwnProfile(any())).thenAnswer((_) async => null);
    when(
      () => repo.createProfile(
        handle: any(named: 'handle'),
        displayName: any(named: 'displayName'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => profile);
  });

  final photo = ProcessedImage(
    fullBytes: Uint8List(1),
    thumbBytes: Uint8List(1),
    width: 1,
    height: 1,
    fullMd5: '',
    thumbMd5: '',
    blurhash: '',
  );
  late List<ProcessedImage> saved;
  final withPhoto = profile.deepCopy()..avatarUrl = 'https://x.test/a.jpg';
  final messages = <String>[];

  OnboardingBloc build([Future<identity.Profile> Function()? save]) {
    saved = [];
    messages.clear();
    final bloc = OnboardingBloc(
      identityRepository: repo,
      savePhoto: (photo) async {
        saved.add(photo);
        return save == null ? withPhoto : await save();
      },
    );
    bloc.stream.listen((s) {
      if (s.error case final error?) messages.add(error.message);
    });
    return bloc;
  }

  void getMeWith(List<String> features) => when(() => repo.getMe()).thenAnswer(
    (_) async =>
        identity.GetMeResponse(profile: profile, enabledFeatures: features),
  );

  final seed = OnboardingState(
    handle: 'kaif',
    displayName: 'Kaif',
    handleCheckStatus: HandleCheckStatus.available,
    photo: photo,
  );
  void submit(OnboardingBloc b) => b.add(const OnboardingProfileSubmitted());

  blocTest<OnboardingBloc, OnboardingState>(
    'is saved once the profile is made, before the next step',
    setUp: () => getMeWith(['media', 'location']),
    build: build,
    seed: () => seed,
    act: submit,
    verify: (b) {
      expect(saved, [photo]);
      expect(b.state.status, OnboardingStatus.ready);
      expect(b.state.areaStepPending, isTrue);
      expect(b.state.profile?.avatarUrl, withPhoto.avatarUrl);
      expect(b.state.photo, isNull);
      expect(messages, isEmpty);
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'is saved too when only the answer to the create was lost',
    setUp: () {
      getMeWith(['media']);
      when(
        () => repo.createProfile(
          handle: any(named: 'handle'),
          displayName: any(named: 'displayName'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenThrow(const NetworkException('lost'));
    },
    build: build,
    seed: () => seed,
    act: submit,
    verify: (b) {
      expect(saved, [photo]);
      expect(b.state.profile?.avatarUrl, withPhoto.avatarUrl);
    },
  );

  blocTest<OnboardingBloc, OnboardingState>(
    'is saved by the Retry when GetMe failed after the create',
    setUp: () {
      var calls = 0;
      when(() => repo.getMe()).thenAnswer((_) async {
        if (calls++ < 2) throw const ProfileRequiredException('not yet');
        return identity.GetMeResponse(
          profile: profile,
          enabledFeatures: ['media'],
        );
      });
    },
    build: build,
    seed: () => seed,
    act: (b) async {
      b.add(const OnboardingUserAuthenticated(user));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      submit(b);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(saved, isEmpty);
      b.add(const OnboardingRefreshRequested());
      await Future<void>.delayed(const Duration(milliseconds: 20));
    },
    verify: (b) {
      expect(saved, [photo]);
      expect(b.state.status, OnboardingStatus.ready);
    },
  );

  for (final (why, features, save) in [
    ('with media off', ['location'], null),
    (
      'that did not upload',
      ['media', 'location'],
      () async => throw const NetworkException('offline'),
    ),
  ]) {
    blocTest<OnboardingBloc, OnboardingState>(
      '$why is said, and the sign-up goes on',
      setUp: () => getMeWith(features),
      build: () => build(save),
      seed: () => seed,
      act: submit,
      verify: (b) {
        expect(messages, [kPhotoNotSavedMessage]);
        expect(b.state.status, OnboardingStatus.ready);
        expect(b.state.areaStepPending, isTrue);
        expect(b.state.photo, isNull);
      },
    );
  }

  blocTest<OnboardingBloc, OnboardingState>(
    'without one nothing is uploaded and nothing is said',
    setUp: () => getMeWith(['media']),
    build: build,
    seed: () => seed.copyWith(photo: null),
    act: submit,
    verify: (b) {
      expect(saved, isEmpty);
      expect(messages, isEmpty);
    },
  );
}
