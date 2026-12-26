import 'dart:async';

import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/premium/data/server_subscription_repository.dart';
import 'package:dzeroth/features/premium/data/subscription_sources.dart';
import 'package:dzeroth/features/premium/domain/subscription_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _offer = SubscriptionOffering(
  packageIdentifier: 'monthly',
  productIdentifier: 'plus',
  tier: SubscriptionTier.plus,
  localizedPrice: 'store price',
  billingPeriod: 'monthly',
);

class _Source implements SubscriptionStatusSource {
  String uid = 'a';
  bool sales = true;
  String identity = 'dzb_${'A' * 43}';
  Completer<String>? delayedIdentity;

  Completer<SubscriptionAccess>? delayedRead;
  final rechecks = <bool>[];
  @override
  Future<SubscriptionAccess> getAccess({bool recheck = false}) async {
    rechecks.add(recheck);
    return delayedRead?.future ??
        SubscriptionAccess(
          uid: uid,
          tier: SubscriptionTier.free,
          verification: SubscriptionVerification.noSubscription,
          purchasesAvailable: sales,
        );
  }

  @override
  Future<String> ensureBillingIdentity() async =>
      delayedIdentity == null ? identity : await delayedIdentity!.future;
}

class _Gateway
    implements SubscriptionPurchaseGateway, SubscriptionHostedUiGateway {
  final calls = <String>[];
  Completer<SubscriptionPurchaseResult>? delayedPurchase;
  Object? purchaseError;
  PurchaseDisposition restoreDisposition = PurchaseDisposition.verifying;

  @override
  Future<SubscriptionPurchaseResult> presentPaywall() async {
    calls.add('paywall');
    if (purchaseError != null) throw purchaseError!;
    return const SubscriptionPurchaseResult(PurchaseDisposition.verifying);
  }

  @override
  Future<void> presentCustomerCenter() async {
    calls.add('manage');
  }

  @override
  Future<void> identify(String id) async => calls.add('identify');

  @override
  Future<List<SubscriptionOffering>> getOfferings() async {
    calls.add('offerings');
    return [_offer];
  }

  @override
  Future<SubscriptionPurchaseResult> purchase(SubscriptionOffering o) async {
    calls.add('purchase');
    if (purchaseError != null) throw purchaseError!;
    return delayedPurchase == null
        ? const SubscriptionPurchaseResult(PurchaseDisposition.verifying)
        : await delayedPurchase!.future;
  }

  @override
  Future<SubscriptionPurchaseResult> restore() async {
    calls.add('restore');
    return SubscriptionPurchaseResult(restoreDisposition);
  }
}

class _ObservedGateway extends _Gateway implements SubscriptionStoreObserver {
  final changes = StreamController<void>.broadcast();

  @override
  Stream<void> get customerChanges => changes.stream;
}

void main() {
  late _Source source;
  late _Gateway gateway;
  late SessionEpoch epoch;
  late ServerSubscriptionRepository repository;
  String? currentUid;

  setUp(() {
    source = _Source();
    gateway = _Gateway();
    epoch = SessionEpoch();
    currentUid = 'a';
    repository = ServerSubscriptionRepository(
      source: source,
      gateway: gateway,
      sessionEpoch: epoch,
      currentUid: () => currentUid,
    );
  });

  test('account access detaches from a stalled old read', () async {
    final a = Completer<SubscriptionAccess>();
    source.delayedRead = a;
    final old = expectLater(repository.getAccess('a'), throwsStateError);
    await pumpEventQueue();
    currentUid = source.uid = 'b';
    epoch.end();
    repository.clearSession();
    source.delayedRead = null;
    expect((await repository.getAccess('b')).uid, 'b');
    a.completeError(StateError('old'));
    await old;
  });
  test('only a cancellation from this checkout releases its guard', () async {
    await repository.getOfferings('a');
    gateway.delayedPurchase = Completer<SubscriptionPurchaseResult>();
    final purchase = repository.purchase('a', _offer);
    await pumpEventQueue();
    expect(repository.unresolvedPurchase, UnresolvedPurchase.verifying);
    gateway.delayedPurchase!.complete(
      const SubscriptionPurchaseResult(PurchaseDisposition.canceled),
    );
    await purchase;
    expect(repository.unresolvedPurchase, isNull);
    expect(await repository.getOfferings('a'), [_offer]);
    gateway.delayedPurchase = null;
    await repository.purchase('a', _offer);
    gateway.restoreDisposition = PurchaseDisposition.canceled;
    await repository.restore('a');
    expect(repository.unresolvedPurchase, UnresolvedPurchase.verifying);
    expect(await repository.getOfferings('a'), isEmpty);
  });
  test('status is asked past its last check while a purchase waits', () async {
    await repository.getOfferings('a');
    await repository.purchase('a', _offer);
    expect(source.rechecks, everyElement(isFalse));
    await repository.getAccess('a');
    expect(source.rechecks.last, isTrue);
  });

  test(
    'a restore, with or without a store, asks past the last check',
    () async {
      await repository.restore('a');
      await repository.getAccess('a');
      expect(source.rechecks, [true]);

      source.rechecks.clear();
      final statusOnly = ServerSubscriptionRepository(
        source: source,
        gateway: null,
        sessionEpoch: epoch,
        currentUid: () => currentUid,
      );
      await statusOnly.restore('a');
      expect(source.rechecks, [true]);
    },
  );

  test('sales disabled blocks offers but permits identified restore', () async {
    source.sales = false;
    expect(await repository.getOfferings('a'), isEmpty);
    expect(gateway.calls, isEmpty);
    await repository.restore('a');
    expect(gateway.calls, ['identify', 'restore']);
  });

  test(
    'status-only clients recover access without identifying a store user',
    () async {
      final statusOnly = ServerSubscriptionRepository(
        source: source,
        gateway: null,
        sessionEpoch: epoch,
        currentUid: () => currentUid,
      );
      expect(statusOnly.hasStoreUi, isFalse);
      source.identity = 'invalid-store-identity';
      expect((await statusOnly.getAccess('a')).tier, SubscriptionTier.free);
      expect(await statusOnly.getOfferings('a'), isEmpty);
      expect(
        (await statusOnly.restore('a')).disposition,
        PurchaseDisposition.refreshed,
      );
      await expectLater(statusOnly.presentPaywall('a'), throwsStateError);
      expect(gateway.calls, isEmpty);
    },
  );

  test(
    'hosted checkout requires server sales and blocks repeat checkout',
    () async {
      source.sales = false;
      await expectLater(repository.presentPaywall('a'), throwsStateError);
      expect(gateway.calls, isEmpty);
      source.sales = true;
      final result = await repository.presentPaywall('a');
      expect(result.disposition, PurchaseDisposition.verifying);
      await expectLater(repository.presentPaywall('a'), throwsStateError);
      expect(gateway.calls, ['identify', 'paywall']);
    },
  );

  test(
    'empty restore preserves eligibility and any earlier pending charge',
    () async {
      gateway.restoreDisposition = PurchaseDisposition.refreshed;
      await repository.restore('a');
      expect(await repository.getOfferings('a'), [_offer]);
      await repository.purchase('a', _offer);
      await repository.restore('a');
      expect(await repository.getOfferings('a'), isEmpty);
    },
  );

  test('management remains available with sales disabled', () async {
    source.sales = false;
    await repository.presentCustomerCenter('a');
    expect(gateway.calls, ['identify', 'manage']);
  });

  test('closing management on a free account still permits checkout', () async {
    await repository.presentCustomerCenter('a');
    expect(await repository.getOfferings('a'), [_offer]);
    await repository.presentPaywall('a');
    expect(gateway.calls.where((call) => call == 'paywall'), hasLength(1));
  });

  test('ambiguous hosted checkout failure retains purchase guard', () async {
    gateway.purchaseError = StateError('timeout');
    await expectLater(repository.presentPaywall('a'), throwsStateError);
    gateway.purchaseError = null;
    await expectLater(repository.presentPaywall('a'), throwsStateError);
    expect(gateway.calls, ['identify', 'paywall']);
  });

  test(
    'purchase rechecks server availability after offers were loaded',
    () async {
      await repository.getOfferings('a');
      source.sales = false;
      await expectLater(repository.purchase('a', _offer), throwsStateError);
      expect(gateway.calls, ['identify', 'offerings']);
    },
  );

  test('SDK success does not grant access or permit a duplicate', () async {
    await repository.getOfferings('a');
    await repository.purchase('a', _offer);
    expect((await repository.getAccess('a')).tier, SubscriptionTier.free);
    expect(await repository.getOfferings('a'), isEmpty);
    await expectLater(repository.purchase('a', _offer), throwsStateError);
    expect(gateway.calls.where((c) => c == 'purchase').length, 1);
  });

  test('ambiguous SDK error blocks another checkout', () async {
    await repository.getOfferings('a');
    gateway.purchaseError = StateError('timeout');
    await expectLater(repository.purchase('a', _offer), throwsStateError);
    expect(await repository.getOfferings('a'), isEmpty);
  });

  test('wrong owner and public UID cannot reach SDK', () async {
    source.uid = 'b';
    await expectLater(repository.getOfferings('a'), throwsStateError);
    source.uid = 'a';
    source.identity = 'a';
    await expectLater(repository.restore('a'), throwsStateError);
    expect(gateway.calls, isEmpty);
  });

  test('epoch change during identity read prevents SDK operation', () async {
    source.delayedIdentity = Completer<String>();
    final restore = repository.restore('a');
    final rejected = expectLater(restore, throwsStateError);
    await Future<void>.delayed(Duration.zero);
    epoch.end();
    source.delayedIdentity!.complete(source.identity);
    await rejected;
    expect(gateway.calls, isEmpty);
  });

  test(
    'account switch waits for old purchase before SDK identification',
    () async {
      await repository.getOfferings('a');
      gateway.delayedPurchase = Completer<SubscriptionPurchaseResult>();
      final purchase = repository.purchase('a', _offer);
      final rejected = expectLater(purchase, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(gateway.calls.last, 'purchase');
      currentUid = 'b';
      source.uid = 'b';
      epoch.end();
      repository.clearSession();
      final restore = repository.restore('b');
      await Future<void>.delayed(Duration.zero);
      expect(gateway.calls.last, 'purchase');
      gateway.delayedPurchase!.complete(
        const SubscriptionPurchaseResult(PurchaseDisposition.verifying),
      );
      await rejected;
      await restore;
      expect(gateway.calls.sublist(gateway.calls.length - 2), [
        'identify',
        'restore',
      ]);
    },
  );

  group('syncStore (Premium audit P0-1)', () {
    test('identifies the store SDK without loading offers', () async {
      await repository.syncStore('a');
      expect(gateway.calls, ['identify']);
    });

    test('waits behind a purchase already in the store', () async {
      gateway.delayedPurchase = Completer<SubscriptionPurchaseResult>();
      await repository.getOfferings('a');
      final purchase = repository.purchase('a', _offer);
      final sync = repository.syncStore('a');
      await pumpEventQueue();
      expect(gateway.calls, ['identify', 'offerings', 'identify', 'purchase']);
      gateway.delayedPurchase!.complete(
        const SubscriptionPurchaseResult(PurchaseDisposition.verifying),
      );
      await purchase;
      await sync;
      expect(gateway.calls.last, 'identify');
    });

    test('is a no-op without a store gateway', () async {
      final statusOnly = ServerSubscriptionRepository(
        source: source,
        gateway: null,
        sessionEpoch: epoch,
        currentUid: () => currentUid,
      );
      source.identity = 'invalid-store-identity';
      await statusOnly.syncStore('a');
      expect(statusOnly.storeChanges, emitsDone);
    });

    test('rejects another account', () async {
      currentUid = 'b';
      await expectLater(repository.syncStore('a'), throwsStateError);
      expect(gateway.calls, isEmpty);
    });

    test('passes on the SDK customer changes', () async {
      final observed = _ObservedGateway();
      final withObserver = ServerSubscriptionRepository(
        source: source,
        gateway: observed,
        sessionEpoch: epoch,
        currentUid: () => currentUid,
      );
      var seen = 0;
      final sub = withObserver.storeChanges.listen((_) => seen++);
      observed.changes.add(null);
      await pumpEventQueue();
      expect(seen, 1);
      await sub.cancel();
      await observed.changes.close();
    });
  });

  group('refused before charge (Premium audit P2-6)', () {
    test('a store refusal before any charge can be bought again', () async {
      await repository.getOfferings('a');
      gateway.purchaseError = const PurchaseNotStartedException(
        'productNotAvailableForPurchaseError',
      );
      await expectLater(
        repository.purchase('a', _offer),
        throwsA(isA<PurchaseNotStartedException>()),
      );
      gateway.purchaseError = null;
      expect(await repository.getOfferings('a'), [_offer]);
      await repository.purchase('a', _offer);
      expect(gateway.calls.where((c) => c == 'purchase'), hasLength(2));
    });

    test('any other SDK error keeps the no-second-purchase guard', () async {
      await repository.getOfferings('a');
      gateway.purchaseError = StateError('timeout after the payment sheet');
      await expectLater(repository.purchase('a', _offer), throwsStateError);
      gateway.purchaseError = null;
      expect(await repository.getOfferings('a'), isEmpty);
    });

    test('the hosted paywall clears the guard the same way', () async {
      gateway.purchaseError = const PurchaseNotStartedException(
        'purchaseNotAllowedError',
      );
      await expectLater(
        repository.presentPaywall('a'),
        throwsA(isA<PurchaseNotStartedException>()),
      );
      gateway.purchaseError = null;
      expect(await repository.getOfferings('a'), [_offer]);
    });
  });
}
