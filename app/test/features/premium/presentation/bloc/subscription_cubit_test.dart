import 'dart:async';

import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:dzeroth/features/premium/domain/subscription_repository.dart';
import 'package:dzeroth/features/premium/presentation/bloc/subscription_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/features/premium/presentation/premium_dialog.dart';

import '../../../../support/rigs/theme_harness.dart';

final _now = DateTime.now().toUtc();
const _offering = SubscriptionOffering(
  packageIdentifier: 'plus-monthly',
  productIdentifier: 'test-plus',
  tier: SubscriptionTier.plus,
  localizedPrice: 'localized-store-price',
  billingPeriod: 'monthly',
);

SubscriptionAccess _free(String uid, {bool sales = false}) =>
    SubscriptionAccess(
      uid: uid,
      tier: SubscriptionTier.free,
      verification: SubscriptionVerification.noSubscription,
      purchasesAvailable: sales,
    );

class _Repository
    implements SubscriptionRepository, HostedSubscriptionRepository {
  bool storeUi = true;
  @override
  bool get hasStoreUi => storeUi;
  Future<SubscriptionAccess> Function(String) access = (uid) async =>
      _free(uid);
  int accessLoads = 0;
  Future<SubscriptionPurchaseResult> Function() transaction = () async =>
      const SubscriptionPurchaseResult(PurchaseDisposition.verifying);
  int resets = 0;
  int offeringLoads = 0;
  int purchases = 0;
  int restores = 0;
  int manages = 0;

  @override
  Future<void> openStoreSubscriptions(String uid) async {
    manages++;
  }

  @override
  void clearSession() => resets++;

  @override
  Future<SubscriptionAccess> getAccess(String uid) {
    accessLoads++;
    return access(uid);
  }

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) async {
    offeringLoads++;
    if (offeringsError case final error?) throw error;
    return offerings;
  }

  List<SubscriptionOffering> offerings = [_offering];
  Object? offeringsError;

  @override
  Future<SubscriptionPurchaseResult> purchase(
    String uid,
    SubscriptionOffering offering,
  ) {
    purchases++;
    return transaction();
  }

  @override
  Future<SubscriptionPurchaseResult> restore(String uid) {
    restores++;
    return transaction();
  }
}

class _SyncingRepository extends _Repository
    implements StoreSyncingSubscriptionRepository {
  final List<String> syncs = [];
  final StreamController<void> changes = StreamController<void>.broadcast();
  Object? syncError;

  @override
  Future<void> syncStore(String uid) async {
    syncs.add(uid);
    if (syncError case final error?) throw error;
  }

  @override
  Stream<void> get storeChanges => changes.stream;
}

SubscriptionAccess _verified(String uid, SubscriptionTier tier) =>
    SubscriptionAccess(
      uid: uid,
      tier: tier,
      verification: SubscriptionVerification.verified,
      verifiedAt: _now,
      validUntil: _now.add(const Duration(minutes: 10)),
    );

void main() {
  late _Repository repo;
  late SessionEpoch epoch;
  late SubscriptionCubit cubit;

  setUp(() {
    repo = _Repository();
    epoch = SessionEpoch();
    cubit = SubscriptionCubit(
      repository: repo,
      sessionEpoch: epoch,
      now: () => _now,
    );
  });

  tearDown(() async {
    await cubit.close();
  });

  test('B retries independently and A cannot detach that retry', () async {
    await cubit.setAccount('a');
    final a = Completer<SubscriptionAccess>();
    final b = Completer<SubscriptionAccess>();
    repo.access = (uid) =>
        uid == 'a' ? a.future : Future.error(StateError('offline'));
    final old = cubit.refreshIfStale(maxAge: Duration.zero);
    epoch.end();
    await cubit.setAccount('b');
    expect(cubit.state.phase, SubscriptionPhase.unavailable);
    repo.access = (_) => b.future;
    final retry = cubit.refreshIfStale();
    expect(repo.accessLoads, 4);
    a.complete(_free('a'));
    await old;
    expect(cubit.refreshIfStale(), same(retry));
    b.complete(_free('b'));
    await retry;
    expect(cubit.state.access?.uid, 'b');
  });

  test(
    'free and failed rechecks never release an uncertain checkout',
    () async {
      repo.access = (uid) async => _free(uid, sales: true);
      await cubit.setAccount('a');
      await cubit.ensureOfferingsLoaded();
      repo.transaction = () async => throw StateError('timeout');
      await cubit.purchase(_offering);
      expect(cubit.state.phase, SubscriptionPhase.verifying);
      repo.access = (_) async => throw StateError('offline');
      await cubit.refresh();
      expect(cubit.state.phase, SubscriptionPhase.verifying);
      repo.access = (uid) async => _free(uid, sales: true);
      for (var i = 0; i < 3; i++) {
        await cubit.refresh(loadOfferings: true);
        await cubit.purchase(_offering);
        expect(cubit.state.lastChecked, isNotNull);
        expect(cubit.state.offerings, isEmpty);
      }
      expect(repo.purchases, 1);
    },
  );
  testWidgets(
    'Plus checkout uses the displayed package and waits for verification',
    (tester) async {
      repo.access = (uid) async => _free(uid, sales: true);
      await cubit.setAccount('a');
      await pumpThemed(
        tester,
        BlocProvider.value(value: cubit, child: const PremiumDialog()),
      );
      // Phone width: the price sits in the Plus card, the button says Get Plus.
      expect(find.textContaining('localized-store-price'), findsOneWidget);
      final buy = find.text('Get Plus');
      await tester.ensureVisible(buy);
      await tester.tap(buy);
      await tester.pumpAndSettle();
      expect(repo.purchases, 1);
      expect(buy, findsNothing);
      expect(find.textContaining('still being verified'), findsOneWidget);
      expect(find.textContaining('Last checked'), findsOneWidget);
      expect(find.text('Get help'), findsOneWidget);
      repo.access = (uid) async => SubscriptionAccess(
        uid: uid,
        tier: SubscriptionTier.plus,
        verification: SubscriptionVerification.verified,
        verifiedAt: _now,
        validUntil: _now.add(const Duration(minutes: 10)),
      );
      await cubit.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Your Plus subscription is active.'), findsOneWidget);
      expect(find.text('Manage subscription'), findsOneWidget);
    },
  );

  test('dark status does not load offerings or start a purchase', () async {
    await cubit.setAccount('a');
    expect(cubit.state.phase, SubscriptionPhase.ready);
    expect(repo.offeringLoads, 0);
    await cubit.purchase(_offering);
    expect(repo.purchases, 0);
  });

  test('management remains reachable without new sales', () async {
    await cubit.setAccount('a');
    await cubit.manageSubscription();
    expect(repo.manages, 1);
    expect(cubit.state.phase, SubscriptionPhase.ready);
  });

  test(
    'setAccount defers store offerings until Plus UI requests them',
    () async {
      repo.access = (uid) async => _free(uid, sales: true);
      await cubit.setAccount('a');
      expect(cubit.state.phase, SubscriptionPhase.ready);
      expect(repo.accessLoads, 1);
      expect(repo.offeringLoads, 0);
      expect(cubit.state.offerings, isEmpty);
      await cubit.ensureOfferingsLoaded();
      expect(repo.offeringLoads, 1);
      expect(cubit.state.offerings, [_offering]);
    },
  );

  testWidgets('a store that does not answer can be asked again', (
    tester,
  ) async {
    repo
      ..access = ((uid) async => _free(uid, sales: true))
      ..offeringsError = StateError('store');
    await cubit.setAccount('a');
    await pumpThemed(
      tester,
      BlocProvider.value(value: cubit, child: const PremiumDialog()),
      size: const Size(900, 900),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Asking the store'), findsNothing);
    expect(cubit.canUpsell(), isTrue);

    repo.offeringsError = null;
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repo.offeringLoads, 2);
    expect(find.text('Get Plus'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('closing management without a purchase permits checkout', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    await cubit.manageSubscription();
    expect(cubit.state.phase, SubscriptionPhase.ready);
    expect(cubit.state.offerings, [_offering]);
    await cubit.purchase(_offering);
    expect(repo.purchases, 1);
  });

  test('management does not clear a pending purchase', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    repo.transaction = () async =>
        const SubscriptionPurchaseResult(PurchaseDisposition.pending);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    await cubit.purchase(_offering);
    await cubit.manageSubscription();
    expect(cubit.state.phase, SubscriptionPhase.pending);
    await cubit.purchase(_offering);
    expect(repo.purchases, 1);
  });

  test('wrong owner and unavailable access cannot enter ready state', () async {
    repo.access = (_) async => _free('b', sales: true);
    await cubit.setAccount('a');
    expect(cubit.state.phase, SubscriptionPhase.unavailable);
    expect(cubit.state.access, isNull);
    expect(repo.offeringLoads, 0);
  });

  test('late account A status cannot replace account B', () async {
    final delayed = Completer<SubscriptionAccess>();
    repo.access = (uid) =>
        uid == 'a' ? delayed.future : Future.value(_free(uid));
    final first = cubit.setAccount('a');
    await cubit.setAccount('b');
    delayed.complete(_free('a', sales: true));
    await first;
    expect(cubit.state.uid, 'b');
    expect(cubit.state.access?.uid, 'b');
    expect(repo.offeringLoads, 0);
  });

  test('shared session epoch rejects late status writes', () async {
    final delayed = Completer<SubscriptionAccess>();
    repo.access = (_) => delayed.future;
    final loading = cubit.setAccount('a');
    epoch.end();
    delayed.complete(_free('a', sales: true));
    await loading;
    expect(cubit.state.access, isNull);
    expect(repo.offeringLoads, 0);
    await cubit.setAccount(null);
    expect(cubit.state.phase, SubscriptionPhase.signedOut);
  });

  test('store success with delayed server access remains verifying', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    await cubit.purchase(_offering);
    expect(cubit.state.phase, SubscriptionPhase.verifying);
    expect(cubit.state.access?.tier, SubscriptionTier.free);
    expect(cubit.state.offerings, isEmpty);
    await cubit.purchase(_offering);
    expect(repo.purchases, 1);
    repo.access = (uid) async => SubscriptionAccess(
      uid: uid,
      tier: SubscriptionTier.plus,
      verification: SubscriptionVerification.verified,
      verifiedAt: _now,
      validUntil: _now.add(const Duration(minutes: 10)),
      purchasesAvailable: true,
    );
    await cubit.refresh();
    expect(cubit.state.phase, SubscriptionPhase.ready);
    expect(cubit.state.access?.tier, SubscriptionTier.plus);
    // Existing subscribers must not accidentally buy a second store plan.
    await cubit.purchase(_offering);
    expect(repo.purchases, 1);
  });

  test('canceled purchase reloads without leaving a purchase lock', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    repo.transaction = () async =>
        const SubscriptionPurchaseResult(PurchaseDisposition.canceled);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    await cubit.purchase(_offering);
    expect(cubit.state.phase, SubscriptionPhase.ready);
    expect(cubit.state.offerings, [_offering]);
  });

  test('pending purchase blocks duplicate submission after refresh', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    repo.transaction = () async =>
        const SubscriptionPurchaseResult(PurchaseDisposition.pending);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    await cubit.purchase(_offering);
    await cubit.refresh();
    expect(cubit.state.phase, SubscriptionPhase.pending);
    await cubit.purchase(_offering);
    expect(repo.purchases, 1);
  });

  test('restore stays available while a payment is pending', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    repo.transaction = () async =>
        const SubscriptionPurchaseResult(PurchaseDisposition.pending);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    await cubit.purchase(_offering);
    expect(cubit.state.phase, SubscriptionPhase.pending);
    repo.transaction = () async =>
        const SubscriptionPurchaseResult(PurchaseDisposition.refreshed);
    await cubit.restore();
    expect(repo.restores, 1);
    // Nothing verified yet: the payment is still pending and Plus is not
    // offered a second time.
    expect(cubit.state.phase, SubscriptionPhase.pending);
    await cubit.purchase(_offering);
    expect(repo.purchases, 1);
  });

  test('purchase completion after account switch cannot affect B', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    final delayed = Completer<SubscriptionPurchaseResult>();
    repo.transaction = () => delayed.future;
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    final purchase = cubit.purchase(_offering);
    await cubit.setAccount('b');
    delayed.complete(
      const SubscriptionPurchaseResult(PurchaseDisposition.verifying),
    );
    await purchase;
    expect(cubit.state.uid, 'b');
    expect(cubit.state.phase, SubscriptionPhase.ready);
    expect(cubit.state.access?.uid, 'b');
  });

  test('restore remains available when new sales are off', () async {
    await cubit.setAccount('a');
    await cubit.restore();
    expect(repo.restores, 1);
    expect(cubit.state.phase, SubscriptionPhase.verifying);
  });

  test(
    'status-only recovery does not leave a free account verifying forever',
    () async {
      repo.transaction = () async =>
          const SubscriptionPurchaseResult(PurchaseDisposition.refreshed);
      await cubit.setAccount('a');
      await cubit.restore();
      expect(cubit.state.phase, SubscriptionPhase.ready);
      expect(cubit.state.access?.tier, SubscriptionTier.free);
    },
  );

  test(
    'unknown status is an unavailable state, not a confirmed free tier',
    () async {
      repo.access = (uid) async => SubscriptionAccess(
        uid: uid,
        tier: SubscriptionTier.free,
        verification: SubscriptionVerification.unavailable,
      );
      await cubit.setAccount('a');
      expect(cubit.state.phase, SubscriptionPhase.unavailable);
      expect(cubit.state.access, isNull);
    },
  );

  test(
    'repository failure is retryable without exposing provider errors',
    () async {
      repo.access = (_) async => throw StateError('private provider detail');
      await cubit.setAccount('a');
      expect(cubit.state.phase, SubscriptionPhase.unavailable);
      expect(cubit.state.offerings, isEmpty);
      repo.access = (uid) async => _free(uid);
      await cubit.refresh();
      expect(cubit.state.phase, SubscriptionPhase.ready);
    },
  );

  test('a status refresh crossing a public_ids flip completes (the account '
      'session is not the id-bearing cache)', () async {
    final delayed = Completer<SubscriptionAccess>();
    repo.access = (_) => delayed.future;
    final loading = cubit.setAccount('a');
    epoch.invalidateWrites();
    delayed.complete(_free('a'));
    await loading;
    expect(cubit.state.phase, SubscriptionPhase.ready);
    expect(cubit.state.access?.uid, 'a');
  });

  test('a purchase finishing across a public_ids flip is not left '
      'purchasing', () async {
    repo.access = (uid) async => _free(uid, sales: true);
    await cubit.setAccount('a');
    await cubit.ensureOfferingsLoaded();
    final finish = Completer<SubscriptionPurchaseResult>();
    repo.transaction = () => finish.future;
    final buying = cubit.purchase(_offering);
    epoch.invalidateWrites();
    finish.complete(
      const SubscriptionPurchaseResult(PurchaseDisposition.verifying),
    );
    await buying;
    expect(cubit.state.phase, SubscriptionPhase.verifying);
  });

  group('upsell', () {
    test(
      'canUpsell is true for verified Free with purchases and store UI',
      () async {
        repo.access = (uid) async => _free(uid, sales: true);
        await cubit.setAccount('a');
        expect(cubit.canUpsell(), isTrue);
      },
    );

    test('canUpsell is false without store UI', () async {
      repo
        ..storeUi = false
        ..access = (uid) async => _free(uid, sales: true);
      await cubit.setAccount('a');
      expect(cubit.canUpsell(), isFalse);
    });

    test('canUpsell is false when purchases are unavailable', () async {
      await cubit.setAccount('a');
      expect(cubit.canUpsell(), isFalse);
    });

    test('canUpsell is false for Plus', () async {
      repo.access = (uid) async => SubscriptionAccess(
        uid: uid,
        tier: SubscriptionTier.plus,
        verification: SubscriptionVerification.verified,
        verifiedAt: _now,
        validUntil: _now.add(const Duration(minutes: 10)),
        purchasesAvailable: true,
      );
      await cubit.setAccount('a');
      expect(cubit.canUpsell(), isFalse);
    });

    test('canUpsell is false for another uid', () async {
      repo.access = (uid) async => _free('b', sales: true);
      await cubit.setAccount('a');
      expect(cubit.canUpsell(), isFalse);
    });

    test('canUpsell is false while signed out', () {
      expect(cubit.canUpsell(), isFalse);
    });

    test('canUpsell is false with nothing to sell', () async {
      repo
        ..offerings = []
        ..access = (uid) async => _free(uid, sales: true);
      await cubit.setAccount('a');
      await cubit.ensureOfferingsLoaded();
      expect(cubit.canUpsell(), isFalse);
    });
  });

  group('refreshIfStale', () {
    late DateTime clock;
    late SubscriptionCubit timed;
    setUp(() {
      clock = _now;
      timed = SubscriptionCubit(
        repository: repo,
        sessionEpoch: epoch,
        now: () => clock,
      );
    });
    tearDown(() => timed.close());

    test('refreshIfStale refetches after 10 minutes', () async {
      await timed.setAccount('a');
      expect(repo.accessLoads, 1);
      clock = _now.add(const Duration(minutes: 11));
      await timed.refreshIfStale();
      expect(repo.accessLoads, 2);
    });

    test('refreshIfStale does nothing when fresh', () async {
      await timed.setAccount('a');
      clock = _now.add(const Duration(minutes: 5));
      await timed.refreshIfStale();
      expect(repo.accessLoads, 1);
    });

    test('refreshIfStale retries after a failed fetch', () async {
      repo.access = (uid) async => throw StateError('offline');
      await timed.setAccount('a');
      repo.access = (uid) async => _free(uid);
      await timed.refreshIfStale();
      expect(repo.accessLoads, 2);
      expect(timed.state.phase, SubscriptionPhase.ready);
    });

    test('refreshIfStale waits retryAfter once a check failed', () async {
      const wait = Duration(seconds: 10);
      repo.access = (uid) async => throw StateError('offline');
      await timed.setAccount('a');
      await timed.refreshIfStale(retryAfter: wait);
      expect(repo.accessLoads, 1);
      clock = _now.add(wait);
      await timed.refreshIfStale(retryAfter: wait);
      expect(repo.accessLoads, 2);

      // A success ends the wait.
      repo.access = (uid) async => _free(uid);
      await timed.refresh();
      clock = clock.add(const Duration(minutes: 11));
      await timed.refreshIfStale(retryAfter: wait);
      expect(repo.accessLoads, 4);
    });

    test('refreshIfStale runs one fetch at a time', () async {
      await timed.setAccount('a');
      clock = _now.add(const Duration(minutes: 11));
      final gate = Completer<void>();
      repo.access = (uid) async {
        await gate.future;
        return _free(uid);
      };
      final first = timed.refreshIfStale();
      final second = timed.refreshIfStale();
      gate.complete();
      await Future.wait([first, second]);
      expect(repo.accessLoads, 2);
    });

    test('refreshIfStale refetches while a purchase is verifying', () async {
      repo.access = (uid) async => _free(uid, sales: true);
      repo.transaction = () async =>
          const SubscriptionPurchaseResult(PurchaseDisposition.verifying);
      await timed.setAccount('a');
      await timed.ensureOfferingsLoaded();
      await timed.purchase(_offering);
      expect(timed.state.phase, SubscriptionPhase.verifying);
      final loads = repo.accessLoads;
      clock = _now.add(const Duration(minutes: 11));
      await timed.refreshIfStale();
      expect(repo.accessLoads, loads + 1);
    });

    test('refreshIfStale does nothing while signed out', () async {
      await timed.refreshIfStale();
      expect(repo.accessLoads, 0);
    });
  });

  group('store sync at sign-in (Premium audit P0-1)', () {
    late _SyncingRepository syncing;
    late DateTime clock;
    late SubscriptionCubit synced;
    setUp(() {
      syncing = _SyncingRepository();
      clock = _now;
      synced = SubscriptionCubit(
        repository: syncing,
        sessionEpoch: epoch,
        now: () => clock,
      );
    });
    tearDown(() async {
      await synced.close();
      await syncing.changes.close();
    });

    test(
      'an account with a billing identity attaches the store once',
      () async {
        syncing.access = (uid) async => _verified(uid, SubscriptionTier.free);
        await synced.setAccount('a');
        await synced.refresh();
        await pumpEventQueue();
        expect(syncing.syncs, ['a']);
        expect(syncing.offeringLoads, 0);
      },
    );

    test(
      'an account with no subscription record keeps the lazy setup',
      () async {
        await synced.setAccount('a');
        await pumpEventQueue();
        expect(syncing.syncs, isEmpty);
      },
    );

    test('an unavailable status still attaches the store', () async {
      syncing.access = (uid) async => SubscriptionAccess(
        uid: uid,
        tier: SubscriptionTier.unknown,
        verification: SubscriptionVerification.unavailable,
      );
      await synced.setAccount('a');
      await pumpEventQueue();
      expect(syncing.syncs, ['a']);
    });

    test('an account switch attaches the next account', () async {
      syncing.access = (uid) async => _verified(uid, SubscriptionTier.plus);
      await synced.setAccount('a');
      await synced.setAccount('b');
      await pumpEventQueue();
      expect(syncing.syncs, ['a', 'b']);
    });

    test('a failed attach is tried again on the next status load', () async {
      syncing.access = (uid) async => _verified(uid, SubscriptionTier.free);
      syncing.syncError = StateError('offline');
      await synced.setAccount('a');
      await pumpEventQueue();
      syncing.syncError = null;
      await synced.refresh();
      await pumpEventQueue();
      expect(syncing.syncs, ['a', 'a']);
    });

    test('a store change re-reads status unless it is fresh', () async {
      syncing.access = (uid) async => _verified(uid, SubscriptionTier.free);
      await synced.setAccount('a');
      await pumpEventQueue();
      final loads = syncing.accessLoads;
      syncing.changes.add(null);
      await pumpEventQueue();
      expect(syncing.accessLoads, loads);
      clock = _now.add(const Duration(minutes: 1));
      syncing.access = (uid) async => SubscriptionAccess(
        uid: uid,
        tier: SubscriptionTier.plus,
        verification: SubscriptionVerification.verified,
        verifiedAt: clock,
        validUntil: clock.add(const Duration(minutes: 10)),
      );
      syncing.changes.add(null);
      await pumpEventQueue();
      expect(syncing.accessLoads, loads + 1);
      expect(synced.state.access?.tier, SubscriptionTier.plus);
    });

    test('a pending payment that clears leaves the pending state', () async {
      syncing.access = (uid) async => _free(uid, sales: true);
      syncing.transaction = () async =>
          const SubscriptionPurchaseResult(PurchaseDisposition.pending);
      await synced.setAccount('a');
      await synced.ensureOfferingsLoaded();
      await synced.purchase(_offering);
      expect(synced.state.phase, SubscriptionPhase.pending);
      clock = _now.add(const Duration(minutes: 1));
      syncing.access = (uid) async => SubscriptionAccess(
        uid: uid,
        tier: SubscriptionTier.plus,
        verification: SubscriptionVerification.verified,
        verifiedAt: clock,
        validUntil: clock.add(const Duration(minutes: 10)),
      );
      syncing.changes.add(null);
      await pumpEventQueue();
      expect(synced.state.phase, SubscriptionPhase.ready);
      expect(synced.state.access?.tier, SubscriptionTier.plus);
    });
  });
}
