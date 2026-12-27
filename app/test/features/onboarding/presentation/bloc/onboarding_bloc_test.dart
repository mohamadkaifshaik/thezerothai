import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart'
    show HandleCheckStatus;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockIdentityRepository extends Mock implements IdentityRepository {}

void main() {
  late MockIdentityRepository identityRepository;
  late Completer<identity.GetMeResponse> getMeGate;
  late Completer<identity.Profile> submitGate;
  late Completer<identity.CheckHandleAvailabilityResponse> handleGate;

  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  setUp(() {
    identityRepository = MockIdentityRepository();
    when(() => identityRepository.cachedOwnProfile(any()))
        .thenAnswer((_) async => null);
    when(() => identityRepository.suggestHandles(any()))
        .thenAnswer((_) async => const []);
  });

  test('m8: uidOf names the user a state was EMITTED for, even when a '
      'listener reads it after a later sign-out (the vault binds flag '
      'answers to it)', () async {
    when(() => identityRepository.getMe()).thenAnswer(
      (_) async => identity.GetMeResponse(
        profile: identity.Profile(userId: 'uid-1', handle: 'a'),
        enabledFeatures: ['e2ee_dm'],
      ),
    );
    final bloc = OnboardingBloc(identityRepository: identityRepository);
    addTearDown(bloc.close);
    final seen = <OnboardingState>[];
    final sub = bloc.stream.listen(seen.add);
    addTearDown(sub.cancel);
    bloc.add(const OnboardingUserAuthenticated(user));
    await pumpEventQueue();
    final ready = seen.lastWhere((s) => s.status == OnboardingStatus.ready);
    bloc.add(const OnboardingUserSignedOut());
    await pumpEventQueue();
    // Read after the sign-out: still the user it was emitted for.
    expect(bloc.uidOf(ready), 'uid-1');
    expect(bloc.uidOf(seen.last), isNull, reason: 'the signed-out state');
    expect(bloc.uidOf(bloc.state), isNull);
  });

  group('OnboardingProfileUpdated (P2 edit profile / change handle)', () {
    blocTest<OnboardingBloc, OnboardingState>(
      "swaps in the caller's updated profile and ignores another user's",
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'old'),
        enabledFeatures: const {'profile_snapshot'},
      ),
      act: (bloc) {
        bloc.add(
          OnboardingProfileUpdated(
            identity.Profile(userId: 'me', handle: 'new', displayName: 'New'),
          ),
        );
        bloc.add(
          OnboardingProfileUpdated(
            identity.Profile(userId: 'someone-else', handle: 'x'),
          ),
        );
      },
      verify: (bloc) {
        expect(bloc.state.profile!.handle, 'new');
        expect(bloc.state.profile!.displayName, 'New');
        expect(bloc.state.enabledFeatures, {'profile_snapshot'});
      },
    );
  });

  group('unread conversations (W7-19)', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'GetMe seeds the unread conversation count apart from notifications',
      build: () {
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'a'),
            unreadNotificationCount: Int64(4),
            unreadConversationCount: Int64(100),
          ),
        );
        return OnboardingBloc(identityRepository: identityRepository);
      },
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        expect(bloc.state.unreadConversationCount, 100);
        expect(bloc.state.unreadNotificationCount, 4);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'an absent field is 0 (messaging off for the caller)',
      build: () {
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'a'),
          ),
        );
        return OnboardingBloc(identityRepository: identityRepository);
      },
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) => expect(bloc.state.unreadConversationCount, 0),
    );
  });

  group('pending follow requests (W3-34)', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'GetMe seeds the count and an answer lowers it, never below 0',
      build: () {
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'a'),
            pendingFollowRequestCount: Int64(1),
          ),
        );
        return OnboardingBloc(identityRepository: identityRepository);
      },
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.pendingFollowRequestCount, 1);
        bloc.add(const OnboardingFollowRequestAnswered());
        bloc.add(const OnboardingFollowRequestAnswered());
      },
      verify: (bloc) {
        expect(bloc.state.pendingFollowRequestCount, 0);
        // No extra GetMe for the answers.
        verify(() => identityRepository.getMe()).called(1);
      },
    );
  });

  group('OnboardingProfileUpdated without a profile', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'is ignored after sign-out (no profile in state)',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(),
      act: (bloc) => bloc.add(
        OnboardingProfileUpdated(
          identity.Profile(userId: 'me', handle: 'late', displayName: 'Late'),
        ),
      ),
      expect: () => <OnboardingState>[],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'is ignored when an edit response lands after sign-out',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'me', handle: 'kaif'),
      ),
      act: (bloc) async {
        bloc.add(const OnboardingUserSignedOut());
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          OnboardingProfileUpdated(
            identity.Profile(userId: 'me', handle: 'late'),
          ),
        );
      },
      verify: (bloc) {
        expect(bloc.state.profile, isNull);
        expect(bloc.state.status, OnboardingStatus.unknown);
      },
    );
  });

  group('account restriction (ADR-0016)', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'ACCOUNT_RESTRICTED from GetMe marks the account restricted',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const AccountRestrictedException('suspended'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      verify: (bloc) {
        expect(bloc.state.accountRestricted, isTrue);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a later successful GetMe clears the restriction',
      setUp: () {
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'kaif'),
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(accountRestricted: true),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      verify: (bloc) {
        expect(bloc.state.accountRestricted, isFalse);
        expect(bloc.state.status, OnboardingStatus.ready);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'sign-out clears the restriction for the next user',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(accountRestricted: true),
      act: (bloc) => bloc.add(const OnboardingUserSignedOut()),
      verify: (bloc) => expect(bloc.state.accountRestricted, isFalse),
    );
  });

  group('handle check failures share one policy', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'a generic probe error is unknown with friendly text (never e.message) '
      'and keeps submit possible',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability('kaif'))
            .thenThrow(const UnknownApiException('raw server text'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('kaif')),
      wait: const Duration(milliseconds: 350),
      verify: (bloc) {
        expect(bloc.state.handleCheckStatus, HandleCheckStatus.unknown);
        expect(bloc.state.handleCheckMessage, isNot(contains('raw server')));
      },
    );
  });

  test(
    'a late GetMe cannot overwrite the next session of the same user',
    () async {
      final old = Completer<identity.GetMeResponse>();
      when(() => identityRepository.getMe()).thenAnswer((_) => old.future);
      final bloc = OnboardingBloc(identityRepository: identityRepository);
      addTearDown(bloc.close);
      bloc.add(const OnboardingUserAuthenticated(user));
      await pumpEventQueue();
      verify(() => identityRepository.getMe()).called(1);
      final first = bloc.state;
      when(() => identityRepository.getMe()).thenAnswer(
        (_) async => identity.GetMeResponse(
          profile: identity.Profile(handle: 'newuser'),
          enabledFeatures: ['messaging'],
        ),
      );
      bloc
        ..add(const OnboardingUserSignedOut())
        ..add(const OnboardingUserAuthenticated(user));
      await pumpEventQueue();
      final current = bloc.state;
      expect(current.profile?.handle, 'newuser');
      old.complete(
        identity.GetMeResponse(
          profile: identity.Profile(handle: 'olduser'),
          enabledFeatures: ['graph'],
        ),
      );
      await pumpEventQueue();
      expect(bloc.state, same(current));
      expect(bloc.flagsGeneration, 1);
      expect(bloc.uidOf(first), isNull);
      expect(bloc.uidOf(current), user.uid);
    },
  );

  test('a pending refresh cannot block a refresh in a new session', () async {
    final old = Completer<identity.GetMeResponse>();
    var calls = 0;
    when(() => identityRepository.getMe()).thenAnswer((_) async {
      calls++;
      if (calls == 2) return old.future;
      return identity.GetMeResponse(
        profile: identity.Profile(handle: 'user$calls'),
      );
    });
    final bloc = OnboardingBloc(identityRepository: identityRepository);
    addTearDown(bloc.close);
    bloc.add(const OnboardingUserAuthenticated(user));
    await pumpEventQueue();
    bloc.add(const OnboardingRefreshRequested());
    await pumpEventQueue();
    expect(calls, 2);
    bloc
      ..add(const OnboardingUserSignedOut())
      ..add(const OnboardingUserAuthenticated(user));
    await pumpEventQueue();
    bloc.add(const OnboardingRefreshRequested());
    await pumpEventQueue();
    old.complete(
      identity.GetMeResponse(profile: identity.Profile(handle: 'olduser')),
    );
    await pumpEventQueue();
    expect(bloc.state.profile?.handle, 'user4');
    expect(bloc.flagsGeneration, 3);
  });

  test('a debounced handle edit expires with its session', () async {
    when(() => identityRepository.getMe())
        .thenThrow(const ProfileRequiredException('create a profile'));
    final bloc = OnboardingBloc(identityRepository: identityRepository);
    addTearDown(bloc.close);
    bloc.add(const OnboardingUserAuthenticated(user));
    await pumpEventQueue();
    bloc.add(const OnboardingHandleChanged('kaif'));
    await pumpEventQueue();
    bloc
      ..add(const OnboardingUserSignedOut())
      ..add(const OnboardingUserAuthenticated(user));
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(bloc.state.handle, isEmpty);
    verifyNever(() => identityRepository.checkHandleAvailability('kaif'));
  });

  group('OnboardingBloc sign-out races', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'a refresh requested after sign-out sends no GetMe and emits nothing',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(const OnboardingUserSignedOut());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(const OnboardingRefreshRequested());
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      verify: (bloc) {
        expect(bloc.state, const OnboardingState());
        verify(() => identityRepository.getMe()).called(1);
      },
    );

    group('the bio of the first step', () {
      final created = identity.Profile(userId: 'uid-1', handle: 'kaif');
      Future<identity.Profile> saveBio() => identityRepository.updateProfile(
        idempotencyKey: any(named: 'idempotencyKey'),
        bio: any(named: 'bio'),
      );
      Future<void> submit(OnboardingBloc bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc
          ..add(const OnboardingBioChanged(' Sketching. '))
          ..add(const OnboardingProfileSubmitted());
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      setUp(() {
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
        when(
          () => identityRepository.createProfile(
            handle: any(named: 'handle'),
            displayName: any(named: 'displayName'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer((_) async => created);
      });

      const seed = OnboardingState(
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
      );

      blocTest<OnboardingBloc, OnboardingState>(
        'is saved right after the profile is made',
        setUp: () => when(saveBio).thenAnswer((_) async => created),
        build: () => OnboardingBloc(identityRepository: identityRepository),
        seed: () => seed,
        act: submit,
        verify: (_) => verify(
          () => identityRepository.updateProfile(
            idempotencyKey: any(named: 'idempotencyKey'),
            bio: 'Sketching.',
          ),
        ).called(1),
      );

      blocTest<OnboardingBloc, OnboardingState>(
        'is saved too when only the answer to the create was lost',
        setUp: () {
          var asked = 0;
          when(() => identityRepository.getMe()).thenAnswer((_) async {
            if (asked++ == 0) {
              throw const ProfileRequiredException('create a profile');
            }
            return identity.GetMeResponse(profile: created);
          });
          when(
            () => identityRepository.createProfile(
              handle: any(named: 'handle'),
              displayName: any(named: 'displayName'),
              idempotencyKey: any(named: 'idempotencyKey'),
            ),
          ).thenThrow(const NetworkException('lost'));
          when(saveBio)
              .thenAnswer((_) async => created.deepCopy()..bio = 'Sketching.');
        },
        build: () => OnboardingBloc(identityRepository: identityRepository),
        seed: () => seed,
        act: submit,
        verify: (bloc) {
          verify(
            () => identityRepository.updateProfile(
              idempotencyKey: any(named: 'idempotencyKey'),
              bio: 'Sketching.',
            ),
          ).called(1);
          expect(bloc.state.profile?.bio, 'Sketching.');
        },
      );

      final messages = <String>[];
      blocTest<OnboardingBloc, OnboardingState>(
        'that did not make it is said, and the profile stands',
        setUp: () {
          messages.clear();
          when(saveBio).thenThrow(const NetworkException('offline'));
        },
        build: () => OnboardingBloc(identityRepository: identityRepository),
        seed: () => seed,
        act: (bloc) async {
          final sub = bloc.stream.listen((s) {
            if (s.error case final error?) messages.add(error.message);
          });
          await submit(bloc);
          await sub.cancel();
        },
        verify: (_) {
          expect(messages, contains(kBioNotSavedMessage));
          verify(
            () => identityRepository.createProfile(
              handle: any(named: 'handle'),
              displayName: any(named: 'displayName'),
              idempotencyKey: any(named: 'idempotencyKey'),
            ),
          ).called(1);
        },
      );
    });

    blocTest<OnboardingBloc, OnboardingState>(
      'a CreateProfile completing after sign-out never emits the old profile',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
        submitGate = Completer<identity.Profile>();
        when(
          () => identityRepository.createProfile(
            handle: any(named: 'handle'),
            displayName: any(named: 'displayName'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer((_) => submitGate.future);
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
      ),
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(const OnboardingProfileSubmitted());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(const OnboardingUserSignedOut());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        submitGate.complete(identity.Profile(userId: 'uid-1', handle: 'old'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      verify: (bloc) {
        expect(bloc.state, const OnboardingState());
        expect(bloc.state.profile, isNull);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      // Regression guard: the state reset by sign-out already differs from
      // the pending check's handle, so this does not isolate the uid check.
      'a handle check completing after sign-out leaves the signed-out state '
      'untouched',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
        handleGate = Completer<identity.CheckHandleAvailabilityResponse>();
        when(() => identityRepository.checkHandleAvailability('kaif'))
            .thenAnswer((_) => handleGate.future);
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(const OnboardingHandleChanged('kaif'));
        await Future<void>.delayed(const Duration(milliseconds: 400));
        bloc.add(const OnboardingUserSignedOut());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        handleGate.complete(
          identity.CheckHandleAvailabilityResponse(available: true),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      verify: (bloc) => expect(bloc.state, const OnboardingState()),
    );
  });

  group('OnboardingBloc', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'a GetMe completing after sign-out never emits the old profile',
      setUp: () {
        final gate = Completer<identity.GetMeResponse>();
        getMeGate = gate;
        when(() => identityRepository.getMe()).thenAnswer((_) => gate.future);
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        bloc.add(const OnboardingUserSignedOut());
        await Future<void>.delayed(Duration.zero);
        getMeGate.complete(
          identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'old'),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        const OnboardingState(),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'goes to profileRequired when GetMe throws ProfileRequiredException',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        const OnboardingState(status: OnboardingStatus.profileRequired),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'goes to ready with the profile on success',
      setUp: () {
        final profile = identity.Profile(userId: 'uid-1', handle: 'kaif');
        when(() => identityRepository.getMe())
            .thenAnswer((_) async => identity.GetMeResponse(profile: profile));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.profile?.handle, 'profile.handle', 'kaif'),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'populates enabledFeatures from GetMe.enabled_features (ADR-0008 D6), '
      'at 0 extra reads',
      setUp: () {
        final profile = identity.Profile(userId: 'uid-1', handle: 'kaif');
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: profile,
            enabledFeatures: ['graph'],
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.enabledFeatures, 'enabledFeatures', {'graph'}),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'holds GetMe.features_needing_update beside enabledFeatures, empty when '
      'the server sends none (floors at 0)',
      setUp: () {
        final profile = identity.Profile(userId: 'uid-1', handle: 'kaif');
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: profile,
            enabledFeatures: ['graph'],
            featuresNeedingUpdate: ['messaging'],
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        isA<OnboardingState>()
            .having((s) => s.enabledFeatures, 'enabledFeatures', {'graph'})
            .having((s) => s.featuresNeedingUpdate, 'needing update', {
              'messaging',
            }),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'features_needing_update is empty when GetMe sends none',
      setUp: () {
        final profile = identity.Profile(userId: 'uid-1', handle: 'kaif');
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: profile,
            enabledFeatures: ['messaging'],
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        isA<OnboardingState>().having(
          (s) => s.featuresNeedingUpdate,
          'needing update',
          isEmpty,
        ),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'renders the cached profile instantly, then reconciles with GetMe',
      setUp: () {
        final cachedProfile = CachedProfile(
          userId: 'uid-1',
          handle: 'kaif',
          displayName: 'Kaif (cached)',
          bio: '',
          avatarUrl: '',
          avatarThumbUrl: '',
          isPrivate: false,
          verified: false,
          subscriptionVerified: false,
          followersCount: 0,
          followingCount: 0,
          postsCount: 0,
          cachedAt: DateTime(2024),
        );
        when(() => identityRepository.cachedOwnProfile('uid-1'))
            .thenAnswer((_) async => cachedProfile);
        when(() => identityRepository.profileFromCache(cachedProfile))
            .thenReturn(
              identity.Profile(
                userId: 'uid-1',
                handle: 'kaif',
                displayName: 'Kaif (cached)',
              ),
            );
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(
              userId: 'uid-1',
              handle: 'kaif',
              displayName: 'Kaif (fresh)',
            ),
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having(
              (s) => s.profile?.displayName,
              'profile.displayName',
              'Kaif (cached)',
            )
            .having((s) => s.flagsPending, 'flagsPending', isTrue),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having(
              (s) => s.profile?.displayName,
              'profile.displayName',
              'Kaif (fresh)',
            )
            .having((s) => s.flagsPending, 'flagsPending', isFalse),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'resets on sign-out',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(status: OnboardingStatus.ready),
      act: (bloc) => bloc.add(const OnboardingUserSignedOut()),
      expect: () => [const OnboardingState()],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'handle availability check marks an available handle',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability('kaif'))
            .thenAnswer(
              (_) async =>
                  identity.CheckHandleAvailabilityResponse(available: true),
            );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('kaif')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        const OnboardingState(
          handle: 'kaif',
          handleCheckStatus: HandleCheckStatus.checking,
        ),
        const OnboardingState(
          handle: 'kaif',
          handleCheckStatus: HandleCheckStatus.available,
        ),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'rejects a too-short handle without calling the API',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('ab')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        const OnboardingState(
          handle: 'ab',
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage:
              '3-15 characters: lowercase letters, numbers, underscore.',
        ),
      ],
      verify: (_) {
        verifyNever(() => identityRepository.checkHandleAvailability(any()));
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'rejects a handle longer than the server allows (15 chars) without '
      'calling the API',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) =>
          bloc.add(const OnboardingHandleChanged('abcdefghijklmnop')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        OnboardingState(
          handle: 'abcdefghijklmnop',
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage:
              '3-15 characters: lowercase letters, numbers, underscore.',
        ),
      ],
      verify: (_) {
        verifyNever(() => identityRepository.checkHandleAvailability(any()));
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'rejects a reserved handle without calling the API',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('admin')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        const OnboardingState(
          handle: 'admin',
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage: 'That handle is reserved.',
        ),
      ],
      verify: (_) {
        verifyNever(() => identityRepository.checkHandleAvailability(any()));
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'maps a taken handle (server reason "") to friendly text, never the '
      'raw reason code',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability('kaif'))
            .thenAnswer(
              (_) async => identity.CheckHandleAvailabilityResponse(
                available: false,
                reason: '',
              ),
            );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('kaif')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        const OnboardingState(
          handle: 'kaif',
          handleCheckStatus: HandleCheckStatus.checking,
        ),
        const OnboardingState(
          handle: 'kaif',
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage: 'That handle is taken.',
        ),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'submits the profile once handle is available and display name is set',
      setUp: () {
        when(
          () => identityRepository.createProfile(
            handle: 'kaif',
            displayName: 'Kaif',
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => identity.Profile(userId: 'uid-1', handle: 'kaif'),
        );
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'kaif'),
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
      ),
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        const OnboardingState(
          handle: 'kaif',
          displayName: 'Kaif',
          handleCheckStatus: HandleCheckStatus.available,
          isSubmitting: true,
        ),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.isSubmitting, 'isSubmitting', false),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'goes to emailVerificationRequired when CreateProfile throws '
      'EmailNotVerifiedException, instead of a bare error',
      setUp: () {
        when(
          () => identityRepository.createProfile(
            handle: 'kaif',
            displayName: 'Kaif',
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenThrow(const EmailNotVerifiedException('verify your email'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
      ),
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        const OnboardingState(
          handle: 'kaif',
          displayName: 'Kaif',
          handleCheckStatus: HandleCheckStatus.available,
          isSubmitting: true,
        ),
        isA<OnboardingState>()
            .having(
              (s) => s.status,
              'status',
              OnboardingStatus.emailVerificationRequired,
            )
            .having((s) => s.isSubmitting, 'isSubmitting', false)
            .having((s) => s.error, 'error', isA<EmailNotVerifiedException>())
            // The handle/name the user typed must survive so they can retry
            // Continue after verifying without retyping anything.
            .having((s) => s.handle, 'handle', 'kaif')
            .having((s) => s.displayName, 'displayName', 'Kaif'),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'handle check EmailNotVerified shows the verify-email state, not '
      '"handle unavailable" (ADR-0010 D5 A2/A10)',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability('kaif'))
            .thenThrow(const EmailNotVerifiedException('verify your email'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('kaif')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        const OnboardingState(
          handle: 'kaif',
          handleCheckStatus: HandleCheckStatus.checking,
        ),
        isA<OnboardingState>()
            .having(
              (s) => s.status,
              'status',
              OnboardingStatus.emailVerificationRequired,
            )
            .having(
              (s) => s.handleCheckStatus,
              'handleCheckStatus',
              HandleCheckStatus.idle,
            )
            .having((s) => s.handleCheckMessage, 'message', isEmpty)
            .having((s) => s.error, 'error', isA<EmailNotVerifiedException>()),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'handle check RATE_LIMITED is "unknown" and still allows Submit (N1)',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability('kaif'))
            .thenThrow(
              const RateLimitedException(
                'slow',
                limitName: 'check_handle_daily',
                retryAfter: Duration(hours: 5),
              ),
            );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(displayName: 'Kaif'),
      act: (bloc) => bloc.add(const OnboardingHandleChanged('kaif')),
      wait: const Duration(milliseconds: 350),
      expect: () => [
        isA<OnboardingState>().having(
          (s) => s.handleCheckStatus,
          'status',
          HandleCheckStatus.checking,
        ),
        isA<OnboardingState>()
            .having(
              (s) => s.handleCheckStatus,
              'status',
              HandleCheckStatus.unknown,
            )
            .having((s) => s.canSubmit, 'canSubmit', isTrue)
            .having((s) => s.status, 'status', OnboardingStatus.unknown),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'CreateProfile after an unknown handle check still surfaces '
      'HandleTaken from the server',
      setUp: () {
        when(
          () => identityRepository.createProfile(
            handle: 'kaif',
            displayName: 'Kaif',
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenThrow(const HandleTakenException('That handle is taken.'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.unknown,
      ),
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        isA<OnboardingState>().having((s) => s.isSubmitting, 'sub', isTrue),
        isA<OnboardingState>()
            .having(
              (s) => s.handleCheckStatus,
              'status',
              HandleCheckStatus.unavailable,
            )
            .having((s) => s.canSubmit, 'canSubmit', isFalse),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'GetMe EmailNotVerified goes to emailVerificationRequired',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const EmailNotVerifiedException('verify'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        isA<OnboardingState>().having(
          (s) => s.status,
          'status',
          OnboardingStatus.emailVerificationRequired,
        ),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'OnboardingEmailVerificationDismissed returns to the create-profile '
      'form, keeping the typed handle/name',
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => const OnboardingState(
        status: OnboardingStatus.emailVerificationRequired,
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
        error: EmailNotVerifiedException('verify your email'),
      ),
      act: (bloc) => bloc.add(const OnboardingEmailVerificationDismissed()),
      expect: () => [
        const OnboardingState(
          status: OnboardingStatus.profileRequired,
          handle: 'kaif',
          displayName: 'Kaif',
          handleCheckStatus: HandleCheckStatus.available,
        ),
      ],
    );
  });
  group('after CreateProfile (A09)', () {
    const form = OnboardingState(
      status: OnboardingStatus.profileRequired,
      handle: 'kaif',
      displayName: 'Kaif',
      handleCheckStatus: HandleCheckStatus.available,
    );

    void stubCreate() {
      when(
        () => identityRepository.createProfile(
          handle: 'kaif',
          displayName: 'Kaif',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => identity.Profile(userId: 'uid-1', handle: 'kaif'),
      );
    }

    blocTest<OnboardingBloc, OnboardingState>(
      'reloads GetMe and goes ready once, with the real flags',
      setUp: () {
        stubCreate();
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(
              userId: 'uid-1',
              handle: 'kaif',
              displayName: 'Kaif',
            ),
            enabledFeatures: ['posts', 'graph'],
            unreadNotificationCount: Int64(2),
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        isA<OnboardingState>()
            .having((s) => s.isSubmitting, 'isSubmitting', isTrue)
            .having(
              (s) => s.status,
              'status',
              OnboardingStatus.profileRequired,
            ),
        // Never a ready state with empty flags in between.
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.isSubmitting, 'isSubmitting', isFalse)
            .having((s) => s.enabledFeatures, 'flags', {'posts', 'graph'})
            .having((s) => s.unreadNotificationCount, 'unread', 2)
            .having((s) => s.profile?.displayName, 'profile', 'Kaif'),
      ],
      verify: (_) => verify(() => identityRepository.getMe()).called(1),
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a failed GetMe goes to the recoverable error state, not ready',
      setUp: () {
        stubCreate();
        when(() => identityRepository.getMe())
            .thenThrow(const NetworkException('offline'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        isA<OnboardingState>().having((s) => s.isSubmitting, 'sub', isTrue),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.error)
            .having((s) => s.isSubmitting, 'isSubmitting', isFalse)
            .having((s) => s.error, 'error', isA<NetworkException>())
            .having((s) => s.enabledFeatures, 'flags', isEmpty),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a stale PROFILE_REQUIRED right after the create is an error (retry), '
      'never back to the form',
      setUp: () {
        stubCreate();
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        isA<OnboardingState>().having((s) => s.isSubmitting, 'sub', isTrue),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.error)
            .having((s) => s.isSubmitting, 'isSubmitting', isFalse),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'ACCOUNT_RESTRICTED from the GetMe marks the account restricted',
      setUp: () {
        stubCreate();
        when(() => identityRepository.getMe())
            .thenThrow(const AccountRestrictedException('restricted'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      verify: (bloc) {
        expect(bloc.state.accountRestricted, isTrue);
        expect(bloc.state.isSubmitting, isFalse);
      },
    );
  });

  group('GetMe failure with a cached profile (A10)', () {
    late CachedProfile cachedProfile;

    setUp(() {
      cachedProfile = CachedProfile(
        userId: 'uid-1',
        handle: 'kaif',
        displayName: 'Kaif (cached)',
        bio: '',
        avatarUrl: '',
        avatarThumbUrl: '',
        isPrivate: false,
        verified: false,
        subscriptionVerified: false,
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        cachedAt: DateTime(2024),
      );
      when(() => identityRepository.cachedOwnProfile('uid-1'))
          .thenAnswer((_) async => cachedProfile);
      when(() => identityRepository.profileFromCache(cachedProfile))
          .thenReturn(identity.Profile(userId: 'uid-1', handle: 'kaif'));
    });

    blocTest<OnboardingBloc, OnboardingState>(
      'a cold start offline stays ready with the cached profile and flags the '
      'failed refresh (no hard stop)',
      setUp: () {
        when(() => identityRepository.getMe())
            .thenThrow(const NetworkException('offline'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.refreshFailed, 'refreshFailed', isFalse),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.refreshFailed, 'refreshFailed', isTrue)
            .having((s) => s.profile?.handle, 'profile kept', 'kaif')
            .having((s) => s.enabledFeatures, 'flags', isEmpty),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'after flags were loaded a failed refresh keeps them and flags the '
      'failure; the next successful refresh clears it',
      setUp: () {
        var calls = 0;
        when(() => identityRepository.getMe()).thenAnswer((_) async {
          if (calls++ == 1) throw const NetworkException('offline');
          return identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'kaif'),
            enabledFeatures: ['posts'],
          );
        });
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) async {
        bloc.add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        bloc.add(const OnboardingRefreshRequested());
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.status, OnboardingStatus.ready);
        expect(bloc.state.enabledFeatures, {'posts'});
        expect(bloc.state.refreshFailed, isTrue);
        bloc.add(const OnboardingRefreshRequested());
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        verify(() => identityRepository.getMe()).called(3);
        expect(bloc.state.status, OnboardingStatus.ready);
        expect(bloc.state.refreshFailed, isFalse);
        expect(bloc.state.enabledFeatures, {'posts'});
      },
    );

    group('refresh in flight', () {
      identity.GetMeResponse ok() => identity.GetMeResponse(
        profile: identity.Profile(userId: 'uid-1', handle: 'kaif'),
        enabledFeatures: ['posts'],
      );

      test('a burst of refresh requests runs one GetMe, a later one runs '
          'again', () async {
        var calls = 0;
        late Completer<identity.GetMeResponse> gate;
        when(() => identityRepository.getMe()).thenAnswer((_) {
          if (calls++ == 0) return Future.value(ok());
          gate = Completer<identity.GetMeResponse>();
          return gate.future;
        });
        final bloc = OnboardingBloc(identityRepository: identityRepository);
        addTearDown(bloc.close);
        bloc.add(const OnboardingUserAuthenticated(user));
        await pumpEventQueue();
        expect(calls, 1);

        for (var i = 0; i < 5; i++) {
          bloc.add(const OnboardingRefreshRequested());
        }
        await pumpEventQueue();
        expect(calls, 2, reason: 'the burst collapses into one GetMe');

        gate.complete(ok());
        await pumpEventQueue();
        bloc.add(const OnboardingRefreshRequested());
        await pumpEventQueue();
        expect(calls, 3, reason: 'a request after it settled runs');
        gate.complete(ok());
        await pumpEventQueue();
      });

      test('the banner Retry is in flight until GetMe answers, then the '
          'failure stays flagged', () async {
        var calls = 0;
        late Completer<identity.GetMeResponse> gate;
        when(() => identityRepository.getMe()).thenAnswer((_) {
          if (calls++ == 0) return Future.error(const NetworkException('x'));
          gate = Completer<identity.GetMeResponse>();
          return gate.future;
        });
        final bloc = OnboardingBloc(identityRepository: identityRepository);
        addTearDown(bloc.close);
        bloc.add(const OnboardingUserAuthenticated(user));
        await pumpEventQueue();
        expect(bloc.state.refreshFailed, isTrue);
        expect(bloc.state.refreshing, isFalse);

        bloc.add(const OnboardingRefreshRequested());
        await pumpEventQueue();
        expect(bloc.state.refreshing, isTrue);
        expect(bloc.state.refreshFailed, isTrue);

        gate.completeError(const NetworkException('still offline'));
        await pumpEventQueue();
        expect(bloc.state.refreshing, isFalse);
        expect(bloc.state.refreshFailed, isTrue);

        bloc.add(const OnboardingRefreshRequested());
        await pumpEventQueue();
        expect(bloc.state.refreshing, isTrue);
        gate.complete(ok());
        await pumpEventQueue();
        expect(bloc.state.refreshing, isFalse);
        expect(bloc.state.refreshFailed, isFalse);
      });

      test("a direct switch to another uid drops the previous user's "
          'refreshFailed', () async {
        var calls = 0;
        late Completer<identity.GetMeResponse> gate;
        when(() => identityRepository.getMe()).thenAnswer((_) {
          if (calls++ == 0) return Future.error(const NetworkException('x'));
          gate = Completer<identity.GetMeResponse>();
          return gate.future;
        });
        final bloc = OnboardingBloc(identityRepository: identityRepository);
        addTearDown(bloc.close);
        bloc.add(const OnboardingUserAuthenticated(user));
        await pumpEventQueue();
        expect(bloc.state.refreshFailed, isTrue);

        bloc.add(
          const OnboardingUserAuthenticated(
            AppUser(
              uid: 'uid-2',
              email: 'b@example.com',
              emailVerified: true,
              isPasswordProvider: true,
            ),
          ),
        );
        await pumpEventQueue();
        // The second user's GetMe is still pending.
        expect(bloc.state.refreshFailed, isFalse);
        expect(bloc.state.refreshing, isFalse);
        gate.complete(ok());
        await pumpEventQueue();
      });
    });

    blocTest<OnboardingBloc, OnboardingState>(
      'without a cached profile a failed GetMe is the full-screen error',
      setUp: () {
        when(() => identityRepository.cachedOwnProfile('uid-1'))
            .thenAnswer((_) async => null);
        when(() => identityRepository.getMe())
            .thenThrow(const NetworkException('offline'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      act: (bloc) => bloc.add(const OnboardingUserAuthenticated(user)),
      expect: () => [
        const OnboardingState(status: OnboardingStatus.loading),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.error)
            .having((s) => s.refreshFailed, 'refreshFailed', isFalse),
      ],
    );
  });

  group('Retry after CreateProfile (A09/A10)', () {
    late CachedProfile cachedProfile;
    late bool created;

    const form = OnboardingState(
      status: OnboardingStatus.profileRequired,
      handle: 'kaif',
      displayName: 'Kaif',
      handleCheckStatus: HandleCheckStatus.available,
    );

    setUp(() {
      created = false;
      cachedProfile = CachedProfile(
        userId: 'uid-1',
        handle: 'kaif',
        displayName: 'Kaif',
        bio: '',
        avatarUrl: '',
        avatarThumbUrl: '',
        isPrivate: false,
        verified: false,
        subscriptionVerified: false,
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        cachedAt: DateTime(2024),
      );
      // CreateProfile writes the cache, so a Retry finds it.
      when(() => identityRepository.cachedOwnProfile('uid-1'))
          .thenAnswer((_) async => created ? cachedProfile : null);
      when(() => identityRepository.profileFromCache(cachedProfile))
          .thenReturn(identity.Profile(userId: 'uid-1', handle: 'kaif'));
      when(
        () => identityRepository.createProfile(
          handle: 'kaif',
          displayName: 'Kaif',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) async {
        created = true;
        return identity.Profile(userId: 'uid-1', handle: 'kaif');
      });
    });

    /// Signs in (no profile), submits the form, and lets the post-create
    /// GetMe fail: the bloc ends in the error state.
    Future<void> createThenFail(OnboardingBloc bloc) async {
      bloc.add(const OnboardingUserAuthenticated(user));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.status, OnboardingStatus.profileRequired);
      bloc
        ..add(const OnboardingDisplayNameChanged('Kaif'))
        ..add(const OnboardingProfileSubmitted());
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.status, OnboardingStatus.error);
    }

    void getMeAnswers(List<Object> answers) {
      var calls = 0;
      when(() => identityRepository.getMe()).thenAnswer((_) async {
        final answer = answers[calls++];
        if (answer is Exception) throw answer;
        return answer as identity.GetMeResponse;
      });
    }

    final readyResponse = identity.GetMeResponse(
      profile: identity.Profile(userId: 'uid-1', handle: 'kaif'),
      enabledFeatures: ['posts'],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a Retry answered PROFILE_REQUIRED stays the retryable error, never the '
      'create form',
      setUp: () => getMeAnswers([
        const ProfileRequiredException('create a profile'),
        const NetworkException('offline'),
        const ProfileRequiredException('create a profile'),
      ]),
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) async {
        await createThenFail(bloc);
        bloc.add(const OnboardingRefreshRequested());
      },
      skip: 4,
      expect: () => [
        isA<OnboardingState>().having(
          (s) => s.status,
          'status',
          OnboardingStatus.loading,
        ),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.error)
            .having((s) => s.error, 'error', isA<ProfileRequiredException>()),
      ],
      verify: (bloc) {
        expect(bloc.state.status, isNot(OnboardingStatus.profileRequired));
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a Retry that fails again never shows the cached profile as ready '
      'without flags',
      setUp: () => getMeAnswers([
        const ProfileRequiredException('create a profile'),
        const NetworkException('offline'),
        const NetworkException('offline'),
      ]),
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) async {
        await createThenFail(bloc);
        bloc.add(const OnboardingRefreshRequested());
      },
      skip: 4,
      expect: () => [
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.loading)
            .having((s) => s.profile?.handle, 'profile kept', 'kaif'),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.error)
            .having((s) => s.refreshFailed, 'refreshFailed', isFalse),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a Retry that succeeds goes loading, then ready with the flags',
      setUp: () => getMeAnswers([
        const ProfileRequiredException('create a profile'),
        const NetworkException('offline'),
        readyResponse,
      ]),
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) async {
        await createThenFail(bloc);
        bloc.add(const OnboardingRefreshRequested());
      },
      skip: 4,
      expect: () => [
        isA<OnboardingState>().having(
          (s) => s.status,
          'status',
          OnboardingStatus.loading,
        ),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.enabledFeatures, 'flags', {'posts'}),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a sign-out forgets the create: PROFILE_REQUIRED for the next session '
      'is the form again',
      setUp: () => getMeAnswers([
        const ProfileRequiredException('create a profile'),
        const NetworkException('offline'),
        const ProfileRequiredException('create a profile'),
      ]),
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) async {
        await createThenFail(bloc);
        created = false;
        bloc
          ..add(const OnboardingUserSignedOut())
          ..add(const OnboardingUserAuthenticated(user));
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        expect(bloc.state.status, OnboardingStatus.profileRequired);
      },
    );
  });

  group('submit follows the field, not the debounce (audit P1-2)', () {
    const form = OnboardingState(
      status: OnboardingStatus.profileRequired,
      handle: 'kaif',
      displayName: 'Kaif',
      handleCheckStatus: HandleCheckStatus.available,
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'Continue right after an edit never sends the previous handle; it '
      'sends the new one once its check answers',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability('kaifx'))
            .thenAnswer(
              (_) async =>
                  identity.CheckHandleAvailabilityResponse(available: true),
            );
        when(
          () => identityRepository.createProfile(
            handle: any(named: 'handle'),
            displayName: any(named: 'displayName'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (i) async => identity.Profile(
            userId: 'uid-1',
            handle: i.namedArguments[#handle] as String,
          ),
        );
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'kaifx'),
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) async {
        bloc
          ..add(const OnboardingHandleChanged('kaifx'))
          ..add(const OnboardingProfileSubmitted());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        // The field's text is the state's handle at once, and Continue is
        // off until that handle has an answer.
        expect(bloc.state.handle, 'kaifx');
        expect(bloc.state.handleCheckStatus, HandleCheckStatus.checking);
        expect(bloc.state.canSubmit, isFalse);
        expect(bloc.state.isSubmitting, isFalse);
        await Future<void>.delayed(const Duration(milliseconds: 350));
        expect(bloc.state.handleCheckStatus, HandleCheckStatus.available);
        bloc.add(const OnboardingProfileSubmitted());
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      verify: (bloc) {
        verifyNever(
          () => identityRepository.createProfile(
            handle: 'kaif',
            displayName: any(named: 'displayName'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        );
        verify(
          () => identityRepository.createProfile(
            handle: 'kaifx',
            displayName: 'Kaif',
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).called(1);
        expect(bloc.state.status, OnboardingStatus.ready);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a check that answers after the field moved on is dropped, and the '
      'stale one sends no request',
      setUp: () {
        when(() => identityRepository.checkHandleAvailability(any()))
            .thenAnswer(
              (_) async =>
                  identity.CheckHandleAvailabilityResponse(available: true),
            );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) async {
        bloc.add(const OnboardingHandleChanged('kaifa'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        bloc.add(const OnboardingHandleChanged('kaifab'));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      },
      verify: (bloc) {
        verifyNever(() => identityRepository.checkHandleAvailability('kaifa'));
        verify(() => identityRepository.checkHandleAvailability('kaifab'))
            .called(1);
        expect(bloc.state.handle, 'kaifab');
        expect(bloc.state.handleCheckStatus, HandleCheckStatus.available);
      },
    );
  });

  group('a create whose answer was lost (onboarding audit P2-1)', () {
    const form = OnboardingState(
      status: OnboardingStatus.profileRequired,
      handle: 'kaif',
      displayName: 'Kaif',
      handleCheckStatus: HandleCheckStatus.available,
    );

    void createFails() => when(
      () => identityRepository.createProfile(
        handle: 'kaif',
        displayName: 'Kaif',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenThrow(const NetworkException('offline'));

    blocTest<OnboardingBloc, OnboardingState>(
      'carries on as created when GetMe shows the profile, never back to '
      'the form',
      setUp: () {
        createFails();
        when(() => identityRepository.getMe()).thenAnswer(
          (_) async => identity.GetMeResponse(
            profile: identity.Profile(userId: 'uid-1', handle: 'kaif'),
          ),
        );
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        isA<OnboardingState>().having((s) => s.isSubmitting, 'sub', isTrue),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.ready)
            .having((s) => s.isSubmitting, 'isSubmitting', false)
            .having((s) => s.profile?.handle, 'handle', 'kaif')
            .having((s) => s.error, 'error', isNull),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'shows the create error on the form when GetMe says there is no profile',
      setUp: () {
        createFails();
        when(() => identityRepository.getMe())
            .thenThrow(const ProfileRequiredException('create a profile'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      expect: () => [
        isA<OnboardingState>().having((s) => s.isSubmitting, 'sub', isTrue),
        isA<OnboardingState>()
            .having((s) => s.status, 'status', OnboardingStatus.profileRequired)
            .having((s) => s.isSubmitting, 'isSubmitting', false)
            .having((s) => s.error, 'error', isA<NetworkException>()),
      ],
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a definite refusal never asks GetMe',
      setUp: () {
        when(
          () => identityRepository.createProfile(
            handle: 'kaif',
            displayName: 'Kaif',
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenThrow(const ValidationException('bad name'));
      },
      build: () => OnboardingBloc(identityRepository: identityRepository),
      seed: () => form,
      act: (bloc) => bloc.add(const OnboardingProfileSubmitted()),
      verify: (bloc) {
        verifyNever(() => identityRepository.getMe());
        expect(bloc.state.error, isA<ValidationException>());
        expect(bloc.state.isSubmitting, isFalse);
      },
    );
  });
}
