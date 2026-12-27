import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/crypto/crypto_engine.dart';
import '../core/crypto/crypto_engine_factory.dart';
import '../core/network/api_client.dart';
import '../core/network/auth_token_provider.dart';
import '../core/network/firebase_app_check_token_provider.dart';
import '../core/vault/cipher/vault_cipher.dart';
import '../core/vault/open/vault_open.dart';
import '../features/messages/domain/e2ee/push_preview.dart';
import '../features/notifications/data/background_message_handler.dart';
import '../features/notifications/data/local_message_notifier.dart';
import '../features/notifications/data/message_preview_setting.dart';
import '../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'app_check_setup.dart';
import 'app_config.dart';
import 'firebase_env_options.dart';

/// The FCM handler for a push that arrives while the app is not on screen
/// (`FirebaseMessaging.onBackgroundMessage`). Android runs it in an isolate of
/// its own, on an engine with no activity, whether or not the app is alive.
@pragma('vm:entry-point')
Future<void> onBackgroundPush(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      final config = AppConfig.fromEnvironment();
      await Firebase.initializeApp(
        options: config.useEmulators
            ? null
            : firebaseOptionsFor(config.firebaseEnv),
      );
    }
  } on Object catch (_) {
    // Already there, or no Firebase (an emulator run).
  }
  await handleBackgroundMessageData(
    message.data,
    notifier: const MethodChannelLocalMessageNotifier(),
    decryptPreview: _preview,
  );
}

/// The text to show, or null for a plain "New message": unless this account
/// asked for it on this device ([MessagePreviewSetting]) nothing is fetched
/// and nothing is opened.
Future<DecryptedPushPreview?> _preview(
  String conversationId,
  String messageId,
) async {
  final uid = fb_auth.FirebaseAuth.instance.currentUser?.uid;
  final wanted = await const MessagePreviewStore().read();
  if (uid == null || wanted == null || wanted != vaultKeyAlias(uid)) {
    return null;
  }
  final preview = await PushPreviewResolver(
    newest: (id) => _client(uid).messaging
        .listMessages(pb.ListMessagesRequest(conversationId: id, pageSize: 10)),
    openVault: () async => openVaultReadOnly(
      uid: uid,
      cipher: await openVaultCipher(uid: uid, engine: _engine, create: false),
    ),
    engine: () => _engine,
  ).resolve(conversationId, messageId);
  return preview == null
      ? null
      : DecryptedPushPreview(
          senderName: preview.senderName,
          preview: preview.text,
          timestampMs: preview.timestampMs,
        );
}

/// Kept while the isolate lives: Android reuses it for the next push.
final CryptoEngine _engine = createCryptoEngine();
final Map<String, ApiClient> _clients = {};

ApiClient _client(String uid) => _clients[uid] ??= () {
  final config = AppConfig.fromEnvironment();
  final attestation = resolveAppCheckAttestation(
    useEmulators: config.useEmulators,
    isWeb: false,
    debugMode: kDebugMode,
    firebaseEnv: config.firebaseEnv,
    debugToken: config.appCheckDebugToken,
    storeInstall: config.appCheckStoreInstall,
    recaptchaSiteKey: '',
  );
  return ApiClient(
    baseUrl: config.apiBaseUrl,
    authTokens: const _BackgroundTokens(),
    appCheckTokens: attestation == AppCheckAttestation.off
        ? const NoAppCheckTokenProvider()
        : FirebaseAppCheckTokenProvider(
            ready: activateAppCheck(attestation, config),
          ),
    sessionUid: () => uid,
  );
}();

/// The signed-in user's tokens. A refused session is the app's to deal with
/// when it opens: here the push only stays generic.
class _BackgroundTokens implements AuthTokenProvider {
  const _BackgroundTokens();

  @override
  Future<String?> getIdToken() async =>
      fb_auth.FirebaseAuth.instance.currentUser?.getIdToken();

  @override
  Future<String?> refreshIdToken() async =>
      fb_auth.FirebaseAuth.instance.currentUser?.getIdToken(true);

  @override
  void reportSessionEnded(String uid) {}

  @override
  void reportSignInRefused(String uid) {}
}
