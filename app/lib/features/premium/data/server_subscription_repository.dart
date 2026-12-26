import '../../../../core/storage/session_epoch.dart';
import '../domain/subscription_models.dart';
import '../domain/subscription_repository.dart';
import 'subscription_sources.dart';

/// Composes server authority with a serialized, account-bound purchase SDK.
class ServerSubscriptionRepository
    implements
        SubscriptionRepository,
        HostedSubscriptionRepository,
        PurchaseAttemptOwner,
        StoreSyncingSubscriptionRepository {
  ServerSubscriptionRepository({
    required SubscriptionStatusSource source,
    required SubscriptionPurchaseGateway? gateway,
    required SessionEpoch sessionEpoch,
    required String? Function() currentUid,
    DateTime Function()? now,
  }) : _source = source,
       _gateway = gateway,
       _epoch = sessionEpoch,
       _currentUid = currentUid,
       _now = now ?? DateTime.now;

  final SubscriptionStatusSource _source;
  final SubscriptionPurchaseGateway? _gateway;
  final SessionEpoch _epoch;
  final String? Function() _currentUid;
  final DateTime Function() _now;
  Future<void> _tail = Future<void>.value();
  Future<void> _sdkTail = Future<void>.value();
  int _generation = 0;
  SubscriptionAccess? _lastAccess;
  List<SubscriptionOffering> _offerings = const [];
  @override
  UnresolvedPurchase? get unresolvedPurchase => _attempt;
  UnresolvedPurchase? _attempt;

  void _checkoutResult(SubscriptionPurchaseResult result) {
    _attempt = switch (result.disposition) {
      PurchaseDisposition.canceled => null,
      PurchaseDisposition.pending => UnresolvedPurchase.pending,
      _ => UnresolvedPurchase.verifying,
    };
  }

  @override
  void clearSession() {
    _generation++;
    _lastAccess = null;
    _offerings = const [];
    _attempt = null;
    // Account reads can detach. A new SDK identity must still wait for the
    // previous account's transaction to finish.
    _tail = Future<void>.value();
  }

  Future<T> _run<T>(
    String uid,
    Future<T> Function(void Function()) work, {
    bool usesSdk = true,
  }) {
    final generation = _generation;
    final epoch = _epoch.value;
    void check() {
      if (uid.isEmpty ||
          _currentUid() != uid ||
          generation != _generation ||
          epoch != _epoch.value) {
        throw StateError('Subscription session changed');
      }
    }

    final sdkBarrier = _sdkTail;
    final result = _tail.then((_) async {
      if (usesSdk) await sdkBarrier;
      check();
      final value = await work(check);
      check();
      return value;
    });
    // An old operation's error must not poison the next account's queue.
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    if (usesSdk) _sdkTail = _tail;
    return result;
  }

  Future<SubscriptionAccess> _access(
    String uid,
    void Function() check, {
    bool recheck = false,
  }) async {
    final access = await _source.getAccess(
      recheck: recheck || _attempt != null,
    );
    check();
    if (access.uid != uid) throw StateError('Subscription owner mismatch');
    _lastAccess = access;
    final tier = access.effectiveTier(_now());
    if (tier == SubscriptionTier.plus || tier == SubscriptionTier.premium) {
      _attempt = null;
    }
    return access;
  }

  Future<void> _identify(void Function() check) async {
    final gateway = _gateway;
    if (gateway == null) throw UnsupportedError('Store billing unavailable');
    final id = await _source.ensureBillingIdentity();
    check();
    if (!RegExp(r'^dzb_[A-Za-z0-9_-]{43}$').hasMatch(id)) {
      throw StateError('Invalid private billing identity');
    }
    await gateway.identify(id);
    check();
  }

  bool _canBuy(SubscriptionAccess access) =>
      access.purchasesAvailable &&
      access.effectiveTier(_now()) == SubscriptionTier.free &&
      _attempt == null;

  @override
  Future<SubscriptionAccess> getAccess(String uid) =>
      _run(uid, (check) => _access(uid, check), usesSdk: false);

  @override
  Future<List<SubscriptionOffering>> getOfferings(String uid) =>
      _run(uid, (check) async {
        _offerings = const [];
        if (_gateway == null) return _offerings;
        final cached = _lastAccess;
        final access = cached != null && cached.uid == uid
            ? cached
            : await _access(uid, check);
        if (!_canBuy(access)) return _offerings;
        await _identify(check);
        final offerings = await _gateway.getOfferings();
        check();
        _offerings = List.unmodifiable(
          offerings.where(
            (o) =>
                o.tier == SubscriptionTier.plus &&
                o.packageIdentifier.isNotEmpty &&
                o.productIdentifier.isNotEmpty &&
                o.localizedPrice.isNotEmpty &&
                o.billingPeriod == 'monthly',
          ),
        );
        return _offerings;
      });

  @override
  Future<SubscriptionPurchaseResult> purchase(
    String uid,
    SubscriptionOffering offering,
  ) => _run(uid, (check) async {
    if (!_offerings.contains(offering) || !_canBuy(await _access(uid, check))) {
      throw StateError('Subscription purchase unavailable');
    }
    await _identify(check);
    // Retain uncertainty on SDK errors: a timeout may follow a real charge.
    _attempt = UnresolvedPurchase.verifying;
    _offerings = const [];
    final SubscriptionPurchaseResult result;
    try {
      result = await _gateway!.purchase(offering);
    } on PurchaseNotStartedException {
      // The store refused before any charge: buying again is safe.
      _attempt = null;
      rethrow;
    }
    check();
    _checkoutResult(result);
    return result;
  });

  @override
  Future<SubscriptionPurchaseResult> restore(String uid) => _run(uid, (
    check,
  ) async {
    if (_gateway == null) {
      await _access(uid, check, recheck: true);
      return const SubscriptionPurchaseResult(PurchaseDisposition.refreshed);
    }
    await _identify(check);
    _offerings = const [];
    final result = await _gateway.restore();
    check();
    // An empty restore starts no purchase. Preserve any earlier pending charge.
    if (result.disposition == PurchaseDisposition.verifying) {
      _attempt ??= UnresolvedPurchase.verifying;
    }
    return result;
  });

  /// Identifies the store SDK for [uid] without a purchase, in the same queue
  /// as purchases, so the SDK can finish an interrupted or pending purchase.
  /// No-op without a store gateway (web, or a build with no SDK key).
  @override
  Future<void> syncStore(String uid) => _run(uid, (check) async {
    if (_gateway == null) return;
    await _identify(check);
  });

  @override
  Stream<void> get storeChanges => switch (_gateway) {
    final SubscriptionStoreObserver observer => observer.customerChanges,
    _ => const Stream<void>.empty(),
  };

  @override
  bool get hasStoreUi => _gateway is SubscriptionHostedUiGateway;

  /// Hosted UI shares the SDK queue and purchase uncertainty guard.
  @override
  Future<SubscriptionPurchaseResult> presentPaywall(String uid) => _run(uid, (
    check,
  ) async {
    final gateway = _gateway;
    if (gateway is! SubscriptionHostedUiGateway ||
        !_canBuy(await _access(uid, check))) {
      throw StateError('Subscription purchase unavailable');
    }
    await _identify(check);
    _attempt = UnresolvedPurchase.verifying;
    _offerings = const [];
    final SubscriptionPurchaseResult result;
    try {
      result = await (gateway as SubscriptionHostedUiGateway).presentPaywall();
    } on PurchaseNotStartedException {
      _attempt = null;
      rethrow;
    }
    check();
    _checkoutResult(result);
    return result;
  });

  @override
  Future<void> presentCustomerCenter(String uid) => _run(uid, (check) async {
    final gateway = _gateway;
    if (gateway is! SubscriptionHostedUiGateway) {
      throw UnsupportedError('Subscription management unavailable');
    }
    await _identify(check);
    _offerings = const [];
    await (gateway as SubscriptionHostedUiGateway).presentCustomerCenter();
    check();
  });
}
