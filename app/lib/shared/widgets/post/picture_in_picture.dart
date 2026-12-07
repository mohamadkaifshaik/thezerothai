import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android's picture-in-picture for the mini-player ([VideoDock]): while a
/// docked clip plays, leaving the app (Home, Recents) shrinks it into the
/// system's floating window over other apps, as X does. `MainActivity`
/// answers on the `dzeroth/pip` channel.
///
/// Android 8 and up only; elsewhere every call is a no-op and [active] stays
/// false (iOS picture-in-picture needs native players `video_player` does
/// not give us).
class PictureInPicture {
  PictureInPicture({
    @visibleForTesting MethodChannel? channel,
    @visibleForTesting bool? supported,
  }) : _channel = channel ?? const MethodChannel('dzeroth/pip'),
       _supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    if (_supported) _channel.setMethodCallHandler(_handle);
  }

  final MethodChannel _channel;
  final bool _supported;

  /// The app is shown in the floating window: draw only the clip.
  final ValueNotifier<bool> active = ValueNotifier(false);

  /// The floating window was closed (its X, or swiped away).
  VoidCallback? onDismissed;

  ({bool enabled, int width, int height})? _sent;

  /// Whether leaving the app enters picture-in-picture, in a window of the
  /// clip's [aspect] (the system holds it between 1:2.39 and 2.39:1).
  Future<void> setAutoEnter({
    required bool enabled,
    Size aspect = const Size(16, 9),
  }) async {
    if (!_supported) return;
    final valid = aspect.width > 0 && aspect.height > 0;
    final next = (
      enabled: enabled,
      width: valid ? aspect.width.round() : 16,
      height: valid ? aspect.height.round() : 9,
    );
    if (next == _sent) return;
    _sent = next;
    try {
      await _channel.invokeMethod<void>('setAutoEnter', {
        'enabled': next.enabled,
        'width': next.width,
        'height': next.height,
      });
    } on PlatformException {
      // A device without picture-in-picture: the clip just pauses.
    } on MissingPluginException {
      // Tests and platforms without the channel.
    }
  }

  Future<void> _handle(MethodCall call) async {
    if (call.method != 'changed') return;
    final args = call.arguments;
    if (args is! Map) return;
    active.value = args['inPip'] == true;
    if (args['dismissed'] == true) onDismissed?.call();
  }

  void dispose() {
    if (_supported) _channel.setMethodCallHandler(null);
    active.dispose();
  }
}
