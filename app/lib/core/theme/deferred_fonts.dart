import 'dart:async';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

final _log = Logger('theme.deferred_fonts');

/// Font faces the first screen does not need. They are listed under `assets:`
/// in pubspec.yaml, not `fonts:`, because the web engine downloads every face
/// in the font manifest before it draws the first frame.
/// [startDeferredFonts] registers them right after the first frame instead.
/// Until then the photo editor's Typewriter and Poster styles use their
/// fallback families.
///
/// Only families of their own belong here. A [FontLoader] for a family that
/// `fonts:` already declares replaces that family on Android and iOS, so an
/// italic face loaded this way turned all Inter text italic.
const deferredFontFaces = <String, List<String>>{
  'EditorTypewriter': ['assets/fonts/CourierPrime-Regular.ttf'],
  'EditorPoster': ['assets/fonts/AbrilFatface-Regular.ttf'],
};

Future<void>? _loading;

/// Starts loading [deferredFontFaces] once; later calls do nothing.
void startDeferredFonts({AssetBundle? bundle}) {
  _loading ??= _loadAll(bundle ?? rootBundle);
}

/// Completes when the faces started by [startDeferredFonts] are registered, at
/// once when nothing was started (tests), and after [timeout] at the latest.
/// Await it before drawing text into an exported image.
Future<void> deferredFontsReady({
  Duration timeout = const Duration(seconds: 5),
}) {
  final loading = _loading;
  if (loading == null) return Future.value();
  return loading.timeout(timeout, onTimeout: () {});
}

Future<void> _loadAll(AssetBundle bundle) async {
  await Future.wait([
    for (final MapEntry(key: family, value: paths) in deferredFontFaces.entries)
      _loadFamily(bundle, family, paths),
  ]);
}

Future<void> _loadFamily(
  AssetBundle bundle,
  String family,
  List<String> paths,
) async {
  try {
    final loader = FontLoader(family);
    for (final path in paths) {
      loader.addFont(bundle.load(path));
    }
    await loader.load();
  } on Object catch (error) {
    // The fallbacks stay in use; nothing else depends on these faces.
    _log.warning('font $family not loaded: $error');
  }
}
