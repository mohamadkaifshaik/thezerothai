import '../../../shared/widgets/primitives/display/app_scene.dart';

/// The drawing on top of an account's profile: always the same one for the
/// same account, so there is nothing to choose or upload.
AppSceneKind profileScene(String userId) {
  var hash = 0;
  for (final unit in userId.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return AppSceneKind.values[hash % AppSceneKind.values.length];
}
