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
    this.lastChecked,
  });

  final DateTime? lastChecked;
  final SubscriptionPhase phase;
  final String? uid;
  final SubscriptionAccess? access;
  final List<SubscriptionOffering> offerings;

  /// Whether the Subscriptions page has anything for this account: Plus can be
  /// bought, or there is a subscription (now or once) or a purchase to restore,
  /// manage or check. False for a Free account that never subscribed while
  /// sales are closed, and until the first status arrives. An unavailable
  /// status may hide a subscription, so it counts.
  bool get hasSubscriptionPage => switch (phase) {
    SubscriptionPhase.signedOut || SubscriptionPhase.loading => false,
    SubscriptionPhase.ready =>
      access?.purchasesAvailable == true ||
          access?.verification != SubscriptionVerification.noSubscription,
    SubscriptionPhase.purchasing ||
    SubscriptionPhase.verifying ||
    SubscriptionPhase.pending ||
    SubscriptionPhase.unavailable => true,
  };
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
  // Lightweight repositories without a store guard use the local result.
  SubscriptionPhase? _localAttempt;
  SubscriptionPhase? get _awaitingPurchase => switch (_repository) {
    PurchaseAttemptOwner(:final unresolvedPurchase) =>
      switch (unresolvedPurchase) {
        UnresolvedPurchase.pending => SubscriptionPhase.pending,
        UnresolvedPurchase.verifying => SubscriptionPhase.verifying,
        null => null,
      },
    _ => _localAttempt,
  };

  void _unavailable(String uid) {
    _failedAt = _now();
    emit(
      SubscriptionState(
        phase: _awaitingPurchase ?? SubscriptionPhase.unavailable,
        uid: uid,
        lastChecked: _now(),
      ),
    );
  }

  DateTime? _fetchedAt;

  /// When the last check failed; null once one succeeded.
  DateTime? _failedAt;
  Future<void>? _inFlight;
  int? _refreshEpoch;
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
    _localAttempt = null;
    _fetchedAt = null;
    _failedAt = null;
    _inFlight = null;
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
        _unavailable(uid);
        return;
      }
      // Do not load/store prices or expose a purchase action while the server
      // says purchases are disabled. This preserves the coming-soon phase.
      final tier = access.effectiveTier(_now());
      if (tier == SubscriptionTier.plus || tier == SubscriptionTier.premium) {
        _localAttempt = null;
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
      _failedAt = null;
      emit(
        SubscriptionState(
          phase: _awaitingPurchase ?? SubscriptionPhase.ready,
          lastChecked: _fetchedAt,
          uid: uid,
          access: access,
          offerings: List.unmodifiable(offerings),
        ),
      );
    } on Object {
      if (_current(uid, generation, epoch)) {
        _unavailable(uid);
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
          .syncStore(uid)
          .then<void>(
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
        // Not an answer: the next opening, or Try again, asks once more.
        if (!_current(uid, generation, epoch)) return;
        _offeringsRequested = false;
        _emitAgain();
      }
    }();
    late final Future<void> operation;
    operation = future.whenComplete(() {
      if (identical(_offeringsInFlight, operation)) _offeringsInFlight = null;
    });
    return _offeringsInFlight = operation;
  }

  /// [ensureOfferingsLoaded] from a button, with its progress shown.
  Future<void> retryOfferings() {
    final loading = ensureOfferingsLoaded();
    if (isLoadingOfferings) _emitAgain();
    return loading;
  }

  /// The same state, for what a page reads beside it ([isLoadingOfferings]).
  void _emitAgain() => emit(
    SubscriptionState(
      phase: state.phase,
      uid: state.uid,
      access: state.access,
      offerings: state.offerings,
      lastChecked: state.lastChecked,
    ),
  );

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
  ///
  /// After a failed check it waits [retryAfter] before it asks again. A caller
  /// that runs on every change of [state] needs that: a failure is a change
  /// too, so without it one failure would ask again at once, without end.
  Future<void> refreshIfStale({
    Duration maxAge = const Duration(minutes: 10),
    Duration retryAfter = Duration.zero,
  }) {
    final running = _inFlight;
    if (running != null && _refreshEpoch == _sessionEpoch.value) return running;
    final fetched = _fetchedAt;
    final failed = _failedAt;
    if (failed != null && _now().difference(failed).abs() < retryAfter) {
      return Future.value();
    }
    if (isClosed ||
        state.uid == null ||
        state.phase == SubscriptionPhase.loading ||
        state.phase == SubscriptionPhase.purchasing ||
        (fetched != null && _now().difference(fetched) < maxAge)) {
      return Future.value();
    }
    _refreshEpoch = _sessionEpoch.value;
    late final Future<void> operation;
    operation = refresh().whenComplete(() {
      if (identical(_inFlight, operation)) _inFlight = null;
    });
    return _inFlight = operation;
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
      await (repository as HostedSubscriptionRepository).openStoreSubscriptions(
        uid,
      );
      return const SubscriptionPurchaseResult(PurchaseDisposition.refreshed);
    }, startsPurchase: false);
  }

  /// Restore remains available even when new sales are off, status refresh
  /// failed or a payment is pending: it never buys, and a pending payment
  /// stays pending until the server verifies it (Premium audit P2-6). A
  /// pending or verified purchase is never a client-side grant.
  Future<void> restore() async {
    final uid = state.uid;
    if (isClosed ||
        uid == null ||
        state.phase == SubscriptionPhase.purchasing) {
      return;
    }
    await _transact(uid, () => _repository.restore(uid), startsPurchase: false);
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
      if (_repository is! PurchaseAttemptOwner) {
        switch (result.disposition) {
          case PurchaseDisposition.canceled:
            if (startsPurchase) _localAttempt = null;
          case PurchaseDisposition.pending:
            _localAttempt = SubscriptionPhase.pending;
          case PurchaseDisposition.verifying:
            _localAttempt ??= SubscriptionPhase.verifying;
          case PurchaseDisposition.refreshed:
            break;
        }
      }
      emit(
        SubscriptionState(
          phase: _awaitingPurchase ?? SubscriptionPhase.loading,
          uid: uid,
        ),
      );
      await refresh();
    } on Object {
      if (_current(uid, generation, epoch)) {
        if (startsPurchase && _repository is! PurchaseAttemptOwner) {
          _localAttempt = SubscriptionPhase.verifying;
        }
        _unavailable(uid);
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
