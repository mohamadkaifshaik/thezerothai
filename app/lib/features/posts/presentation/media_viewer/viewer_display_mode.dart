import 'dart:async';

import 'package:flutter/services.dart';

/// One dismissal per viewer, even if a shortcut and a gesture finish together.
class ViewerDismissal {
  bool _closing = false;
  void dismiss(VoidCallback close) {
    if (_closing) return;
    _closing = true;
    close();
  }
}

class ViewerDisplayMode extends ViewerDismissal {
  // Platform chrome is shared across routes, including overlapping transitions.
  static Future<void>? _pendingChrome;
  static Object? _chromeOwner;
  static bool _videoOrientation = false;
  static int _chromeRevision = 0;
  final _owner = Object();

  bool _video = false;
  Future<void> video({required bool fullScreen}) {
    _video = true;
    return _setChrome(fullScreen: fullScreen);
  }

  void photo({required bool controlsVisible}) {
    unawaited(_setChrome(fullScreen: !controlsVisible, photo: true));
  }

  void release() {
    if (_chromeOwner == _owner) {
      unawaited(_setChrome(fullScreen: false, release: true, photo: !_video));
    }
  }

  Future<void> _setChrome({
    required bool fullScreen,
    bool release = false,
    bool photo = false,
  }) {
    _chromeOwner = release ? null : _owner;
    final revision = ++_chromeRevision;
    final previous = _pendingChrome;

    Future<void> apply(Future<void> Function() request) async {
      if (revision != _chromeRevision) return;
      try {
        await request();
      } on PlatformException {
        // A rejected orientation must still allow the bars to be restored.
      } on MissingPluginException {
        // Some platforms have no system chrome controls.
      }
    }

    Future<void> update() async {
      if (previous != null) await previous;
      if (revision != _chromeRevision) return;
      // A photo can supersede a queued video release. Clear its orientation
      // lock even when the superseded request no longer owns the bars.
      if (photo && _videoOrientation) {
        _videoOrientation = false;
        await apply(() => SystemChrome.setPreferredOrientations(const []));
      }
      if (photo && !release) {
        await apply(
          () => SystemChrome.setEnabledSystemUIMode(
            fullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
          ),
        );
      } else if (fullScreen) {
        await apply(
          () =>
              SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
        );
        if (revision != _chromeRevision) return;
        _videoOrientation = true;
        await apply(
          () => SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]),
        );
      } else {
        if (!photo) {
          _videoOrientation = !release;
          await apply(
            () => SystemChrome.setPreferredOrientations(
              release ? const [] : const [DeviceOrientation.portraitUp],
            ),
          );
        }
        await apply(
          () => SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: SystemUiOverlay.values,
          ),
        );
      }
    }

    return _pendingChrome = update().whenComplete(() {
      if (revision == _chromeRevision) _pendingChrome = null;
    });
  }
}
