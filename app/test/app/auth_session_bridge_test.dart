import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/fakes/fake_transport.dart';
import '../support/fakes/fake_vault_world.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockTimeline extends Mock implements TimelineRepository {}

/// L-4: the auth-to-session bridge `bootstrap` installs. The review's
/// scenarios: the process died mid sign-out, and the auth stream going from A
/// straight to B. In both, B must never read A's cache.
void main() {
  late AppDatabase database;
  late SessionCacheAccess access;
  late _MockOnboarding onboarding;
  late StreamController<AuthState> auth;
  late List<String> log;
  late int signedOutCalls;
  late StreamSubscription<AuthState> subscription;

  AppUser user(String uid) =>
      AppUser(uid: uid, emailVerified: true, isPasswordProvider: true);
  AuthState signedIn(String uid) =>
      AuthState(status: AuthStatus.authenticated, user: user(uid));
  const signedOut = AuthState(status: AuthStatus.unauthenticated);

  Future<void> seedProfile(String uid) => database.upsertProfile(
    ProfileCacheEntriesCompanion.insert(
      userId: uid,
      handle: 'h$uid',
      displayName: 'N',
      cachedAt: DateTime.now(),
    ),
    epoch: database.sessionEpoch.value,
  );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  void wire({
    AppUser? initialUser,
    String? restoredUid,
    Future<void> Function()? primeRelationships,
  }) {
    subscription = wireAuthSession(
      cacheAccess: access,
      restoredUid: restoredUid,
      primeRelationships: primeRelationships,
      authStates: auth.stream,
      onboardingBloc: onboarding,
      database: database,
      timelineRepository: _MockTimeline(),
      onSignedOut: () => signedOutCalls++,
      initialUser: initialUser,
      onUnexpectedError: (e, s) => log.add('error:$e'),
    );
  }

  setUpAll(() => registerFallbackValue(const OnboardingUserSignedOut()));

  setUp(() {
    access = SessionCacheAccess();
    database = AppDatabase.forTesting(NativeDatabase.memory());
    onboarding = _MockOnboarding();
    auth = StreamController<AuthState>();
    log = [];
    signedOutCalls = 0;
    // The cache as user A left it.
    when(() => onboarding.add(any())).thenAnswer((invocation) async {
      final event = invocation.positionalArguments.single as OnboardingEvent;
      if (event is OnboardingUserAuthenticated) {
        // What a cache read would see at the moment B is handed the session.
        final stamp = await database.readSetting(kCacheOwnerKey);
        final a = await database.profileByUserId('a');
        log.add('authenticated:${event.user.uid} stamp=$stamp a=${a != null}');
      } else {
        log.add(event.runtimeType.toString());
      }
    });
  });

  tearDown(() async {
    await subscription.cancel();
    await auth.close();
    await database.close();
  });

  group('restored relationship ownership', () {
    late GraphRepository repository;
    late int requests;

    setUp(() async {
      await database.claimCacheFor('a');
      await database.upsertFollowing(
        'shared',
        epoch: database.sessionEpoch.cacheValue,
      );
      requests = 0;
      repository = GraphRepository(
        database: database,
        apiClient: ApiClient.withTransport(
          FakeTransport((procedure, input) async {
            requests++;
            return graph.GetRelationshipsResponse(
              relationships: [
                graph.Relationship(
                  userId: 'shared',
                  followState: graph.FollowState.FOLLOW_STATE_NONE,
                ),
              ],
            );
          }),
        ),
      );
    });

    for (final path in ['a', 'b', 'signed-out then b', 'signed-out then a']) {
      test('restore A then $path', () async {
        var primes = 0;
        wire(
          restoredUid: 'a',
          primeRelationships: () async {
            primes++;
            await repository.primeFromDatabase();
          },
        );
        if (path.startsWith('signed-out')) auth.add(signedOut);
        final uid = path.endsWith('b') ? 'b' : 'a';
        auth.add(signedIn(uid));
        await settle();

        expect(access.allows(uid), isTrue);
        final warm = path == 'a';
        expect(primes, warm ? 1 : 0);
        final result = await repository.relationshipFor('shared');
        expect(
          result.followState,
          warm
              ? graph.FollowState.FOLLOW_STATE_FOLLOWING
              : graph.FollowState.FOLLOW_STATE_NONE,
        );
        expect(requests, warm ? 0 : 1);
      });
    }

    test(
      'B can claim while A is warming and A cannot resume onboarding',
      () async {
        final read = Completer<void>();
        final release = Completer<void>();
        wire(
          initialUser: user('a'),
          restoredUid: 'a',
          primeRelationships: () async {
            await repository.primeFromDatabase();
            read.complete();
            await release.future;
          },
        );
        await read.future;
        expect(access.allows('a'), isFalse);
        auth.add(signedIn('b'));
        await settle();
        expect(access.allows('b'), isTrue);
        release.complete();
        await settle();
        expect(access.allows('b'), isTrue);
        expect(log, [
          'OnboardingUserSignedOut',
          'authenticated:b stamp=b a=false',
        ]);
        expect(repository.cached('shared'), isNull);
        await repository.relationshipFor('shared');
        expect(requests, 1);
      },
    );

    test('failed optional warm-up leaves a usable cold cache', () async {
      wire(
        restoredUid: 'a',
        primeRelationships: () async => throw StateError('read failed'),
      );
      auth.add(signedIn('a'));
      await settle();
      expect(log.first, startsWith('error:'));
      expect(log.last, 'authenticated:a stamp=a a=false');
      expect(access.allows('a'), isTrue);
      await repository.relationshipFor('shared');
      expect(requests, 1);
    });
  });

  test('a read-only cache owned by A cannot release B to onboarding', () async {
    await database.claimCacheFor('a');
    await seedProfile('a');
    wire(initialUser: user('a'));
    await settle();
    log.clear();
    await database.customStatement('PRAGMA query_only = ON');
    auth.add(signedIn('b'));
    await settle();

    expect(await database.profileByUserId('a'), isNotNull);
    expect(log.where((entry) => entry.startsWith('authenticated:')), isEmpty);
    expect(access.allows('b'), isFalse);
    expect(log.where((entry) => entry.startsWith('error:')), hasLength(2));
    final retry = access.retry!;
    await database.customStatement('PRAGMA query_only = OFF');
    retry();
    retry();
    await settle();
    expect(access.retry, isNull);
    expect(access.allows('b'), isTrue);
    expect(log.where((entry) => entry.startsWith('authenticated:')), [
      'authenticated:b stamp=b a=false',
    ]);
  });

  test('verification cannot bypass a failed claim', () async {
    await database.claimCacheFor('a');
    await database.customStatement('PRAGMA query_only = ON');
    wire();
    auth.add(
      AuthState(status: AuthStatus.needsEmailVerification, user: user('b')),
    );
    await settle();
    auth.add(signedIn('b'));
    await settle();
    expect(log.where((entry) => entry.startsWith('authenticated:')), isEmpty);
    await database.customStatement('PRAGMA query_only = OFF');
    access.retry!();
    await settle();
    expect(log.last, 'authenticated:b stamp=b a=false');
    expect(access.allows('b'), isTrue);
  });

  test('an obsolete retry cannot reclaim the cache after a switch', () async {
    await database.claimCacheFor('a');
    await database.customStatement('PRAGMA query_only = ON');
    wire();
    auth.add(signedIn('b'));
    await settle();
    final retry = access.retry!;
    await database.customStatement('PRAGMA query_only = OFF');
    auth.add(signedIn('c'));
    await settle();
    retry();
    await settle();
    expect(await database.readSetting(kCacheOwnerKey), 'c');
    expect(log.where((entry) => entry.startsWith('authenticated:')), [
      'authenticated:c stamp=c a=false',
    ]);
  });

  test('A straight to B: signed out, A\'s cache gone and B stamped before B '
      'is authenticated', () async {
    await database.claimCacheFor('a');
    await seedProfile('a');
    wire(initialUser: user('a'));
    await settle();
    log.clear();

    auth.add(signedIn('b'));
    await settle();

    expect(log, ['OnboardingUserSignedOut', 'authenticated:b stamp=b a=false']);
    expect(signedOutCalls, 1);
    expect(await database.profileByUserId('a'), isNull);
  });

  test(
    'a delayed first claim cannot authenticate the second session of A',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      wire(
        initialUser: user('a'),
        restoredUid: 'a',
        primeRelationships: () {
          started.complete();
          return release.future;
        },
      );
      await started.future;
      auth
        ..add(signedOut)
        ..add(signedIn('a'));
      await settle();
      expect(access.allows('a'), isTrue);
      release.complete();
      await settle();
      expect(log, [
        'OnboardingUserSignedOut',
        'authenticated:a stamp=a a=false',
      ]);
    },
  );

  test('cancelling the bridge invalidates pending authentication', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    wire(
      initialUser: user('a'),
      restoredUid: 'a',
      primeRelationships: () {
        started.complete();
        return release.future;
      },
    );
    await started.future;
    await subscription.cancel();
    release.complete();
    await settle();
    expect(log, isEmpty);
    expect(access.allows('a'), isFalse);
  });

  test('sign-out then a quick sign-in as another user runs in order', () async {
    await database.claimCacheFor('a');
    await seedProfile('a');
    wire(initialUser: user('a'));
    await settle();
    log.clear();

    auth
      ..add(signedOut)
      ..add(signedIn('b'));
    await settle();

    expect(log, ['OnboardingUserSignedOut', 'authenticated:b stamp=b a=false']);
  });

  test('a stale cache of another owner is wiped when the first user arrives '
      '(the process died mid sign-out)', () async {
    await database.claimCacheFor('a');
    await seedProfile('a');
    wire();

    auth.add(signedIn('b'));
    await settle();

    expect(log, ['authenticated:b stamp=b a=false']);
  });

  test(
    'the same user again (profile reload) neither wipes nor re-dispatches',
    () async {
      await database.claimCacheFor('a');
      await seedProfile('a');
      wire(initialUser: user('a'));
      await settle();
      log.clear();

      auth.add(signedIn('a'));
      await settle();

      expect(log, isEmpty);
      expect(await database.profileByUserId('a'), isNotNull);
    },
  );

  test(
    'an unverified user claims the cache but is not authenticated yet',
    () async {
      wire();

      auth.add(
        AuthState(status: AuthStatus.needsEmailVerification, user: user('b')),
      );
      await settle();

      expect(log, isEmpty);
      expect(await database.readSetting(kCacheOwnerKey), 'b');
    },
  );

  test('verifying the email (same uid, needsEmailVerification to '
      'authenticated) authenticates exactly once', () async {
    wire();
    final unverified = AuthState(
      status: AuthStatus.needsEmailVerification,
      user: AppUser(uid: 'b', emailVerified: false, isPasswordProvider: true),
    );

    auth
      ..add(unverified)
      // The resend / check buttons re-emit the same status.
      ..add(unverified.copyWith(isSubmitting: true))
      ..add(unverified);
    await settle();
    expect(log, isEmpty);

    auth
      ..add(signedIn('b'))
      // A later re-emit (isSubmitting, a failure, a reload) is not a new
      // sign-in.
      ..add(signedIn('b').copyWith(isSubmitting: true))
      ..add(signedIn('b'));
    await settle();

    expect(log, ['authenticated:b stamp=b a=false']);
    expect(signedOutCalls, 0);
  });

  group('the encrypted vault follows the session end reason', () {
    late FakeVaultWorld world;
    late VaultSession vault;

    void wireVault({AppUser? initialUser, E2eeFlag flag = E2eeFlag.on}) {
      subscription = wireAuthSession(
        authStates: auth.stream,
        onboardingBloc: onboarding,
        database: database,
        timelineRepository: _MockTimeline(),
        onSignedOut: () => signedOutCalls++,
        initialUser: initialUser,
        onUnexpectedError: (e, s) => log.add('error:$e'),
        vaultSession: vault,
        readE2eeFlag: () => flag,
      );
    }

    setUp(() {
      world = FakeVaultWorld();
      vault = world.launch();
    });

    AuthState ended(SessionEnd reason) =>
        AuthState(status: AuthStatus.unauthenticated, lastSessionEnd: reason);

    for (final reason in SessionEnd.values) {
      final wipes = reason != SessionEnd.sessionLost;
      test('$reason: the cache is wiped as always; the vault is '
          '${wipes ? 'wiped with its key' : 'kept'}', () async {
        await database.claimCacheFor('a');
        await seedProfile('a');
        wireVault();
        auth.add(signedIn('a'));
        await settle();
        expect(vault.status.value, VaultStatus.ready);
        log.clear();

        auth.add(ended(reason));
        await settle();

        expect(log, ['OnboardingUserSignedOut']);
        expect(signedOutCalls, 1);
        expect(await database.profileByUserId('a'), isNull);
        expect(vault.status.value, VaultStatus.off);
        // Wiped: the rows are gone (the empty database may stay).
        expect(world.files['a']?.empty ?? true, wipes);
        expect(world.keys.containsKey('a'), !wipes);
      });
    }

    test('fix wave ruling 7: onSessionEnd gets the same end the vault gets '
        '(the reason at a sign-out; a lost session at a switch)', () async {
      final ends = <SessionEnd>[];
      subscription = wireAuthSession(
        authStates: auth.stream,
        onboardingBloc: onboarding,
        database: database,
        timelineRepository: _MockTimeline(),
        onSessionEnd: ends.add,
        onUnexpectedError: (e, s) => log.add('error:$e'),
        vaultSession: vault,
        readE2eeFlag: () => E2eeFlag.on,
      );
      auth.add(signedIn('a'));
      await settle();
      auth.add(ended(SessionEnd.userSignedOut));
      await settle();
      auth.add(signedIn('a'));
      await settle();
      auth.add(
        signedIn('b').copyWith(lastSessionEnd: SessionEnd.accountDeleted),
      );
      await settle();
      expect(ends, [SessionEnd.userSignedOut, SessionEnd.sessionLost]);
    });

    // Remover copy (controller ruling 2026-11-27, H1 option b): the state
    // the auth bloc emits after this device's own removal signed every
    // session out closes the vault and keeps it; the same uid signing back
    // in finds its keys again.
    //
    // Fix round 1, m4: a regression pin only. It feeds a hand-built state;
    // the proof that the auth bloc emits `sessionLost` with no explicit
    // hook for this end is the bloc test ("signed out after removing a
    // device" in auth_bloc_test.dart).
    test('signed out after removing a device: the vault is closed and kept, '
        'and reopens for the same uid', () async {
      wireVault();
      auth.add(signedIn('a'));
      await settle();
      expect(vault.status.value, VaultStatus.ready);

      auth.add(
        const AuthState(
          status: AuthStatus.unauthenticated,
          lastSessionEnd: SessionEnd.sessionLost,
          signedOutAfterOwnRemoval: true,
        ),
      );
      await settle();
      expect(vault.status.value, VaultStatus.off);
      expect(world.files['a']?.empty ?? true, isFalse);
      expect(world.keys.containsKey('a'), isTrue);

      auth.add(signedIn('a'));
      await settle();
      expect(vault.status.value, VaultStatus.ready);
    });

    test('a state without a reason (older emitter) is a lost session: '
        'nothing wiped', () async {
      wireVault();
      auth.add(signedIn('a'));
      await settle();
      auth.add(signedOut);
      await settle();
      expect(world.files.containsKey('a'), isTrue);
    });

    test('a direct switch A to B is never explicit, even when the state '
        'still carries an earlier explicit reason; B\'s sign-in wipes A\'s '
        'vault as a different user', () async {
      wireVault();
      auth.add(
        signedIn('a').copyWith(lastSessionEnd: SessionEnd.userSignedOut),
      );
      await settle();
      world.calls.clear();
      auth.add(
        signedIn('b').copyWith(lastSessionEnd: SessionEnd.userSignedOut),
      );
      await settle();
      expect(world.calls, isNot(contains('vault.wipe:a')));
      expect(world.calls, containsAllInOrder(['vault.close:a', 'wipeFile:a']));
      expect(world.files.containsKey('a'), isFalse);
      // M1: B's flags are not known yet; B opens when they are.
      expect(vault.status.value, VaultStatus.off);
      expect(vault.flag, E2eeFlag.unknown, reason: 'a direct switch');
      await vault.onFlagChanged(E2eeFlag.on, uid: 'b');
      expect(world.files.keys, ['b']);
      expect(vault.status.value, VaultStatus.ready);
    });

    test(
      'M1: a direct switch A to B with a STALE flag (A\'s e2ee_dm still '
      'reads on) does not open B\'s vault; B\'s own flag answer does',
      () async {
        wireVault(); // readE2eeFlag answers true throughout (A's flags)
        auth.add(signedIn('a'));
        await settle();
        expect(vault.vault!.uid, 'a');
        world.calls.clear();
        auth.add(signedIn('b'));
        await settle();
        expect(world.calls, isNot(contains('open:b')));
        expect(world.calls, isNot(contains('cipher:b')));
        expect(vault.status.value, VaultStatus.off);
        // B's GetMe says off: still nothing for B.
        expect(vault.flag, E2eeFlag.unknown);
        await vault.onFlagChanged(E2eeFlag.off, uid: 'b');
        expect(world.calls, isNot(contains('open:b')));
        await vault.onFlagChanged(E2eeFlag.on, uid: 'b');
        expect(vault.vault!.uid, 'b');
      },
    );

    test('a first sign-in (no previous user) still reads the flag', () async {
      wireVault();
      auth.add(signedIn('b'));
      await settle();
      expect(vault.status.value, VaultStatus.ready);
    });

    test('flag off at sign-in: the vault stays off', () async {
      wireVault(flag: E2eeFlag.off);
      auth.add(signedIn('a'));
      await settle();
      expect(vault.status.value, VaultStatus.off);
      expect(world.calls, isEmpty);
    });

    test('the tri-state reaches onSignedIn: unknown with no vault touches '
        'nothing', () async {
      wireVault(flag: E2eeFlag.unknown);
      auth.add(signedIn('a'));
      await settle();
      expect(vault.flag, E2eeFlag.unknown);
      expect(vault.status.value, VaultStatus.off);
      expect(world.calls, isEmpty);
    });

    test('the tri-state reaches onSignedIn: unknown with a known vault opens '
        'it without creating', () async {
      // A vault from an earlier run exists for b.
      final first = world.launch();
      await first.onSignedIn('b', flag: E2eeFlag.on);
      await first.onSessionEnded('b', SessionEnd.sessionLost);
      world.createFlags.clear();
      wireVault(flag: E2eeFlag.unknown);
      auth.add(signedIn('b'));
      await settle();
      expect(vault.status.value, VaultStatus.ready);
      expect(vault.flag, E2eeFlag.unknown);
      expect(world.createFlags, [(cipher: false, vault: false)]);
    });

    test('the initial user signs in to the vault too', () async {
      await database.claimCacheFor('a');
      wireVault(initialUser: user('a'));
      await settle();
      expect(vault.status.value, VaultStatus.ready);
    });
  });

  group('the e2ee_dm answer reaches the vault session', () {
    late FakeVaultWorld world;
    late StreamController<OnboardingState> answers;
    late StreamSubscription<OnboardingState> flagSub;
    late int upkeepCalls;

    OnboardingState answer({required bool on, bool pending = false}) =>
        OnboardingState(
          status: OnboardingStatus.ready,
          flagsPending: pending,
          enabledFeatures: {if (on) kFeatureE2eeDm},
        );

    setUp(() {
      world = FakeVaultWorld();
      answers = StreamController<OnboardingState>();
      upkeepCalls = 0;
      // The file's tearDown cancels [subscription] and closes [auth], which
      // needs a listener.
      subscription = auth.stream.listen((_) {});
    });
    tearDown(() async {
      await flagSub.cancel();
      await answers.close();
    });

    VaultSession listen() {
      final s = world.launch();
      flagSub = wireE2eeFlag(
        states: answers.stream,
        uidOf: (_) => 'a',
        vaultSession: s,
        onFlagOnWithOpenVault: () => upkeepCalls++,
      );
      return s;
    }

    test('the flag turning on with a vault already open resumes device '
        'upkeep without waiting for a tick', () async {
      final first = world.launch();
      await first.onSignedIn('a', flag: E2eeFlag.on);
      await first.onSessionEnded('a', SessionEnd.sessionLost);
      final s = listen();
      await s.onSignedIn('a', flag: E2eeFlag.unknown);
      expect(s.status.value, VaultStatus.ready);
      expect(s.flag, E2eeFlag.unknown);
      answers.add(answer(on: true));
      await settle();
      expect(s.flag, E2eeFlag.on);
      expect(upkeepCalls, 1);
    });

    test('two identical on states give one upkeep call', () async {
      final s = listen();
      await s.onSignedIn('a', flag: E2eeFlag.unknown);
      answers
        ..add(answer(on: true))
        ..add(answer(on: true));
      await settle();
      expect(s.status.value, VaultStatus.ready);
      expect(upkeepCalls, 1);
      // A change away and back is a new `on`: upkeep runs again.
      answers
        ..add(answer(on: false))
        ..add(answer(on: true));
      await settle();
      expect(upkeepCalls, 2);
    });

    test(
      'a user who leaves and returns: the first on calls upkeep again',
      () async {
        String? current = 'a';
        final s = world.launch();
        flagSub = wireE2eeFlag(
          states: answers.stream,
          uidOf: (_) => current,
          vaultSession: s,
          onFlagOnWithOpenVault: () => upkeepCalls++,
        );
        await s.onSignedIn('a', flag: E2eeFlag.unknown);
        answers.add(answer(on: true));
        await settle();
        expect(upkeepCalls, 1);
        // Signed out: a state with no user.
        current = null;
        answers.add(const OnboardingState());
        await settle();
        current = 'a';
        answers.add(answer(on: true));
        await settle();
        expect(upkeepCalls, 2);
      },
    );

    test('an off answer, or no answer yet, does not resume upkeep', () async {
      final s = listen();
      await s.onSignedIn('a', flag: E2eeFlag.on);
      answers
        ..add(answer(on: false))
        ..add(answer(on: true, pending: true));
      await settle();
      expect(upkeepCalls, 0);
      // The off answer is known and applies; the pending `on` is ignored.
      expect(s.flag, E2eeFlag.off, reason: 'a pending answer changes nothing');
    });

    test('an on answer with no vault yet opens one, then upkeep resumes '
        '(the hooks are not run again by the listener)', () async {
      final s = listen();
      await s.onSignedIn('a', flag: E2eeFlag.unknown);
      expect(s.status.value, VaultStatus.off);
      answers.add(answer(on: true));
      await settle();
      expect(s.status.value, VaultStatus.ready);
      expect(upkeepCalls, 1);
    });
  });

  test('an initial authenticated user re-emitted as authenticated is not '
      'dispatched again', () async {
    await database.claimCacheFor('a');
    wire(initialUser: user('a'));
    await settle();
    expect(log, ['authenticated:a stamp=a a=false']);
    log.clear();

    auth
      ..add(signedIn('a').copyWith(isSubmitting: true))
      ..add(signedIn('a'));
    await settle();

    expect(log, isEmpty);
  });
}
