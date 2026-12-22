import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Scrolled further than this from the newest message, a thread shows its
/// [NewestButton].
const double kNewestButtonThreshold = 320;

/// The round button over the end of a thread that goes to the newest message,
/// with the count of messages that arrived meanwhile.
class NewestButton extends StatelessWidget {
  const NewestButton({super.key, required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  /// Key of the button.
  static const buttonKey = ValueKey('thread-newest');

  /// Over a [Stack] that holds the list.
  static Widget over({required int count, required VoidCallback onPressed}) =>
      PositionedDirectional(
        end: AppSpacing.smd,
        bottom: AppSpacing.smd,
        child: NewestButton(count: count, onPressed: onPressed),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: count > 0,
      child: Badge(
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '99+' : '$count'),
        backgroundColor: AppPalette.teal,
        textColor: AppPalette.navy,
        child: Material(
          color: theme.colorScheme.surfaceContainerHigh,
          shape: const CircleBorder(),
          elevation: 2,
          child: IconButton(
            key: buttonKey,
            constraints: const BoxConstraints.tightFor(
              width: AppSpacing.minTapTarget,
              height: AppSpacing.minTapTarget,
            ),
            tooltip: switch (count) {
              0 => 'Jump to newest',
              1 => '1 new message',
              _ => '$count new messages',
            },
            icon: const Icon(Icons.keyboard_arrow_down),
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}

/// Takes the reversed list of [scroll] to its newest message.
void scrollToNewest(BuildContext context, ScrollController scroll) {
  if (!scroll.hasClients) return;
  if (MediaQuery.disableAnimationsOf(context)) {
    scroll.jumpTo(0);
    return;
  }
  scroll.animateTo(
    0,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOutCubic,
  );
}

/// Counts the messages that arrive while a thread is scrolled up. Tells when
/// the button changes, so that the thread under it is not drawn again.
class NewestCount extends ChangeNotifier {
  /// The newest message there was when the thread was last at its end.
  DateTime? _seen;
  DateTime? _newest;

  /// Whether it is scrolled far enough up for a [NewestButton].
  bool get away => _away;
  bool _away = false;

  /// How many others wrote since.
  int get count => _count;
  int _count = 0;

  /// The thread is at [pixels] from its end now.
  void scrolled(double pixels) {
    final away = pixels > kNewestButtonThreshold;
    if (away == _away) return;
    _away = away;
    if (!away) {
      _seen = _newest;
      _count = 0;
    }
    notifyListeners();
  }

  /// The thread holds others' messages from [times], in any order.
  void hold(Iterable<DateTime> times) {
    DateTime? newest;
    var after = 0;
    final seen = _seen;
    for (final t in times) {
      if (newest == null || t.isAfter(newest)) newest = t;
      if (seen != null && t.isAfter(seen)) after++;
    }
    _newest = newest;
    final before = _count;
    if (_away && seen != null) {
      _count = after;
    } else {
      _seen = newest;
      _count = 0;
    }
    if (_count != before) notifyListeners();
  }
}
