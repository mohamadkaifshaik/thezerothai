import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart' as dev_firebase;
import '../firebase_options_prod.dart' as prod_firebase;
import 'app_config.dart';

/// The Firebase project of [env]. The app and the background push isolate both
/// ask here, so neither depends on what `google-services.json` names.
FirebaseOptions firebaseOptionsFor(FirebaseEnv env) => switch (env) {
  FirebaseEnv.dev => dev_firebase.DefaultFirebaseOptions.currentPlatform,
  FirebaseEnv.prod => prod_firebase.DefaultFirebaseOptions.currentPlatform,
};
