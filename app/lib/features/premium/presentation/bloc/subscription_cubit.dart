import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/storage/session_epoch.dart';
import '../../domain/subscription_models.dart';
import '../../domain/subscription_repository.dart';

enum SubscriptionPhase {
  signedOut,
  loading,
  ready,
  purchasing,
  verifying,
  pending,
  unavailable,
}

class SubscriptionState {
  const SubscriptionState({
    this.phase = SubscriptionPhase.signedOut,
    this.uid,
    this.access,
    this.offerings = const [],
  });

  final SubscriptionPhase phase;
  final String? uid;
  final SubscriptionAccess? access;
  final List<SubscriptionOffering> offerings;
}

/// Kept dark until the concrete SDK/Connect adapter and server enforcement
/// ship. No constructor side effects and no purchase calls from widget builds.
class SubscriptionCubit extends Cubit<SubscriptionState> {
  SubscriptionCubit({
    required SubscriptionRepository repository,
    required SessionEpoch sessionEpoch,
    DateTime Function()? now,
  }) : _repository = repository,
       _sessionEpoch = sessionEpoch,
       _now = now ?? DateTime.now,
       super(const SubscriptionState());

  final SubscriptionRepository _repository;
  bool get hasStoreUi => switch (_repository) {
    HostedSubscriptionRepository(:final hasStoreUi) => hasStoreUi,
    _ => false,
  };

  final SessionEpoch _sessionEpoch;
  final DateTime Function() _now;
  int _generation = 0;
  SubscriptionPhase? _awaitingPurchase;
  DateTime? _fetchedAt;
  Future<void>? _inFlight;
  Future<void>? _offeringsInFlight;
  bool _offeringsRequested = false;
  bool _storeSyncStarted = false;
  StreamSubscription<void>? _storeChanges;

  /// How recent a status must be for an SDK customer change to skip a re-read.
  /// The SDK also reports a change right after it is identified at sign-in,
  /// when the status was just read.
  static const storeChangeMaxAge = Duration(seconds: 30);

  bool get isLoadingOfferings => _offeringsInFlight != null;
  bool get offeringsRequested => _offeringsRequested;

  /// Call from auth-session wiring, including a direct A-to-B switch. Old
  /// requests may finish, but their result cannot enter the next account's UI.
  Future<void> setAccount(String? uid) async {
    if (isClosed) return;
    _generation++;
    _awaitingPurchase = null;
    _fetchedAt = null;
    _offeringsInFlight = null;
    _offeringsRequested = false;
    _storeSyncStarted = false;
    _repository.clearSession();
    if (uid == null || uid.isEmpty) {
      emit(const SubscriptionState());
      return;
    }
    _listenToStore();
    emit(SubscriptionState(phase: SubscriptionPhase.loading, uid: uid));
    await refresh();
  }

  /// SDK customer changes (a pending payment that cleared, a renewal) re-read
  /// server status. The SDK reports nothing until it is identified, by the
  /// sign-in attach below or by a purchase, so listening early costs nothing.
  void _listenToStore() {
    final repository = _repository;
    if (_storeChanges != null ||
        repository is! StoreSyncingSubscriptionRepository) {
      return;
    }
    _storeChanges = (repository as StoreSyncingSubscriptionRepository)
        .storeChanges
        .listen((_) {
          if (!isClosed) unawaited(refreshIfStale(maxAge: storeChangeMaxAge));
        });
  }

  bool _current(String uid, int generation, int epoch) =>
      !isClosed &&
      state.uid == uid &&
      _generation == generation &&
      _sessionEpoch.value == epoch;

  Future<void> refresh({bool loadOfferings = false}) async {
    final uid = state.uid;
    if (isClosed ||
        uid == null ||
        state.phase == SubscriptionPhase.purchasing) {
      return;
    }
    final generation = ++_generation;
    final epoch = _sessionEpoch.value;
    try {
      final access = await _repository.getAccess(uid);
      if (!_current(uid, generation, epoch)) return;
      if (access.uid == uid) _startStoreSync(uid, access);
      if (access.uid != uid || access.effectiveTier(_now()) == null) {
        emit(SubscriptionState(phase: SubscriptionPhase.unavailable, uid: uid));
        return;
      }
      // Do not load/store prices or expose a purchase action while the server
      // says purchases are disabled. This preserves the coming-soon phase.
      final tier = access.effectiveTier(_now());
      if (tier == SubscriptionTier.plus || tier == SubscriptionTier.premium) {
        _awaitingPurchase = null;
      }
      // Defer the offerings fetch until the user opens the Plus/upsell UI,
      // unless offerings were already requested for this session. (An account
      // with a billing identity has its SDK attached above, without offerings.)
      final shouldLoadOfferings =
          (loadOfferings || _offeringsRequested) &&
          access.purchasesAvailable &&
          _awaitingPurchase == null &&
          tier == SubscriptionTier.free;
      final offerings = shouldLoadOfferings
          ? await _repository.getOfferings(uid)
          : const <SubscriptionOffering>[];
      if (!_current(uid, generation, epoch)) return;
      _fetchedAt = _now();
      emit(
        SubscriptionState(
          phase: _awaitingPurchase ?? SubscriptionPhase.ready,
          uid: uid,
          access: access,
          offerings: List.unmodifiable(offerings),
        ),
      );
    } on Object {
      if (_current(uid, generation, epoch)) {
        emit(SubscriptionState(phase: SubscriptionPhase.unavailable, uid: uid));
      }
    }
  }

  /// Attaches the store SDK to an account that has a billing identity, once
  /// per account, so a purchase that completed while the app was closed or a
  /// pending payment that cleared is confirmed with the store (which otherwise
  /// refunds it after three days) without the user opening the Plus page.
  /// An account with no subscription record has never bought anything, so it
  /// keeps the lazy setup. An unavailable status may hide a record, so it
  /// attaches too.
  void _startStoreSync(String uid, SubscriptionAccess access) {
    final repository = _repository;
    if (_storeSyncStarted ||
        repository is! StoreSyncingSubscriptionRepository ||
        access.verification == SubscriptionVerification.noSubscription) {
      return;
    }
    _storeSyncStarted = true;
    unawaited(
      (repository as StoreSyncingSubscriptionRepository)
          .syncStore(uid).then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {
          // The next status load tries again; the Plus page also identifies.
          if (!isClosed && state.uid == uid) _storeSyncStarted = false;
        },
      ),
    );
  }

  /// Lazily loads store offerings (initializing the native billing SDK on
  /// first use) when the user opens the Plus/upsell UI.
  Future<void> ensureOfferingsLoaded() {
    if (_offeringsInFlight case final running?) return running;
    final uid = state.uid;
    final access = state.access;
    _offeringsRequested = true;
    if (isClosed ||
        uid == null ||
        state.phase != SubscriptionPhase.ready ||
        access == null ||
        !access.purchasesAvailable ||
        _awaitingPurchase != null ||
        access.effectiveTier(_now()) != SubscriptionTier.free ||
        state.offerings.isNotEmpty) {
      return Future.value();
    }
    final generation = _generation;
    final epoch = _sessionEpoch.value;
    final future = () async {
      try {
        final offerings = await _repository.getOfferings(uid);
        if (!_current(uid, generation, epoch)) return;
        emit(
          SubscriptionState(
            phase: state.phase,
            uid: uid,
            access: state.access,
            offerings: List.unmodifiable(offerings),
          ),
        );
      } on Object {
        // Offerings stay empty; the Plus UI shows the unavailable fallback.
      }
    }();
    _offeringsInFlight = future.whenComplete(() {
      _offeringsInFlight = null;
    });
    return _offeringsInFlight!;
  }

  /// Whether to offer the Plus upsell: the signed-in account's status is
  /// loaded and verified Free, the server says Plus can be bought, and this
  /// build has a store to buy it in. Store offerings are fetched lazily when
  /// the Plus UI opens. False whenever any of that is unknown.
  bool canUpsell() {
    final access = state.access;
    return !isClosed &&
        state.phase == SubscriptionPhase.ready &&
        state.uid != null &&
        access != null &&
        access.uid == state.uid &&
        access.purchasesAvailable &&
        (!_offeringsRequested || state.offerings.isNotEmpty) &&
        access.effectiveTier(_now()) == SubscriptionTier.free &&
        hasStoreUi;
  }

  /// Re-fetches status when the last successful fetch is older than [maxAge]
  /// (or none succeeded), so a verified status (valid for 15 minutes) does not
  /// lapse while the app stays open. One fetch at a time; nothing while signed
  /// out, loading or mid-purchase. A purchase that is verifying is refetched,
  /// so Plus arrives without a manual refresh once the server confirms it.
  Future<void> refreshIfStale({Duration maxAge = const Duration(minutes: 10)}) {
    if (_inFlight case final running?) return running;
    final fetched = _fetchedAt;
    if (isClosed ||
        state.uid == null ||
        state.phase == SubscriptionPhase.loading ||
        state.phase == SubscriptionPhase.purchasing ||
        (fetched != null && _now().difference(fetched) < maxAge)) {
      return Future.value();
    }
    return _inFlight = refresh().whenComplete(() => _inFlight = null);
  }

  Future<void> purchase(SubscriptionOffering offering) async {
    final uid = state.uid;
    final access = state.access;
    if (isClosed ||
        uid == null ||
        state.phase != SubscriptionPhase.ready ||
        access == null ||
        !access.purchasesAvailable ||
        access.effectiveTier(_now()) != SubscriptionTier.free ||
        !state.offerings.contains(offering) ||
        offering.tier != SubscriptionTier.plus) {
      return;
    }
    await _transact(uid, () => _repository.purchase(uid, offering));
  }

  Future<void> showPaywall() async {
    final uid = state.uid;
    final repository = _repository;
    if (isClosed ||
        uid == null ||
        state.phase != SubscriptionPhase.ready ||
        state.access?.purchasesAvailable != true ||
        state.access?.effectiveTier(_now()) != SubscriptionTier.free ||
        repository is! HostedSubscriptionRepository) {
      return;
    }
    await _transact(
      uid,
      () => (repository as HostedSubscriptionRepository).presentPaywall(uid),
    );
  }

  Future<void> manageSubscription() async {
    final uid = state.uid;
    final repository = _repository;
    if (isClosed ||
        uid == null ||
        state.phase == SubscriptionPhase.purchasing ||
        repository is! HostedSubscriptionRepository) {
      return;
    }
    await _transact(uid, () async {
      await (repository as HostedSubscriptionRepository).presentCustomerCenter(
        uid,
      );
      return const SubscriptionPurchaseResult(PurchaseDisposition.verifying);
    }, startsPurchase: false);
  }

  /// Restore remains available even when new sales are off, status refresh
  /// failed or a payment is pending: it never buys, and a pending payment
  /// stays pending until the server verifies it (Premium audit P2-6). A
  /// pending or verified purchase is never a client-side grant.
  Future<void> restore() async {
    final uid = state.uid;
    if (isClosed || uid == null || state.phase == SubscriptionPhase.purchasing) {
      return;
    }
    await _transact(uid, () => _repository.restore(uid));
  }

  Future<void> _transact(
    String uid,
    Future<SubscriptionPurchaseResult> Function() action, {
    bool startsPurchase = true,
  }) async {
    final generation = ++_generation;
    final epoch = _sessionEpoch.value;
    emit(SubscriptionState(phase: SubscriptionPhase.purchasing, uid: uid));
    try {
      final result = await action();
      if (!_current(uid, generation, epoch)) return;
      switch (result.disposition) {
        case PurchaseDisposition.refreshed:
          emit(SubscriptionState(phase: SubscriptionPhase.loading, uid: uid));
          await refresh();
        case PurchaseDisposition.canceled:
          _awaitingPurchase = null;
          emit(SubscriptionState(phase: SubscriptionPhase.loading, uid: uid));
          await refresh();
        case PurchaseDisposition.pending:
          _awaitingPurchase = SubscriptionPhase.pending;
          emit(SubscriptionState(phase: SubscriptionPhase.pending, uid: uid));
        case PurchaseDisposition.verifying:
          if (startsPurchase) _awaitingPurchase = SubscriptionPhase.verifying;
          emit(SubscriptionState(phase: SubscriptionPhase.verifying, uid: uid));
          await refresh();
      }
    } on Object {
      if (_current(uid, generation, epoch)) {
        emit(SubscriptionState(phase: SubscriptionPhase.unavailable, uid: uid));
      }
    }
  }

  @override
  Future<void> close() {
    _generation++;
    unawaited(_storeChanges?.cancel());
    _storeChanges = null;
    _repository.clearSession();
    return super.close();
  }
}
