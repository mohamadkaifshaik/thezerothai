import 'dart:async';

import '../features/premium/data/connect_subscription_status_source.dart';
import '../features/premium/data/purchase_gateway_factory.dart'
    if (dart.library.io) '../features/premium/data/purchase_gateway_factory_io.dart';
import '../features/premium/data/server_subscription_repository.dart';

import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../features/articles/data/rpc_articles_repository.dart';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'package:uuid/uuid.dart';

import '../core/router/app_router.dart';
import '../core/platform/app_session_marker.dart';
import '../core/crypto/crypto_engine.dart';
import '../core/crypto/crypto_engine_factory.dart';
import '../core/crypto/guarded_crypto_engine.dart';
import '../core/network/api_client.dart';
import '../core/network/network_type_service.dart';
import '../core/vault/cipher/vault_cipher.dart';
import '../core/vault/vault_markers.dart';
import '../core/vault/open/vault_open.dart' as vault_open;
import '../core/vault/owner/vault_owner.dart';
import '../core/vault/vault_session.dart';
import '../core/vault/vault_status.dart' show E2eeFlag;
import '../features/messages/domain/messaging_feature_flag.dart'
    show
        kFeatureAndroidPushPreview,
        kFeatureE2eeDm,
        kFeatureKeyPrune,
        e2eeRequiredOf;
import '../core/network/firebase_app_check_token_provider.dart';
import '../core/network/service_paused_cubit.dart';
import '../core/session/public_id_transition.dart';
import '../core/share/share_links.dart';
import '../core/storage/cache_database_open.dart';
import '../core/telemetry/telemetry_bootstrap.dart';
import '../core/telemetry/telemetry_consent_store.dart';
import '../core/telemetry/telemetry_device_forget.dart';
import '../core/telemetry/telemetry_inputs.dart';
import '../core/telemetry/usage_reporter.dart';
import '../features/account/data/account_repository.dart';
import '../features/account/domain/password_change_session_end.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_event.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/keys/data/keys_repository.dart';
import '../features/keys/domain/device_keys_service.dart';
import '../features/keys/domain/pending_device_removals.dart';
import '../features/engagement/data/bookmarks_repository.dart';
import '../features/engagement/data/engagement_repository.dart';
import '../features/engagement/data/impressions_repository.dart';
import '../features/engagement/domain/impression_tracker.dart';
import '../features/engagement/domain/post_views_feature_flag.dart';
import '../features/location/data/area_catalog_cache.dart';
import '../features/location/data/location_repository.dart';
import '../features/location/domain/location_feature_flag.dart';
import '../features/engagement/data/likes_repository.dart';
import '../features/engagement/data/poll_repository.dart';
import '../features/engagement/domain/bookmarks_feature_flag.dart';
import '../features/beacons/data/beacons_repository.dart';
import '../features/beacons/domain/beacons_feature_flag.dart';
import '../features/creator_insights/data/creator_insights_repository.dart';
import '../features/creator_insights/domain/creator_insights_feature_flag.dart';
import '../features/communities/data/communities_repository.dart';
import '../features/communities/domain/communities_feature_flag.dart';
import '../features/lists/data/home_tabs_repository.dart';
import '../features/lists/data/lists_repository.dart';
import '../features/lists/domain/lists_feature_flag.dart';
import '../features/engagement/domain/engagement_feature_flag.dart';
import '../features/engagement/domain/share_count_feature_flag.dart';
import '../features/engagement/domain/likes_list_feature_flag.dart';
import '../features/graph/data/graph_repository.dart';
import '../features/graph/data/suggestions_repository.dart';
import '../features/media/data/upload/media_repository.dart';
import '../features/media/domain/media_feature_flag.dart';
import '../features/moderation/data/moderation_admin_repository.dart';
import '../features/moderation/data/moderation_repository.dart';
import '../features/moderation/domain/reports_feature_flag.dart';
import '../features/messages/data/messaging_repository.dart';
import '../features/messages/data/messaging_store.dart';
import '../features/messages/domain/e2ee/pipeline/e2ee_pipeline.dart';
import '../core/session/user_ids.dart' show MyUserId;
import '../core/theme/deferred_fonts.dart';
import '../features/search/data/rpc_explore_feed_repository.dart';
import '../features/search/data/search_repository.dart';
import '../features/rankings/data/rankings_repository.dart';
import '../features/stories/data/stories_repository.dart';
import '../features/notifications/data/message_preview_setting.dart';
import '../features/notifications/data/local_message_notifier.dart';
import '../features/notifications/data/notifications_repository.dart';
import '../features/notifications/data/notifications_store.dart';
import '../features/notifications/data/push_messaging.dart';
import 'groups_wiring.dart';
import '../features/messages/domain/e2ee/search/message_index.dart';
import '../features/messages/domain/message_search.dart'
    show kFeatureMessageSearch;
import 'chat_media_wiring.dart';
import 'message_history_wiring.dart';
import 'message_index_wiring.dart';
import '../features/notifications/domain/notifications_feature_flag.dart';
import '../features/notifications/presentation/bloc/push_cubit.dart';
import '../features/notifications/presentation/bloc/unread_badge_cubit.dart';
import '../features/onboarding/data/profile_photo_saver.dart';
import '../features/onboarding/data/identity_repository.dart';
import '../features/onboarding/data/onboarding_step_store.dart';
import '../core/widgets/states/privacy_policy_link.dart' show staticPagesOrigin;
import '../features/settings/data/own_privacy_store.dart';
import '../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../features/onboarding/presentation/bloc/onboarding_event.dart';
import '../features/onboarding/presentation/bloc/onboarding_state.dart';
import '../features/posts/data/posts_repository.dart';
import '../features/posts/domain/composer_attachment_rules.dart'
    show kFeatureGif;
import '../features/posts/domain/reply_audience.dart'
    show kFeatureReplyAudience;
import '../features/timeline/data/timeline_repository.dart';
import '../features/timeline/data/timeline_store.dart';
import '../features/timeline/domain/feed_key.dart';
import '../firebase_options.dart' as dev_firebase;
import '../firebase_options_prod.dart' as prod_firebase;
import 'app_check_setup.dart';
import 'app_config.dart';
import 'firebase_env_options.dart';
import 'background_push.dart';
import 'auth_emulator.dart';
import 'emulator_session.dart';
import 'app_widget.dart';
import 'e2ee_wiring.dart';
import 'restored_session.dart';
import 'session_encryption_device.dart';
import 'session_wiring.dart';
import 'speech_wiring.dart';
import 'startup_shell.dart';
import 'web_auth_domain.dart';

/// Entry point for every flavor/target. Initializes Firebase + App Check,
/// wires the API client and repositories, bridges `AuthBloc` state into
/// `OnboardingBloc`, and runs the app — or a friendly error screen if the
/// build's dart-defines are invalid. The Firebase project is chosen by
/// `--dart-define=FIREBASE_ENV=dev|prod` (default dev).
final _log = Logger('bootstrap');

/// The Firebase project (and, on web, the app name) of emulator builds.
const _emulatorProjectId = 'demo-dzeroth-local';

Future<Widget> bootstrap(
  StartupSteps steps, {
  required VoidCallback onUsableRoute,
}) async {
  // Log records reach the console in debug builds only: release builds keep
  // the console clean (nothing is printed, nothing is collected).
  if (kDebugMode) {
    Logger.root.onRecord.listen(
      (r) => debugPrint('${r.level.name} ${r.loggerName}: ${r.message}'),
    );
  }

  // StartupShell handles permanent configuration failures without exposing
  // the underlying build values.
  final config = AppConfig.fromEnvironment();
  staticPagesOrigin = config.shareOrigin;

  // Firebase first: the auth SDK restores the signed-in uid, and the local
  // cache is claimed for that uid before anything is built on it. With the
  // emulators on web, a saved sign-in would be checked against production
  // before the Auth emulator is set up: forget it first.
  if (config.useEmulators) {
    await steps.run(
      StartupStage.emulator,
      () => forgetSavedEmulatorSession(_emulatorProjectId),
    );
  }
  final firebaseApp = await steps.run(
    StartupStage.firebase,
    () => Firebase.initializeApp(
      demoProjectId: config.useEmulators ? _emulatorProjectId : null,
      options: config.useEmulators
          ? null
          : withWebAuthDomain(
              firebaseOptionsFor(config.firebaseEnv),
              isWeb: kIsWeb,
            ),
    ),
  );
  // Start App Check activation immediately after Firebase.initializeApp so it
  // overlaps session restore, DB open, and telemetry, and await it lazily on
  // the first RPC via FirebaseAppCheckTokenProvider rather than blocking runApp.
  final appCheck = resolveAppCheckAttestation(
    useEmulators: config.useEmulators,
    isWeb: kIsWeb,
    debugMode: kDebugMode,
    firebaseEnv: config.firebaseEnv,
    debugToken: config.appCheckDebugToken,
    storeInstall: config.appCheckStoreInstall,
    recaptchaSiteKey: config.recaptchaSiteKey,
  );
  final appCheckReady = activateAppCheck(appCheck, config);
  final firebaseAuth = fb_auth.FirebaseAuth.instanceFor(app: firebaseApp);
  await steps.run(
    StartupStage.authentication,
    () => configureAuthEmulator(
      firebaseAuth,
      config,
      // A physical Android device reaches explicit loopback hosts via adb reverse.
      automaticHostMapping: const String.fromEnvironment('AUTH_EMULATOR_HOST')
          .isEmpty,
    ),
  );
  final authRepository = AuthRepository(
    firebaseAuth: firebaseAuth,
    googleWebClientId: config.googleWebClientId,
    googleIosClientId: switch (config.firebaseEnv) {
      FirebaseEnv.dev => dev_firebase.DefaultFirebaseOptions.ios.iosClientId,
      FirebaseEnv.prod => prod_firebase.DefaultFirebaseOptions.ios.iosClientId,
    },
    appleServiceId: config.appleServiceId,
    appleRedirectUri: config.appleRedirectUri,
    verificationReturnUrl: '${config.shareOrigin}${AppRouter.signInPath}',
    onUnexpectedError: reportUnexpectedError,
  );
  final restoredUid = await readRestoredSession(
    authRepository,
    onWaiting: steps.sessionWaiting,
  );

  // Whose cache is this? (L-4.) Settled before the first cache read: a wipe
  // that the last run missed is done here, for the uid the auth SDK restored
  // (null when nobody is signed in). When the file on disk cannot be opened or
  // written, the app starts on an in-memory cache instead (not kept across
  // restarts; the next launch tries the disk again), reported below. When no
  // sqlite can be used at all (web without `sqlite3.wasm`), it starts on a
  // pure-Dart cache held in memory for this run: same single report.
  // A different SDK user during recovery invalidates the ownership snapshot.
  void checkOwner() {
    if (authRepository.currentUser?.uid != restoredUid) {
      throw StateError('Session changed during startup');
    }
  }

  final cache = await steps.run(StartupStage.storage, () {
    checkOwner();
    return openCacheDatabase(restoredUid: restoredUid);
  }, discard: (cache) => cache.database.close());
  checkOwner();
  final database = cache.database;
  // Start-up DB reads after the claim that fail: reported once telemetry's
  // hooks are installed; start-up goes on without what they would have read.
  final startupErrors = <(Object, StackTrace)>[];

  // While the API is paused, Google's front end answers HTTP 403;
  // the interceptor flips this cubit and the root shows the paused screen.
  final servicePaused = ServicePausedCubit(
    probe: () async {
      final client = http.Client();
      try {
        return await probeServicePaused(client, config.apiBaseUrl);
      } finally {
        client.close();
      }
    },
  );
  // The session every API call is bound to: the auth bloc's user, i.e. the
  // account the app has processed (the auth SDK switches before the app
  // does). Set right after the bloc is built below; until then (and while
  // signed out) calls are not bound, as before.
  AuthBloc? sessionAuth;
  final apiClient = ApiClient(
    baseUrl: config.apiBaseUrl,
    authTokens: authRepository,
    appCheckTokens: appCheck == AppCheckAttestation.off
        ? const NoAppCheckTokenProvider()
        : FirebaseAppCheckTokenProvider(ready: appCheckReady),
    onServicePaused: servicePaused.markPaused,
    sessionUid: () => sessionAuth?.state.user?.uid,
  );
  final identityRepository = IdentityRepository(
    apiClient: apiClient,
    database: database,
  );
  final graphRepository = GraphRepository(
    apiClient: apiClient,
    database: database,
  );

  // Telemetry starts with the decision stored for the restored uid
  // (collection is off by construction until a flag and the person's consent
  // say otherwise). Firebase is already initialized above.
  final telemetryConsent = TelemetryConsentStore(database);
  if (restoredUid != null) {
    await steps.run(StartupStage.consent, () async {
      try {
        await telemetryConsent.load(restoredUid);
      } catch (error, stack) {
        // An unreadable answer is unasked (off).
        startupErrors.add((error, stack));
      }
    });
  }
  checkOwner();
  final telemetry = await steps.run(
    StartupStage.telemetry,
    () => startTelemetry(
      supported: config.useEmulators ? false : null,
      initializeFirebase: () async => checkOwner(),
      installHooks: false,
      restoredUid: () async => restoredUid,
      memory: DatabaseTelemetryFlagMemory(database),
      consent: telemetryConsent,
      lastUid: DatabaseTelemetryLastUidStore(database),
      // On an in-memory cache the stored answers are absent, not "no": the
      // controller keeps unsent reports and the analytics ID.
      transientStorage: cache.inMemory,
    ),
    discard: (controller) {
      controller.onAuthChanged(null);
      return controller.dispose();
    },
  );
  if (authRepository.currentUser?.uid != restoredUid) {
    telemetry.onAuthChanged(null);
    unawaited(telemetry.dispose());
    throw StateError('Session changed during startup');
  }
  installTelemetryErrorHooks(telemetry);
  // The in-memory cache has no stored consent, so collection starts off. The
  // report is held for the session and sent once, the first time crash
  // collecting turns on (Android, opted in again, flag from GetMe); dropped
  // if it never does. The type only leaves the device.
  final fallback = cache.failure;
  if (fallback != null) _log.info('Local cache unavailable: $fallback');
  cache.reportFallback(telemetry.recordWhenCollecting);
  for (final (error, stack) in startupErrors) {
    reportUnexpectedError(error, stack);
  }

  // The encrypted vault (e2ee_dm). Its safety markers live in the cache's
  // device settings: on an in-memory cache, or a web cache on a storage the
  // vault would not accept, they would not outlive this run (or would differ
  // per tab), so no vault opens. An explicit sign-out a killed run left
  // pending is resolved against the restored user only when the auth SDK
  // answered definitively (another user or nobody: that wipe is owed;
  // otherwise the next sign-in or launch resolves it), then owed wipes are
  // finished, before any vault is
  // opened; nothing opens before a user and the flag are known. A null
  // restored user is otherwise a lost session for the vault: nothing wiped.
  // One crypto engine for the vault cipher and the device keys, created on
  // first use (nothing of it starts while e2ee_dm is off).
  final cryptoEngine = GuardedCryptoEngine(create: createCryptoEngine);
  CryptoEngine engine() => cryptoEngine;
  final vaultSession = _buildVaultSession(
    cache: cache,
    engine: engine,
    onUnexpectedError: reportUnexpectedError,
  );
  // An accepted account deletion journals the vault wipe at once.
  authRepository.onAccountDeleted = (uid) =>
      unawaited(vaultSession.noteAccountDeleted(uid));
  unawaited(
    vaultSession.start(restoredUid: restoredUid, restoreDefinitive: true),
  );

  // "Who to follow": one ListSuggestedUsers per
  // 48 h and account (6 h when empty, 24 h after a limit), shared by the Home
  // card and the desktop right column.
  final suggestionsRepository = SuggestionsRepository(
    apiClient: apiClient,
    graphRepository: graphRepository,
    database: database,
    onUnexpectedError: reportUnexpectedError,
  );

  // The push cubit is built before the auth bloc so sign-out can unregister
  // the device while the ID token is still valid; AppWidget gives
  // it the router. It is wired to the notifications repository below.
  late final PushCubit pushCubit;
  // Built below, once the flag gate exists; a failed sign-out (which can
  // only follow a user action) re-registers the device the hook removed.
  late final DeviceKeysService deviceKeys;
  // Plan 5a Task 13: the E2EE message pipeline, built below once the
  // messaging repository exists; null where the vault is not supported.
  late final E2eePipeline? e2eePipeline;
  final authBloc = AuthBloc(
    authRepository: authRepository,
    // One 3 s budget for both: push unregistration and, only when the
    // intent was armed for the signed-in uid, the vault's pending-end marker
    // and key-directory removal before the vault is wiped.
    beforeSignOut: () => pushCubit.unregister(),
    beforeExplicitSignOut: vaultSession.beforeExplicitSignOut,
    onSignOutFailed: (uid) {
      unawaited(vaultSession.explicitSignOutFailed(uid));
      unawaited(deviceKeys.onSignOutFailed(uid));
      final epoch = database.sessionEpoch.value;
      unawaited(
        pushCubit.recoverAfterFailedSignOut(
          isCurrent: () =>
              database.sessionEpoch.allows(epoch) &&
              sessionAuth?.state.user?.uid == uid &&
              authRepository.currentUser?.uid == uid,
        ),
      );
    },
    unknownTimeout: kAuthUnknownTimeout,
    onUnexpectedError: reportUnexpectedError,
  )..add(const AuthSubscriptionRequested());
  sessionAuth = authBloc;
  // Auth audit P1-1: a password change ends the account's other sessions on
  // the server too; a call that could not go out is retried at the next
  // start-up or sign-in of that account.
  final accountRepository = AccountRepository(apiClient: apiClient);
  final passwordSessionEnd = PasswordChangeSessionEnd(
    endOtherSessions: accountRepository.endOtherSessions,
    readSetting: database.readSetting,
    writeSetting: database.writeSetting,
    deleteSetting: database.deleteSetting,
    onUnexpectedError: reportUnexpectedError,
  );
  // A confirmed sign-in and a changed password each give this device a new
  // session on the server: its push registration moves to that one, and a
  // confirmed sign-in continues the session the device already had.
  authRepository.onPasswordChanged = (uid) => passwordSessionEnd
      .afterPasswordChange(uid)
      .whenComplete(() => unawaited(pushCubit.registerAgain()));
  authRepository.onReauthenticated = (signedInAt) {
    unawaited(pushCubit.registerAgain());
    if (signedInAt != null) {
      unawaited(accountRepository.continueSession(signedInAt));
    }
  };
  String? sessionEndRetriedFor;
  // The auth SDK has not reported yet while the status is unknown: that is no
  // sign-out, so the bootstrap decision stands.
  authBloc.stream.listen((state) {
    if (state.status != AuthStatus.unknown) {
      telemetry.onAuthChanged(state.user?.uid);
    }
    final uid = state.isAuthenticated ? state.user?.uid : null;
    if (uid != sessionEndRetriedFor) {
      sessionEndRetriedFor = uid;
      if (uid != null) unawaited(passwordSessionEnd.retryPending(uid));
    }
  });
  final messagePreviews = MessagePreviewSetting();
  void previewsAccount(AuthState state) {
    if (state.status == AuthStatus.unknown) return;
    unawaited(
      messagePreviews.accountIs(state.isAuthenticated ? state.user?.uid : null),
    );
  }

  previewsAccount(authBloc.state);
  authBloc.stream.listen(previewsAccount);
  authBloc.stream
      .where((state) => state.status != AuthStatus.unknown)
      .map((state) => state.user != null)
      .distinct()
      .listen((signedIn) => markAppSession(signedIn: signedIn));
  final onboardingBloc = OnboardingBloc(
    identityRepository: identityRepository,
    stepStore: DatabaseOnboardingStepStore(database),
    savePhoto: profilePhotoSaver(
      identityRepository: identityRepository,
      // Of its own: the bloc has the answer that turns media on before the
      // gate of the shared one does.
      mediaRepository: MediaRepository(
        apiClient: apiClient,
        httpClient: http.Client(),
        isMediaEnabled: () => true,
        onUnexpectedError: reportUnexpectedError,
      ),
      onUnexpectedError: reportUnexpectedError,
    ),
  );
  // Every fresh GetMe re-applies the decision with its flags (0 extra reads).
  onboardingBloc.stream.listen((state) {
    if (state.status == OnboardingStatus.ready) {
      telemetry.onEnabledFeatures(state.enabledFeatures);
      if (!state.flagsPending) {
        unawaited(
          messagePreviews.flagIs(
            on: state.enabledFeatures.contains(kFeatureAndroidPushPreview),
          ),
        );
      }
    }
  });
  // e2ee_dm as GetMe answers it for the signed-in user. Only a ready state
  // whose flags are known decides (flagsPending: not answered yet): until
  // then the answer is unknown, which is NOT off. A failed GetMe never turns
  // a known answer into unknown (the listener below only passes known ones).
  // A sign-out ends the vault through wireAuthSession instead.
  E2eeFlag readE2eeFlag() =>
      knownE2eeFlag(onboardingBloc.state) ?? E2eeFlag.unknown;
  // Bound to the user each state was EMITTED for; when the answer turns the
  // flag on with a vault open, device upkeep resumes at once (the ready hook
  // ran at the sign-in open, before the answer, and found the gate closed).
  // Ticks after the session applied each answer (the encryption status reads
  // `flag` and `mayStart` as plain getters, which change only then).
  final e2eeFlagApplied = ValueNotifier<int>(0);
  wireE2eeFlag(
    states: onboardingBloc.stream,
    uidOf: onboardingBloc.uidOf,
    vaultSession: vaultSession,
    onFlagApplied: () => e2eeFlagApplied.value++,
    // Gate item 29: the device first, the pipeline's start second.
    onFlagOnWithOpenVault: () => unawaited(
      flagTurnedOnWithOpenVault(
        ensureDeviceReady: deviceKeys.ensureReady,
        startPipeline: e2eePipeline?.start,
        onUnexpectedError: reportUnexpectedError,
      ),
    ),
  );

  // E2EE device keys: this install's encryption device in the key directory
  // and its key-package pool. Runs after each vault open (the session hook,
  // outside its queue), on resume and at most hourly; removed from the
  // directory before an explicit wipe. Inert for a user with no vault on this
  // device and e2ee_dm off or unknown (no vault, nothing generated, nothing
  // sent); a device that already exists stays listable and removable with the
  // flag off.
  // One key-directory repository (one flag gate) for the device keys and
  // the message pipeline.
  final keysRepository = KeysRepository(
    apiClient: apiClient,
    gate: buildServiceGate(
      onboardingBloc,
      kFeatureE2eeDm,
      onUnexpectedError: reportUnexpectedError,
    ),
    deviceFacts: () => vaultSession.vaultKnown,
  );
  deviceKeys = DeviceKeysService(
    session: vaultSession,
    repository: keysRepository,
    engine: engine,
    currentUid: () => authBloc.state.user?.uid,
    onUnexpectedError: reportUnexpectedError,
    pruneOn: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureKeyPrune),
    // Auth audit P3-5: an unconfirmed sign-out removal is sent again at the
    // next sign-in of that account on this device.
    pendingRemovals: PendingDeviceRemovals(
      readSetting: database.readSetting,
      writeSetting: database.writeSetting,
      deleteSetting: database.deleteSetting,
    ),
  );
  // The device keys come first among the ready hooks; later pipeline starts
  // register after them.
  vaultSession
    ..addVaultReadyHook(deviceKeys.onVaultReady)
    ..beforeExplicitWipe = deviceKeys.removeThisDevice;
  // Lives as long as the app (the binding keeps it). Gate items 35-37: the
  // engine, one non-confirming vault retry, the device keys, the pipeline;
  // the retry and the pipeline's resume at most once a minute, at once after
  // a real pause, and the retry never for a storage it must not touch (fix
  // wave ruling 3).
  final resumeThrottle = E2eeResumeThrottle(isWeb: kIsWeb);
  vaultSession.status.addListener(
    () => resumeThrottle.noteStatus(vaultSession.status.value),
  );
  // Plan 6 Task 1.B (security H1): a GetMe older than 15 minutes is asked
  // again on resume, so `e2ee_required` reaches an app that was left open.
  final resumeFlags = ResumeFlagsRefresh(onboardingBloc);
  AppLifecycleListener(
    onResume: () {
      resumeFlags.onResume();
      resumeE2ee(
        engineResumed: cryptoEngine.onAppResumed,
        retryVault: vaultSession.retry,
        deviceKeysResumed: deviceKeys.onAppResumed,
        pipelineResumed: e2eePipeline?.onAppResumed,
        throttle: resumeThrottle,
        vaultStatus: () => vaultSession.status.value,
        onUnexpectedError: reportUnexpectedError,
      );
    },
    onPause: () {
      resumeThrottle.notePaused();
      e2eePipeline?.onAppPaused();
    },
  );

  // Posts + timeline: the gate reads `GetMe.enabled_features` via
  // OnboardingBloc (0 extra reads) and remembers FEATURE_DISABLED answers
  // until the next GetMe changes the flag set.
  final postsGate = buildPostsGate(onboardingBloc);
  final timelineStore = TimelineStore(database);
  final postsRepository = PostsRepository(
    apiClient: apiClient,
    store: timelineStore,
    gate: postsGate,
  );
  final articlesRepository = RpcArticlesRepository(
    apiClient: apiClient,
    store: timelineStore,
    gate: postsGate,
    currentUid: () => authRepository.currentUser?.uid,
    isReplyAudienceEnabled: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureReplyAudience),
  );
  // media: gated by `GetMe.enabled_features` containing `media`; the PUT
  // to the signed URL uses its own bare HTTP client (no auth headers).
  final mediaRepository = MediaRepository(
    apiClient: apiClient,
    httpClient: http.Client(),
    isMediaEnabled: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureMedia),
    isGifEnabled: () =>
        onboardingBloc.state.enabledFeatures.contains(kFeatureGif),
    onFeatureDisabled: () =>
        onboardingBloc.add(const OnboardingRefreshRequested()),
    onUnexpectedError: reportUnexpectedError,
  );

  // Notifications and reports: whole-service gates
  // over `GetMe.enabled_features`, 0 RPCs while a flag is off.
  final notificationsGate = buildServiceGate(
    onboardingBloc,
    kFeatureNotifications,
    onUnexpectedError: reportUnexpectedError,
  );
  final reportsGate = buildServiceGate(
    onboardingBloc,
    kFeatureReports,
    onUnexpectedError: reportUnexpectedError,
  );
  // Engagement: likes, reposts and quotes, 0 RPCs while the
  // `engagement` flag is off. A success is also written into the cached
  // feed rows (drift) so a restart keeps the caller's own likes.
  final engagementGate = buildServiceGate(
    onboardingBloc,
    kFeatureEngagement,
    onUnexpectedError: reportUnexpectedError,
  );
  // The share count rides its own gate: a refused RecordPostShare (flag off
  // for the caller) must not switch off likes and reposts.
  final shareCountGate = buildServiceGate(
    onboardingBloc,
    kFeatureShareCount,
    onUnexpectedError: reportUnexpectedError,
  );
  final engagementRepository = EngagementRepository(
    apiClient: apiClient,
    gate: engagementGate,
    shareGate: shareCountGate,
    store: timelineStore,
  );
  // Post views (F1): the viewer's seen posts go out in batches through
  // RecordImpressions behind its own `post_views` gate, 0 RPCs while off.
  final postViewsGate = buildServiceGate(
    onboardingBloc,
    kFeaturePostViews,
    onUnexpectedError: reportUnexpectedError,
  );
  final impressionsRepository = ImpressionsRepository(
    apiClient: apiClient,
    gate: postViewsGate,
  );
  final impressionTracker = ImpressionTracker(
    send: impressionsRepository.record,
    isEnabled: () => impressionsRepository.enabled,
  );
  // Location (chosen area): SetArea and ListAreas behind the `location` gate;
  // the settings read and ClearArea bypass it so a stored area can always be
  // seen and withdrawn. The memo ends with the shared SessionEpoch.
  final locationGate = buildServiceGate(
    onboardingBloc,
    kFeatureLocation,
    onUnexpectedError: reportUnexpectedError,
  );
  final locationRepository = LocationRepository(
    apiClient: apiClient,
    gate: locationGate,
    epoch: database.sessionEpoch,
    catalogCache: DatabaseAreaCatalogCache(database),
  );
  // Polls: VotePoll rides the `engagement` gate (read only: its
  // FEATURE_DISABLED memory is the repository's own, so a refused poll vote
  // never switches off likes).
  final pollRepository = PollRepository(
    apiClient: apiClient,
    gate: engagementGate,
    readPost: postsRepository.getPost,
  );
  // Bookmarks: AddBookmark is gated by the `bookmarks` flag (0
  // RPCs while off); the overlay lives in session memory and ends with the
  // shared SessionEpoch (sign-out).
  final bookmarksGate = buildServiceGate(
    onboardingBloc,
    kFeatureBookmarks,
    onUnexpectedError: reportUnexpectedError,
  );
  final bookmarksRepository = BookmarksRepository(
    apiClient: apiClient,
    gate: bookmarksGate,
    epoch: database.sessionEpoch,
    onUnexpectedError: reportUnexpectedError,
  );
  // The Likes tab of History: ListLikedPosts behind the
  // `likes_list` flag (0 RPCs while off). The gate reports nothing itself: the
  // repository reports unexpected errors, but not UNIMPLEMENTED (a server that
  // has not got the RPC yet), which only hides the tab for a while.
  final likesGate = buildServiceGate(onboardingBloc, kFeatureLikesList);
  final likesRepository = LikesRepository(
    apiClient: apiClient,
    gate: likesGate,
    epoch: database.sessionEpoch,
    onUnexpectedError: reportUnexpectedError,
  );
  // Lists: one gate for ListService and SetHomeTabs LIST tabs (0
  // RPCs while `lists` is off). The pinned tabs ride on every GetMe (0 extra
  // RPCs) and every ListInfo seen refreshes a tab title; both end with the
  // shared SessionEpoch (sign-out).
  final listsGate = buildServiceGate(onboardingBloc, kFeatureLists);
  // Communities: one gate for CommunityService and COMMUNITY Home
  // tabs (0 RPCs while `communities` is off). The caller's own
  // communities are a session cache that ends with the shared SessionEpoch
  // (sign-out).
  final communitiesGate = buildServiceGate(onboardingBloc, kFeatureCommunities);
  final homeTabsRepository = HomeTabsRepository(
    apiClient: apiClient,
    gate: listsGate,
    communitiesGate: communitiesGate,
    epoch: database.sessionEpoch,
  );
  identityRepository.addGetMeListener(
    (response, epoch) =>
        homeTabsRepository.adoptFromMe(response.homeTabs, epoch: epoch),
  );
  final communitiesRepository = CommunitiesRepository(
    apiClient: apiClient,
    gate: communitiesGate,
    epoch: database.sessionEpoch,
    onCommunitySeen: homeTabsRepository.noteCommunityInfo,
  );
  // Plans (beacons): the only `BeaconService` caller, 0 RPCs while `beacons`
  // is off for the caller.
  final beaconsGate = buildServiceGate(onboardingBloc, kFeatureBeacons);
  final beaconsRepository = BeaconsRepository(
    apiClient: apiClient,
    gate: beaconsGate,
  );
  // Creator Studio insights: the only `GetCreatorInsights` caller, 0 RPCs
  // while `creator_insights` is off for the caller.
  final creatorInsightsRepository = CreatorInsightsRepository(
    apiClient: apiClient,
    gate: buildServiceGate(
      onboardingBloc,
      kFeatureCreatorInsights,
      onUnexpectedError: reportUnexpectedError,
    ),
  );
  // Read receipts and DM policy as the server answered (F3, F9), fed
  // before the first GetMe can run.
  final ownPrivacy = OwnPrivacyStore();
  feedOwnPrivacyStore(
    ownPrivacy,
    identityRepository: identityRepository,
    database: database,
  );
  // The list timeline is built just below; a member change forgets the
  // list's cached feed there (a stored since_token would hide the older posts
  // of a member just added).
  late final TimelineRepository timelineRepository;
  final listsRepository = ListsRepository(
    apiClient: apiClient,
    gate: listsGate,
    epoch: database.sessionEpoch,
    onListSeen: homeTabsRepository.noteListInfo,
    onMembersChanged: (listId) =>
        unawaited(timelineRepository.forgetFeed(FeedKey.list(listId))),
  );
  // The list timeline goes through the same `lists` gate and feeds every
  // list header it gets to the lists repository (detail header, Home tab title).
  timelineRepository = TimelineRepository(
    apiClient: apiClient,
    store: timelineStore,
    gate: postsGate,
    listsGate: listsGate,
    onListSeen: listsRepository.noteListInfo,
    communitiesGate: communitiesGate,
    onCommunitySeen: homeTabsRepository.noteCommunityInfo,
  );
  final notificationsRepository = NotificationsRepository(
    apiClient: apiClient,
    store: NotificationsStore(database),
    gate: notificationsGate,
  );
  // Direct messages: the only caller of MessagingService. The
  // screens (onwards) take it from here; sign-out clears its in-flight
  // work and `clearAll` wipes its tables.
  final messagingRepository = MessagingRepository(
    apiClient: apiClient,
    store: MessagingStore(database),
    gate: buildMessagingGate(
      onboardingBloc,
      onUnexpectedError: reportUnexpectedError,
    ),
  );
  keepDraftsInVault(
    vaultSession,
    messagingRepository.outbox,
    onUnexpectedError: reportUnexpectedError,
  );
  final moderationRepository = ModerationRepository(
    apiClient: apiClient,
    gate: reportsGate,
  );
  final moderationAdminRepository = ModerationAdminRepository(
    apiClient: apiClient,
    onUnexpectedError: reportUnexpectedError,
  );
  final unreadBadgeCubit = UnreadBadgeCubit();
  if (!kIsWeb && !config.useEmulators) {
    FirebaseMessaging.onBackgroundMessage(onBackgroundPush);
  }
  pushCubit = PushCubit(
    messaging: FirebasePushMessaging(
      enabled: !config.useEmulators,
      webVapidKey: const String.fromEnvironment('FIREBASE_WEB_VAPID_KEY'),
    ),
    repository: notificationsRepository,
    onUnexpectedError: reportUnexpectedError,
    // Android message notifications: tapped conversations, queued actions and
    // clearing activity notifications (no-op elsewhere).
    notifier: const MethodChannelLocalMessageNotifier(),
  );

  // Plan 5a Task 13: the E2EE message pipeline (one for the app's
  // lifetime), where the vault is supported (e2eeVaultSupported, the one
  // rule _buildVaultSession uses too). Inert for a user with no vault on this
  // device and e2ee_dm off or unknown (the pinned inertness test). Its ready
  // hook runs AFTER the device keys' (registered above, gate item 21), so
  // the device exists first. Task 13b builds the EncryptedMessaging port
  // over it, in e2ee_wiring.dart (this file is near the split size).
  e2eePipeline = e2eeVaultSupported
      ? E2eePipeline(
          session: vaultSession,
          deviceKeys: deviceKeys,
          engine: () => cryptoEngine,
          messaging: messagingRepository,
          keys: keysRepository,
          // The own id as GetMe sent it (null until known); the notes are
          // tagged with the AUTHENTICATED uid (review r1-I2).
          ownUserId: () => onboardingBloc.state.myUserId,
          currentUid: () => authBloc.state.user?.uid,
          publicIdsOff: () => publicIdsKnownOff(onboardingBloc.state),
          // Plan 6 Task 1.B: the port never answers notEncrypted while
          // `e2ee_required` is listed, nor while this session's flag set is
          // unknown or another user's (flags are never persisted: no GetMe
          // answer yet means unknown, which fails closed).
          encryptionRequired: e2eeRequiredOf(
            onboardingBloc,
            signedInUid: () => authBloc.state.user?.uid,
          ),
          onUnexpectedError: reportUnexpectedError,
          // Remover copy (H1 option b): a stored removal that, sent again
          // later, signed every session out signs this device out at once.
          onRemovalSignedOutAll: authRepository.reportRemovalSignedOutAll,
        )
      : null;
  // Handed to AppWidget below (5b Task 14); null where the vault is not
  // supported (the access is then `unsupported`).
  final messageIndex = e2eeVaultSupported ? MessageIndex(vaultSession) : null;
  final encryptedMessaging = encryptedMessagingOver(
    e2eePipeline,
    index: messageIndex,
    // Read receipts follow this account's setting, off while unknown.
    readReceiptsOn: () => ownPrivacy.value?.readReceipts ?? false,
  );
  // Read-only device facts for the screens (forwards only; its one fact of
  // its own, the 24 h `unavailable` rule, lives in the cache database). Built
  // on every platform: on one with no vault the session answers
  // `unsupported`, which is what the access rule keys on.
  final encryptionDevice = SessionEncryptionDevice(
    session: vaultSession,
    deviceKeys: deviceKeys.status,
    engineUnavailable: cryptoEngine.unavailable,
    database: database,
    onUnexpectedError: reportUnexpectedError,
  );
  final networkTypeService = ConnectivityNetworkTypeService();
  final pipeline = e2eePipeline;
  if (pipeline != null) {
    vaultSession.addVaultReadyHook(pipeline.onVaultReady);
    // Gate item 43: the repository's hints.
    messagingRepository
      ..onEncryptedConversation = pipeline.noteEncrypted
      ..onRequestAccepted = pipeline.noteAccepted
      ..onConversationDeleted = pipeline.noteDeleted
      // The rows the app reads from the server anyway are the pipeline's
      // acceptance sightings; a block forgets a held one.
      ..onServerConversationRow = pipeline.noteServerRow
      ..onConversationBlocked = pipeline.noteBlocked
      ..wantsFirstPage = pipeline.wantsFirstPage;
    // Gate item 67: a message push pulls its conversation (welcomes only
    // without one). Lives as long as the app.
    forwardMessagePushes(
      states: pushCubit.stream,
      initial: pushCubit.state,
      onPush: pipeline.onPush,
    );
    // Auto-drain offline encrypted outbox rows whenever connectivity returns.
    forwardConnectivityReconnect(
      onlineChanges: networkTypeService.onlineChanges,
      onReconnect: pipeline.onReconnect,
    );
  }

  // Group chats (flag `groups`): encrypted where the vault is supported. Its
  // vault-ready hook registers after the pipeline's.
  final groupChats = buildGroupChats(
    apiClient: apiClient,
    onboardingBloc: onboardingBloc,
    vaultSession: vaultSession,
    keysRepository: keysRepository,
    engine: engine,
    graph: graphRepository,
    pushCubit: pushCubit,
    vaultSupported: e2eeVaultSupported,
    // `e2ee_required`, fail-closed and tagged with the authenticated uid like
    // the 1:1 pipeline's: no plaintext group write while it applies.
    encryptionRequired: e2eeRequiredOf(
      onboardingBloc,
      signedInUid: () => authBloc.state.user?.uid,
    ),
    onUnexpectedError: reportUnexpectedError,
    onExpiringStored: () => e2eePipeline?.sweepExpiredSoon(),
    hidden: messagingRepository.hiddenInGroups,
    index: messageIndex,
    onlineChanges: networkTypeService.onlineChanges,
    deviceRefused: () => switch (deviceKeys.status.value.phase) {
      DeviceKeysPhase.deviceLimitReached ||
      DeviceKeysPhase.removedElsewhere => true,
      _ => false,
    },
  );

  // The search over the messages on this device: what is new goes into the
  // sealed blocks a while after the vault opens, so the first search need not
  // wait for it.
  if (messageIndex != null) {
    keepMessageIndex(
      messageIndex,
      vaultSession: vaultSession,
      on: () =>
          onboardingBloc.state.enabledFeatures.contains(kFeatureMessageSearch),
    );
  }

  // Encrypted chat images (flag `chat_media`, messaging phase 3.7): only
  // where the vault is supported (photos go only in encrypted chats).
  final chatMedia = e2eeVaultSupported
      ? buildChatMedia(
          apiClient: apiClient,
          onboardingBloc: onboardingBloc,
          vaultSession: vaultSession,
          engine: engine,
          conversations: encryptedMessaging,
          groups: groupChats,
          onlineChanges: networkTypeService.onlineChanges,
          onUnexpectedError: reportUnexpectedError,
        )
      : null;

  // Speech to text on this device (flags `local_*`): voice messages, captions
  // and dictation share one engine. Nothing is loaded before its first use.
  final speech = buildSpeech(
    database: database,
    projectId: firebaseApp.options.projectId,
  );
  final translation = buildTranslation(database: database);
  final chatTranscripts = chatMedia == null
      ? null
      : buildChatTranscripts(
          speech: speech,
          translation: translation,
          images: chatMedia.images,
          vaultSession: vaultSession,
        );

  final messageBackup = e2eeVaultSupported
      ? buildMessageBackup(
          apiClient: apiClient,
          onboardingBloc: onboardingBloc,
          vaultSession: vaultSession,
          engine: engine,
          metered: () => networkTypeService.metered,
          onStored: () => e2eePipeline?.sweepExpiredSoon(),
          onUnexpectedError: reportUnexpectedError,
        )
      : null;
  final messageHistory = e2eeVaultSupported
      ? buildMessageHistory(
          apiClient: apiClient,
          onboardingBloc: onboardingBloc,
          vaultSession: vaultSession,
          keysRepository: keysRepository,
          engine: engine,
          onStored: () => e2eePipeline?.sweepExpiredSoon(),
          onUnexpectedError: reportUnexpectedError,
        )
      : null;

  // `public_ids` appearing or disappearing for the signed-in account: the ids
  // cached so far are of the other kind (wiped once per transition, before the
  // GetMe answer that carries the flag is cached or shown).
  final publicIdTransition = PublicIdTransition(
    database: database,
    wipe: () => wipeIdBearingData(
      database: database,
      timelineRepository: timelineRepository,
      notificationsRepository: notificationsRepository,
      messagingRepository: messagingRepository,
    ),
    onError: reportUnexpectedError,
  );
  identityRepository.flagSetHook = publicIdTransition.onFlagSet;

  // Bridge auth into the session: wipe on sign-out or a change of user, claim
  // the cache for the new user before onboarding starts (L-4).
  final cacheAccess = SessionCacheAccess();
  wireAuthSession(
    restoredUid: restoredUid,
    primeRelationships: graphRepository.primeFromDatabase,
    cacheAccess: cacheAccess,
    authStates: authBloc.stream,
    onboardingBloc: onboardingBloc,
    database: database,
    timelineRepository: timelineRepository,
    notificationsRepository: notificationsRepository,
    messagingRepository: messagingRepository,
    initialUser: authBloc.state.user,
    initialStatus: authBloc.state.status,
    vaultSession: vaultSession,
    readE2eeFlag: readE2eeFlag,
    // Hints remembered for a session that never had a ready vault are
    // dropped here (a closing ready vault drops its own); remembered deletes
    // and owed discards are kept, tagged with their account, only for a
    // lost session (fix wave ruling 7: an explicit end wipes their vault).
    onSessionEnd: (end) => e2eePipeline?.forgetNotes(end),
  );

  // One rate-limit hold per server bucket, so a SearchPeople limit (typeahead,
  // or its daily cap) never holds back posts, trends, the directory or
  // Explore. ExploreFeed shares the SearchPosts bucket on the server, so it
  // takes the `posts` hold.
  final searchHolds = SearchRateLimitHolds();
  final searchRepository = ConnectSearchRepository(
    apiClient: apiClient,
    rateLimitHolds: searchHolds,
    onUnexpectedError: reportUnexpectedError,
  );
  final rankingsRepository = ApiRankingsRepository(apiClient);
  // Full Story (`full_story`): the per-install id the push registration
  // uses is also the vote's device token; the server only keeps a hash of it.
  final storiesRepository = ApiStoriesRepository(
    apiClient,
    deviceToken: () => notificationsRepository.deviceId(
      () => const Uuid().v4().replaceAll('-', ''),
    ),
  );
  final app = AppWidget(
    onUsableRoute: onUsableRoute,
    cacheAccess: cacheAccess,
    publicIdTransition: publicIdTransition,
    authBloc: authBloc,
    onboardingBloc: onboardingBloc,
    identityRepository: identityRepository,
    graphRepository: graphRepository,
    suggestionsRepository: suggestionsRepository,
    accountRepository: accountRepository,
    authRepository: authRepository,
    database: database,
    subscriptionRepository:
        !const bool.fromEnvironment('BILLING_STATUS_ENABLED') &&
            const String.fromEnvironment('REVENUECAT_PUBLIC_API_KEY').isEmpty
        ? null
        : ServerSubscriptionRepository(
            source: ConnectSubscriptionStatusSource(
              api: apiClient,
              currentUid: () => authRepository.currentUser?.uid,
            ),
            gateway: createPlatformPurchaseGateway(),
            sessionEpoch: database.sessionEpoch,
            currentUid: () => authRepository.currentUser?.uid,
          ),
    postsRepository: postsRepository,
    articlesRepository: articlesRepository,
    timelineRepository: timelineRepository,
    postsGate: postsGate,
    mediaRepository: mediaRepository,
    notificationsRepository: notificationsRepository,
    messagingRepository: messagingRepository,
    moderationRepository: moderationRepository,
    moderationAdminRepository: moderationAdminRepository,
    engagementRepository: engagementRepository,
    impressionTracker: impressionTracker,
    pollRepository: pollRepository,
    bookmarksRepository: bookmarksRepository,
    searchRepository: searchRepository,
    rankingsRepository: rankingsRepository,
    storiesRepository: storiesRepository,
    exploreFeedRepository: RpcExploreFeedRepository(
      apiClient: apiClient,
      rateLimitHold: searchHolds.posts,
      onUnexpectedError: reportUnexpectedError,
    ),
    likesRepository: likesRepository,
    listsRepository: listsRepository,
    homeTabsRepository: homeTabsRepository,
    communitiesRepository: communitiesRepository,
    beaconsRepository: beaconsRepository,
    creatorInsightsRepository: creatorInsightsRepository,
    locationRepository: locationRepository,
    pushCubit: pushCubit,
    networkTypeService: networkTypeService,
    telemetryConsent: telemetryConsent,
    unreadBadgeCubit: unreadBadgeCubit,
    servicePausedCubit: servicePaused,
    ownPrivacyStore: ownPrivacy,
    shareLinks: ShareLinks(origin: config.shareOrigin),
    usage: UsageReporter.controller(telemetry),
    telemetryForget: TelemetryDeviceForget.of(
      consent: telemetryConsent,
      controller: telemetry,
    ),
    vaultSession: vaultSession,
    encryptionDevice: encryptionDevice,
    messagePreviews: messagePreviews,
    e2eeFlagApplied: e2eeFlagApplied,
    flagsRefresh: resumeFlags,
    encryptedMessaging: encryptedMessaging,
    groupChats: groupChats,
    chatMedia: chatMedia,
    speech: speech,
    translation: translation,
    chatTranscripts: chatTranscripts,
    messageHistory: messageHistory,
    messageBackup: messageBackup,
  );
  // Photo editor faces load after the first frame, so the web
  // app does not download them before it can draw.
  WidgetsBinding.instance.addPostFrameCallback((_) => startDeferredFonts());
  return app;
}

/// The production [VaultSession]: the real cipher, vault, wiper and key
/// deleter (by alias) and owner; markers in the cache's device settings
/// (persistent only when the cache is on disk and, on the web, on a storage
/// the vault accepts: [vaultMarkersPersistent]; a corrupt marker is
/// reported and ignored); Android and web only; a fresh launch id
/// per process. The crypto engine is created on the first cipher open, so
/// nothing of it starts while `e2ee_dm` is off.
VaultSession _buildVaultSession({
  required OpenedCacheDatabase cache,
  required CryptoEngine Function() engine,
  required UnexpectedErrorReporter onUnexpectedError,
}) {
  return VaultSession(
    openCipher: (uid, {required create}) =>
        openVaultCipher(uid: uid, engine: engine(), create: create),
    openVault: vault_open.openVault,
    wipeVaultFile: vault_open.wipeVaultFileForAlias,
    deleteVaultKey: deleteVaultKeyForAlias,
    createOwner: createVaultOwner,
    markers: DriftVaultMarkers(
      cache.database,
      persistent: vaultMarkersPersistent(
        cacheInMemory: cache.inMemory,
        isWeb: kIsWeb,
        cacheWebStorage: cache.webStorage,
      ),
      onCorrupt: (_) => onUnexpectedError(
        const VaultSessionError('corruptMarker'),
        StackTrace.current,
      ),
    ),
    supported: e2eeVaultSupported,
    launchId: const Uuid().v4(),
    onUnexpectedError: onUnexpectedError,
  );
}
