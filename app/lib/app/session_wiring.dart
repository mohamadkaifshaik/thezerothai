import 'dart:async';

import 'package:flutter/foundation.dart'
    show ChangeNotifier, FlutterError, FlutterErrorDetails, VoidCallback;
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../core/feature_flags/service_feature_gate.dart';
import '../core/storage/app_database.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart' show E2eeFlag;
import '../features/auth/domain/app_user.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/messages/data/draft_keeper.dart';
import '../features/messages/data/message_outbox.dart';
import '../features/messages/data/messaging_repository.dart';
import '../features/messages/domain/e2ee/drafts/vault_drafts.dart';
import '../features/messages/domain/messaging_feature_gate.dart';
import '../features/messages/domain/messaging_feature_flag.dart';
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../features/onboarding/presentation/bloc/onboarding_event.dart';
import '../features/onboarding/presentation/bloc/onboarding_state.dart';
import '../features/posts/domain/posts_feature_flag.dart';
import '../features/premium/domain/subscription_models.dart';
import '../features/premium/presentation/bloc/subscription_cubit.dart';
import '../features/notifications/data/notifications_repository.dart';
import '../features/timeline/data/timeline_repository.dart';

/// Resets [gate] on every fresh `GetMe` answer
/// ([OnboardingBloc.flagsGeneration] moved), so a remembered FEATURE_DISABLED
/// can never stick for the session, and only then: any other state change
/// (a follow-request count, a profile edit) keeps what the server said
/// (security L-new-1; the flag-set instance cannot tell the two apart, the
/// freezed getter wraps it on every read).
void _wireGateReset(OnboardingBloc onboardingBloc, ServiceFeatureGate gate) {
  var last = onboardingBloc.flagsGeneration;
  onboardingBloc.stream.listen((_) {
    final generation = onboardingBloc.flagsGeneration;
    if (generation != last) {
      last = generation;
      gate.reset();
    }
  });
}

/// Builds the posts flag gate wired to [onboardingBloc]:
///
/// - enabled iff `GetMe.enabled_features` contains `posts`;
/// - FEATURE_DISABLED with no feature named dispatches
///   [OnboardingRefreshRequested], so a fresh `GetMe` decides;
/// - every successful `GetMe` (it moves [OnboardingBloc.flagsGeneration] and
///   always emits, also for an answer equal to the last one) resets what
///   earlier FEATURE_DISABLED answers taught the gate, so a whole-service
///   disable can never stick for the session.
PostsFeatureGate buildPostsGate(OnboardingBloc onboardingBloc) {
  final gate = PostsFeatureGate(
    isPostsEnabled: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeaturePosts),
    onWholeServiceDisabled: () =>
        onboardingBloc.add(const OnboardingRefreshRequested()),
  );
  _wireGateReset(onboardingBloc, gate);
  return gate;
}

/// Builds the gate of one whole-service flag ([flagName]: `notifications`,
/// `reports`) wired to [onboardingBloc], the same way [buildPostsGate] is:
///
/// - enabled iff `GetMe.enabled_features` contains [flagName];
/// - FEATURE_DISABLED dispatches [OnboardingRefreshRequested];
/// - every fresh `GetMe` resets what earlier FEATURE_DISABLED answers taught.
ServiceFeatureGate buildServiceGate(
  OnboardingBloc onboardingBloc,
  String flagName, {
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  final gate = ServiceFeatureGate(
    isEnabled: () => onboardingBloc.state.enabledFeatures.contains(flagName),
    onDisabledByServer: () =>
        onboardingBloc.add(const OnboardingRefreshRequested()),
    onUnexpectedError: onUnexpectedError,
  );
  _wireGateReset(onboardingBloc, gate);
  return gate;
}

/// Builds the `messaging` gate wired to [onboardingBloc]:
/// [MessagingFeatureGate.run] (SendMessage, AcceptMessageRequest) needs
/// `messaging` in `GetMe.enabled_features`; [MessagingFeatureGate.runRead]
/// (the other four RPCs) needs only "not globally off", which the server
/// decides. FEATURE_DISABLED dispatches [OnboardingRefreshRequested] and every
/// fresh `GetMe` resets what earlier answers taught, as for the other gates.
MessagingFeatureGate buildMessagingGate(
  OnboardingBloc onboardingBloc, {
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  final gate = MessagingFeatureGate(
    isMessagingEnabled: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureMessaging),
    onDisabledByServer: () =>
        onboardingBloc.add(const OnboardingRefreshRequested()),
    onUnexpectedError: onUnexpectedError,
  );
  _wireGateReset(onboardingBloc, gate);
  return gate;
}

/// How old the last answered `GetMe` may be when the app comes back to the
/// foreground before it is asked again ([ResumeFlagsRefresh]).
const kResumeFlagsMaxAge = Duration(minutes: 15);

/// How often a shown encryption claim checks [ResumeFlagsRefresh.
/// refreshIfStale] while the app is in the foreground (Plan 6 PR 6-6 fix
/// round 1, security M1). The check itself makes no call unless the last
/// `GetMe` is [kResumeFlagsMaxAge] old. A short tick keeps the stale window at
/// about 16 minutes; a 15-minute tick could leave it near 30.
const kClaimFlagsCheckEvery = Duration(minutes: 1);

/// The encryption claim is hidden while the last SUCCESSFUL `GetMe` is older
/// than this (Plan 6 PR 6-6, security L2: twice [kResumeFlagsMaxAge], so one
/// missed refresh while offline is tolerated, two are not).
const kClaimFlagsMaxAge = Duration(minutes: 30);

/// Plan 6 Task 1.B (security review H1): an app left open keeps the flag set
/// of its last `GetMe`, so `e2ee_required` turned on for this user would not
/// reach it until something else refreshed. On resume, when the last answered
/// `GetMe` (or the last refresh this asked for) is [kResumeFlagsMaxAge] old
/// or older, one [OnboardingRefreshRequested] is dispatched. In memory only;
/// [now] is injectable for tests. Signed out: nothing.
class ResumeFlagsRefresh {
  ResumeFlagsRefresh(
    OnboardingBloc onboardingBloc, {
    DateTime Function() now = DateTime.now,
  }) : _onboarding = onboardingBloc,
       _now = now,
       _last = now(),
       _lastAnswer = now(),
       _seen = onboardingBloc.flagsGeneration {
    // Only a GetMe answer restarts the clock ([OnboardingBloc.
    // flagsGeneration] moved); any other state change does not (security
    // L-new-1).
    _sub = onboardingBloc.stream.listen((_) {
      final generation = _onboarding.flagsGeneration;
      if (generation == _seen) return;
      _seen = generation;
      _last = _lastAnswer = _now();
    });
  }

  final OnboardingBloc _onboarding;
  final DateTime Function() _now;
  DateTime _last;
  int _seen;

  /// When the last GetMe ANSWER was applied (an ask that failed, for example
  /// offline, does not move it); construction counts as one, since the
  /// claim needs a known flag set of this session anyway.
  DateTime _lastAnswer;

  /// Whether the last successful `GetMe` is older than [maxAge] (Plan 6 PR
  /// 6-6, security L2: a claim kept on while offline is hidden after
  /// [kClaimFlagsMaxAge]).
  bool answerOlderThan(Duration maxAge) {
    final delta = _now().difference(_lastAnswer);
    return delta.isNegative || delta > maxAge;
  }

  late final StreamSubscription<OnboardingState> _sub;

  /// The app came back to the foreground.
  void onResume() => refreshIfStale();

  /// One [OnboardingRefreshRequested] when the last answered `GetMe` (or the
  /// last refresh this asked for) is [kResumeFlagsMaxAge] old or older;
  /// nothing otherwise, and nothing while signed out. Also called while the
  /// encryption claim is shown (Plan 6 PR 6-6 fix round 1, security M1): on
  /// a foreground tick and when the Messages inbox opens, so a claim the
  /// server withdrew is gone within about [kResumeFlagsMaxAge].
  void refreshIfStale() {
    if (_onboarding.currentUid == null) return;
    final now = _now();
    final delta = now.difference(_last);
    if (!delta.isNegative && delta < kResumeFlagsMaxAge) return;
    _last = now;
    _onboarding.add(const OnboardingRefreshRequested());
  }

  Future<void> dispose() => _sub.cancel();
}

/// How long after a subscription change the profile is asked for once more:
/// the server's tick lookup is cached for 60 s per instance and cannot be
/// invalidated, so the first `GetMe` after the change may still carry the
/// old tick ([SubscriptionProfileRefresh]).
const kTickCacheSettle = Duration(seconds: 65);

/// Your own tick follows your plan: when the signed-in account's verified
/// tier goes from free to paid (a purchase) or from paid to free (a lapse or
/// a refund), [refresh] is called for that account at once and once more
/// after [kTickCacheSettle], so the own profile (and with it the drawer,
/// the account chip and the side card) shows the new tick without waiting
/// for the next stale refresh.
///
/// - Only a definite tier counts (plus or premium is paid, free is free); an
///   uncertain one (unknown, or checked too long ago) and states with no
///   answer (loading, purchasing, verifying) change nothing.
/// - The first definite answer of an account is a starting point, not a
///   change, unless it follows a purchase, a restore or a visit to the
///   subscription manager (the status check before it failed): a paid
///   answer then reloads. A transaction that ends unavailable is over. An
///   answer about another account is ignored.
/// - Signing out, switching accounts and [dispose] cancel a pending second
///   call. One pending call at most: a newer change replaces it.
class SubscriptionProfileRefresh {
  SubscriptionProfileRefresh({
    required Stream<SubscriptionState> states,
    required void Function(String uid) refresh,
    DateTime Function() now = DateTime.now,
  }) : _refresh = refresh,
       _now = now {
    _sub = states.listen(_onState);
  }

  final void Function(String uid) _refresh;
  final DateTime Function() _now;
  late final StreamSubscription<SubscriptionState> _sub;
  String? _uid;
  bool? _paid;
  Timer? _again;

  /// A purchase, a restore or the subscription manager started for [_uid]
  /// since its last definite answer, and has not ended unavailable.
  bool _transacting = false;

  void _onState(SubscriptionState state) {
    final uid = state.uid;
    if (uid != _uid) {
      _again?.cancel();
      _again = null;
      _uid = uid;
      _paid = null;
      _transacting = false;
    }
    if (state.phase == SubscriptionPhase.unavailable) _transacting = false;
    if (state.phase == SubscriptionPhase.purchasing) _transacting = true;
    final access = state.access;
    if (uid == null || access == null || access.uid != uid) return;
    final paid = switch (access.effectiveTier(_now())) {
      SubscriptionTier.plus || SubscriptionTier.premium => true,
      SubscriptionTier.free => false,
      _ => null,
    };
    if (paid == null) return;
    // No earlier answer, but a purchase or restore ran: it was not paid.
    final before = _paid ?? (_transacting ? false : null);
    _paid = paid;
    _transacting = false;
    if (before == null || before == paid) return;
    _refresh(uid);
    _again?.cancel();
    _again = Timer(kTickCacheSettle, () {
      _again = null;
      if (_uid == uid) _refresh(uid);
    });
  }

  Future<void> dispose() {
    _again?.cancel();
    _again = null;
    return _sub.cancel();
  }
}

/// Reports an unexpected (non-user) error. One shared hook, wired from
/// bootstrap into every cubit that wants non-fatal reports. It goes through
/// [FlutterError.reportError], which reaches [FlutterError.onError]: the single
/// sink installed by `installTelemetryErrorHooks` (core/telemetry), which
/// records only while collecting is on. Never call a crash reporter from here.
typedef UnexpectedErrorReporter = void Function(Object error, StackTrace stack);

void reportUnexpectedError(Object error, StackTrace stack) {
  FlutterError.reportError(
    FlutterErrorDetails(exception: error, stack: stack, library: 'dzeroth'),
  );
}

void _endSessionSync({
  required AppDatabase database,
  required TimelineRepository timelineRepository,
  NotificationsRepository? notificationsRepository,
  MessagingRepository? messagingRepository,
}) {
  // Ends the shared SessionEpoch and forgets in-flight and queued timeline
  // work (a new user must never be handed the old user's future).
  // End the epoch here directly, so a wipe path can never leave graph and
  // identity writes unguarded; clearSession then drops the timeline's
  // in-flight maps (it ends the epoch again, which is harmless).
  database.sessionEpoch.end();
  timelineRepository.clearSession();
  notificationsRepository?.clearSession();
  messagingRepository?.clearSession();
}

/// Sign-out: end the shared session epoch first (timeline, graph and
/// identity writes of in-flight requests are then dropped) and clear the
/// timeline's in-memory work, then wipe the
/// local cache in one transaction, so nothing of the previous user survives
/// or is written back (privacy: the privacy rule).
Future<void> wipeSessionData({
  required AppDatabase database,
  required TimelineRepository timelineRepository,
  NotificationsRepository? notificationsRepository,
  MessagingRepository? messagingRepository,
}) async {
  _endSessionSync(
    database: database,
    timelineRepository: timelineRepository,
    notificationsRepository: notificationsRepository,
    messagingRepository: messagingRepository,
  );
  await database.clearAll();
}

/// Whether [s] carries a known flag set: ready, and this session's GetMe
/// answered (not a cached profile's flags). The one "known" rule for every
/// flag read off the onboarding state (Plan 5a Task 13 fix wave, ruling 11
/// N6: `e2ee_dm` here, `public_ids` in `publicIdsKnownOff`).
bool flagsKnown(OnboardingState s) =>
    s.status == OnboardingStatus.ready && !s.flagsPending;

/// The `e2ee_dm` answer a ready, fully answered state carries; null until
/// then (flags pending, not ready): no answer is not "off".
E2eeFlag? knownE2eeFlag(OnboardingState s) {
  if (!flagsKnown(s)) return null;
  return s.enabledFeatures.contains(kFeatureE2eeDm)
      ? E2eeFlag.on
      : E2eeFlag.off;
}

/// [onFlagApplied] runs after EVERY forwarded answer has been applied by the
/// session (fix round F), also when it changed nothing.
///
/// Forwards each KNOWN `e2ee_dm` answer to [vaultSession] for the user the
/// state was emitted for ([uidOf]; ignored by the session when that user is
/// not its user when it runs). A failed GetMe never turns a known answer into
/// unknown (only known answers are forwarded). When the forwarded answer
/// CHANGED to `on` for that user (the first known answer `on` counts as a
/// change) and the session has an open vault afterwards,
/// [onFlagOnWithOpenVault] runs (device upkeep resumes without waiting for a
/// tick); a repeated `on` does not run it again (its own throttle counts only
/// successes, so every repeat would start another run while offline). The
/// ready hooks are NOT run again.
StreamSubscription<OnboardingState> wireE2eeFlag({
  required Stream<OnboardingState> states,
  required String? Function(OnboardingState state) uidOf,
  required VaultSession vaultSession,
  required void Function() onFlagOnWithOpenVault,
  void Function()? onFlagApplied,
}) {
  String? lastUid;
  E2eeFlag? lastAnswer;
  return states.listen((state) {
    // Any state of another user (or of none: signed out) forgets the last
    // answer, so a user who leaves and returns gets a first answer again.
    final uid = uidOf(state);
    if (uid != lastUid) {
      lastUid = uid;
      lastAnswer = null;
    }
    final answer = knownE2eeFlag(state);
    if (answer == null) return;
    final turnedOn = answer == E2eeFlag.on && lastAnswer != E2eeFlag.on;
    lastAnswer = answer;
    unawaited(
      vaultSession.onFlagChanged(answer, uid: uid).then((_) {
        // The session now holds the new answer (`flag`, `mayStart`): whoever
        // reads them as plain getters (the encryption status) re-reads them.
        onFlagApplied?.call();
        if (turnedOn && vaultSession.vault != null) {
          onFlagOnWithOpenVault();
        }
      }),
    );
  });
}

/// The auth SDK can switch accounts before the serialized cache work finishes.
/// Only the session bridge can publish an owner or install a retry.
class SessionCacheAccess extends ChangeNotifier {
  String? _owner;
  VoidCallback? _retry;

  bool allows(String uid) => _owner == uid;
  VoidCallback? get retry => _retry;

  void _update({String? owner, VoidCallback? retry}) {
    _owner = owner;
    _retry = retry;
    notifyListeners();
  }
}

/// Bridges auth state into the session (L-4): OnboardingBloc reacts to
/// sign-in/sign-out but never talks to AuthBloc directly (the two features stay
/// decoupled).
///
/// - A user going to null or to a different uid (a direct A to B switch counts)
///   dispatches [OnboardingUserSignedOut], ends the session epoch and wipes the
///   cache ([wipeSessionData]), and calls the optional [onSignedOut], then
///   the optional [onSessionEnd] with the same end the vault gets (Plan 5a
///   Task 13 fix wave, ruling 7: the pipeline keeps a delete only for
///   [SessionEnd.sessionLost]). The
///   in-memory caches are not reset here: `AppWidget` runs the one
///   `AccountSessionReset` for a sign-out and for a switch.
/// - A new uid claims the cache ([AppDatabase.claimCacheFor]: owner stamp, wipe
///   when it is another user's or unstamped) and only then dispatches
///   [OnboardingUserAuthenticated], so nothing reads the cache before it is the
///   user's own.
/// - [OnboardingUserAuthenticated] is dispatched exactly once each time the
///   status enters [AuthStatus.authenticated]: for a new uid, and for the same
///   uid coming from another status (an email/password user who just verified
///   goes needsEmailVerification to authenticated without a uid change).
///   Re-emits that keep the status (isSubmitting, a failure, a reload) do not
///   dispatch again.
/// - Every cache step is chained after the previous one, so a sign-in never
///   overtakes the sign-out wipe before it. A failed step is reported and the
///   chain goes on. A failed claim keeps access closed until a retry succeeds.
///
/// - The encrypted vault ([vaultSession], optional) follows the same
///   transitions on its own queue, never on the cache chain: a user going
///   to null ends that uid's vault session with the state's
///   [AuthState.lastSessionEnd] (an explicit sign-out or account deletion
///   wipes it; anything else keeps it); a direct switch to another uid ends
///   the old one as [SessionEnd.sessionLost] (never explicit); a new uid
///   signs in with [readE2eeFlag]'s current answer, except after a direct
///   switch, where that answer is still the previous user's: it signs in
///   with the flag unknown (no answer yet, not off) and the flag listener
///   starts the vault once the flag is known on; a vault this device
///   already has for the user opens at once. The cache steps above are the
///   same for every reason.
///
/// Recheck [initialUser] because auth may have changed since startup restore.
/// Only the first live session matching [restoredUid] may warm the graph.
/// Returns the subscription to [authStates].
StreamSubscription<AuthState> wireAuthSession({
  required Stream<AuthState> authStates,
  required OnboardingBloc onboardingBloc,
  required AppDatabase database,
  required TimelineRepository timelineRepository,
  void Function()? onSignedOut,
  void Function(SessionEnd end)? onSessionEnd,
  NotificationsRepository? notificationsRepository,
  MessagingRepository? messagingRepository,
  AppUser? initialUser,
  AuthStatus initialStatus = AuthStatus.authenticated,
  SessionCacheAccess? cacheAccess,
  String? restoredUid,
  Future<void> Function()? primeRelationships,
  UnexpectedErrorReporter onUnexpectedError = reportUnexpectedError,
  VaultSession? vaultSession,
  E2eeFlag Function()? readE2eeFlag,
}) {
  var cacheOps = Future<void>.value();
  AppUser? lastUser;
  AuthStatus? lastStatus;

  final access = cacheAccess ?? SessionCacheAccess();
  var warmOwner = initialStatus == AuthStatus.unauthenticated
      ? null
      : restoredUid;
  var generation = 0;

  // The queue recovers from errors. The caller still gets the outcome of
  // its own step, independently of subsequent work on the queue.
  Future<bool> chain(Future<void> Function() step) {
    final result = cacheOps
        .then((_) => step())
        .then(
          (_) => true,
          onError: (Object error, StackTrace stack) {
            onUnexpectedError(error, stack);
            return false;
          },
        );
    cacheOps = result.then<void>((_) {});
    return result;
  }

  void authenticateIfReady() {
    final user = lastUser;
    if (user != null &&
        lastStatus == AuthStatus.authenticated &&
        access.allows(user.uid)) {
      onboardingBloc.add(OnboardingUserAuthenticated(user));
    }
  }

  void claim(String uid, {Future<bool>? inFlight}) {
    final attempt = ++generation;
    final warm = uid == warmOwner;
    warmOwner = null;
    access._update();
    // Time out the caller's wait only. Releasing the queue itself could
    // overlap a wipe with a still-running transaction. Retry reuses it.
    final pending =
        inFlight ??
        chain(() async {
          await database.claimCacheFor(uid);
        });
    var timedOut = false;
    unawaited(
      pending
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              timedOut = true;
              return false;
            },
          )
          .then((claimed) async {
            if (generation != attempt || lastUser?.uid != uid) return;
            if (!claimed) {
              // A plain wipe would leave an unstamped cache. It could also erase
              // this user's queued posts if only the stamp read failed.
              access._update(
                retry: () {
                  if (generation == attempt && lastUser?.uid == uid) {
                    claim(uid, inFlight: timedOut ? pending : null);
                  }
                },
              );
              return;
            }
            // Do not hold the cache queue during this optional read. A newer
            // session can claim its cache even if the old read hasn't returned.
            if (warm && primeRelationships != null) {
              try {
                // Preserve fast warm hits. A slow read can finish in the
                // background under GraphRepository's cache epoch guard.
                await primeRelationships().timeout(
                  const Duration(seconds: 1),
                  onTimeout: () {},
                );
              } catch (error, stack) {
                onUnexpectedError(error, stack);
              }
              if (generation != attempt || lastUser?.uid != uid) return;
            }
            access._update(owner: uid);
            authenticateIfReady();
          }),
    );
  }

  // [switched]: a direct switch from another user. The flag read now is the
  // previous user's (GetMe has not answered for this one), so it is passed
  // as unknown (not off: no answer yet) and the flag listener starts the
  // vault once this user's flags are known. A vault this device already has
  // for the user opens at once, whatever the flag says.
  void vaultSignedIn(String uid, {bool switched = false}) => unawaited(
    vaultSession?.onSignedIn(
      uid,
      flag: switched
          ? E2eeFlag.unknown
          : (readE2eeFlag?.call() ?? E2eeFlag.unknown),
    ),
  );

  if (initialUser != null) {
    lastUser = initialUser;
    lastStatus = initialStatus;
    claim(initialUser.uid);
    vaultSignedIn(initialUser.uid);
  }
  // Cancelling the subscription must also retire already queued claims,
  // warm-up continuations and retry callbacks.
  return Stream<AuthState>.multi((controller) {
    final source = authStates.listen(
      controller.addSync,
      onError: controller.addErrorSync,
      onDone: controller.closeSync,
    );
    controller.onPause = source.pause;
    controller.onResume = source.resume;
    controller.onCancel = () {
      generation++;
      return source.cancel();
    };
  }).listen((state) {
    final user = state.user;
    if (state.status == AuthStatus.unauthenticated) warmOwner = null;
    final previous = lastUser;
    final previousStatus = lastStatus;
    lastUser = user;
    lastStatus = state.status;
    if (previous != null && (user == null || user.uid != previous.uid)) {
      // Only a transition to no user can be explicit; a switch never is.
      final end = user == null
          ? state.lastSessionEnd ?? SessionEnd.sessionLost
          : SessionEnd.sessionLost;
      unawaited(vaultSession?.onSessionEnded(previous.uid, end));
      onboardingBloc.add(const OnboardingUserSignedOut());
      // Privacy: the privacy rule. The epoch and in-memory session state end
      // immediately (late writes of the old session are dropped), while the
      // async DB clear runs lazily in the cache queue so it never overlaps an
      // earlier claimCacheFor or leaks an unhandled rejection.
      _endSessionSync(
        database: database,
        timelineRepository: timelineRepository,
        notificationsRepository: notificationsRepository,
        messagingRepository: messagingRepository,
      );
      generation++;
      if (user == null) access._update();
      unawaited(chain(database.clearAll));
      onSignedOut?.call();
      onSessionEnd?.call(end);
    }
    if (user != null && user.uid != previous?.uid) {
      final uid = user.uid;
      vaultSignedIn(uid, switched: previous != null);
      claim(uid);
    } else if (user != null &&
        state.status == AuthStatus.authenticated &&
        previousStatus != AuthStatus.authenticated) {
      // If verification overtakes the claim, its completion handles this.
      authenticateIfReady();
    }
  });
}

/// `public_ids` flipped for the signed-in account (`PublicIdTransition`): the
/// cached ids are of the other kind. Clears the id-bearing disk cache
/// ([AppDatabase.clearIdBearingCache]) and the in-memory state of the
/// timeline, notifications and messaging repositories (unsent messages of
/// threads that do not exist yet are dropped: their key is a recipient id), so
/// the next load refetches. Not a sign-out: the session epoch is not ended
/// (writes of requests started before are invalidated by the caller), drafts
/// and unsent posts stay.
Future<void> wipeIdBearingData({
  required AppDatabase database,
  required TimelineRepository timelineRepository,
  NotificationsRepository? notificationsRepository,
  MessagingRepository? messagingRepository,
}) async {
  timelineRepository.forgetIdKinds();
  notificationsRepository?.forgetIdKinds();
  messagingRepository?.forgetIdKinds();
  await database.clearIdBearingCache();
}

/// Keeps composer drafts in the vault for the app's lifetime (P0.4): read at
/// each open of the vault, written shortly after each change and at once when
/// the app goes to the background, where the system may end it.
void keepDraftsInVault(
  VaultSession session,
  MessageOutbox outbox, {
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) {
  final keeper = DraftKeeper(
    drafts: VaultDrafts(session, isPerson: MessageOutbox.isDraftScope),
    outbox: outbox,
    onUnexpectedError: onUnexpectedError,
  );
  session.addVaultReadyHook((_) => keeper.load());
  AppLifecycleListener(
    onInactive: () => unawaited(keeper.flush()),
    onPause: () => unawaited(keeper.flush()),
  );
}
