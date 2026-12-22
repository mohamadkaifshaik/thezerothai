import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:logging/logging.dart';

import '../core/network/auth_token_provider.dart';
import 'app_config.dart';

final _log = Logger('bootstrap');

/// Activates App Check, but never lets it block startup.
///
/// On web, App Check needs a reCAPTCHA Enterprise (Google Cloud Fraud Defense)
/// site key: without one there is no valid provider, and the Firebase JS SDK
/// throws from `initializeAppCheck`. Uncaught, that happens before `runApp`
/// and leaves a white screen. Web App Check is deferred at Stage 0 (Classic keys are
/// gone, and Enterprise is a flat $8/month past 10k assessments), so web skips
/// it while `RECAPTCHA_SITE_KEY` is empty ([resolveAppCheckAttestation]). Any
/// activation failure is logged and startup continues: the API runs App Check
/// in monitor mode, and `AuthHeadersInterceptor` already sends no App Check
/// header when no token is available.
Future<void> activateAppCheck(
  AppCheckAttestation attestation,
  AppConfig config,
) async {
  if (attestation == AppCheckAttestation.off) {
    _log.info('App Check: off for this build.');
    return;
  }
  final debug = attestation == AppCheckAttestation.debug;
  final debugToken = config.appCheckDebugToken.isEmpty
      ? null
      : config.appCheckDebugToken;
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: debug
          ? AndroidDebugProvider(debugToken: debugToken)
          : const AndroidPlayIntegrityProvider(),
      providerApple: debug
          ? AppleDebugProvider(debugToken: debugToken)
          : const AppleAppAttestProvider(),
      providerWeb: config.recaptchaSiteKey.isEmpty
          ? null
          : ReCaptchaEnterpriseProvider(config.recaptchaSiteKey),
    );
  } catch (e) {
    _log.warning('App Check activation failed; continuing without it: $e');
  }
}

/// For builds without App Check (the local emulators, which have none, and
/// builds nothing can attest): no live Firebase call for a token.
class NoAppCheckTokenProvider implements AppCheckTokenProvider {
  const NoAppCheckTokenProvider();

  @override
  Future<String?> getAppCheckToken() async => null;
}
