import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// How a [MessageReveal.to] ended.
enum RevealResult {
  /// The thread holds the message, which is tinted and on the screen. (The way
  /// there ends after 60 steps of most of a screen each.)
  shown,

  /// It is not in the thread, or further up than the pages that were allowed.
  notReached,

  /// Another jump began, or the screen closed.
  dropped,
}

/// Jumps to a message of a thread (a search hit, a quote's original) and tints
/// it for a while, for a one-to-one chat and a group alike.
///
/// The thread is a lazy, reversed list on [scroll]. The screen puts [targetKey]
/// on the row of [tinted] ([RevealedMessage]) and rebuilds when this notifies. The last jump wins.
class MessageReveal extends ChangeNotifier {
  MessageReveal({
    required ScrollController scroll,
    Duration tint = const Duration(seconds: 2),
    required Duration travel,
  }) : _scroll = scroll,
       _tint = tint,
       _travel = travel;

  final ScrollController _scroll;

  /// How long the message stays tinted once it is on the screen.
  final Duration _tint;

  /// How long the last stretch, to the middle of the screen, takes.
  final Duration _travel;

  String? _tinted;

  /// The id of the message tinted now.
  String? get tinted => _tinted;

  final GlobalKey targetKey = GlobalKey(debugLabel: 'message-reveal');

  Timer? _end;
  int _turn = 0;
  bool _disposed = false;

  /// Pages back with [loadOlder] while [held] is false and there is [more], at
  /// most [pages] times, then goes to message [id].
  Future<RevealResult> to(
    String id, {
    required bool Function() held,
    required bool Function() more,
    required Future<void> Function() loadOlder,
    required int pages,
  }) async {
    final turn = ++_turn;
    bool over() => _disposed || turn != _turn;
    // A jump this one drops on its way would leave its tint behind.
    if (_tinted != null && !(_end?.isActive ?? false)) _untint();
    for (var i = 0; i < pages && !held() && more(); i++) {
      await loadOlder();
      if (over()) return RevealResult.dropped;
    }
    if (!held()) return RevealResult.notReached;
    _show(id);
    // Step toward the older end until the keyed row is built, then centre it.
    // One that is not up there is newer than what was on the screen: once more
    // from the newest.
    final start = _scroll.hasClients ? _scroll.position.pixels : 0.0;
    var wrapped = start <= 0;
    for (var step = 0; step < 60; step++) {
      await WidgetsBinding.instance.endOfFrame;
      if (over()) return RevealResult.dropped;
      if (!_scroll.hasClients) {
        _untint();
        return RevealResult.dropped;
      }
      final target = targetKey.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(
          target,
          alignment: 0.5,
          duration: _travel,
        );
        break;
      }
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) {
        if (wrapped) break;
        wrapped = true;
        step = 0;
        _scroll.jumpTo(0);
        continue;
      }
      _scroll.jumpTo(
        (position.pixels + position.viewportDimension * 0.8).clamp(
          0.0,
          position.maxScrollExtent,
        ),
      );
    }
    if (over()) return RevealResult.dropped;
    _end = Timer(_tint, _untint);
    return RevealResult.shown;
  }

  /// Tints [id] until it is there and [_tint] is over: the row is found by it.
  void _show(String id) {
    _end?.cancel();
    _tinted = id;
    notifyListeners();
  }

  void _untint() {
    _tinted = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _end?.cancel();
    super.dispose();
  }
}

/// The row of message [id], tinted while [jump] points at it.
class RevealedMessage extends StatelessWidget {
  const RevealedMessage({
    super.key,
    required this.jump,
    required this.id,
    required this.child,
  });

  final MessageReveal jump;
  final String id;
  final Widget child;

  /// The key of the tint on message [id].
  static ValueKey<String> tintKey(String id) =>
      ValueKey('message-revealed-$id');

  @override
  Widget build(BuildContext context) {
    if (jump.tinted != id) return child;
    return KeyedSubtree(
      key: jump.targetKey,
      child: DecoratedBox(
        key: tintKey(id),
        decoration: BoxDecoration(
          color: AppPalette.tealElectric.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadius.thumb),
        ),
        child: child,
      ),
    );
  }
}
