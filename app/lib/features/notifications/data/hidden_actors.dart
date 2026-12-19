import 'package:flutter/foundation.dart';

import '../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;

/// People the viewer blocked or muted in this session. The server hides a
/// notification whose shown actor is one of them, but rows already on disk
/// or on screen would show until the next refresh; the screen leaves them
/// out through [hides]. Session memory only: cleared with the account.
class NotificationHiddenActors {
  final Set<String> _ids = {};
  final ValueNotifier<int> _revision = ValueNotifier(0);

  /// Ticks whenever the set changes. A plain object holding a notifier (not
  /// a `Listenable` itself) so it can be provided as a value.
  Listenable get changes => _revision;

  @protected
  void notifyListeners() => _revision.value++;

  void dispose() => _revision.dispose();

  bool get isEmpty => _ids.isEmpty;

  void hide(String userId) {
    if (_ids.add(userId)) notifyListeners();
  }

  /// An unblock or unmute: their rows come back with the next refresh.
  void show(String userId) {
    if (_ids.remove(userId)) notifyListeners();
  }

  void clear() {
    if (_ids.isEmpty) return;
    _ids.clear();
    notifyListeners();
  }

  /// Whether [n]'s shown actor is someone the viewer blocked or muted.
  bool hides(pb.Notification n) => _ids.contains(n.actor.userId);
}
