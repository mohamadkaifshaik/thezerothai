import 'package:material_ui/material_ui.dart';

/// Says [text] in a snackbar over the current page, with at most one [action]
/// (Undo, Retry, View). A new message takes the place of the one on screen:
/// messages never queue up behind each other.
///
/// Its look is the theme's (`SnackBarThemeData`). Outside a scaffold messenger
/// it does nothing. After an `await`, take the messenger first and call
/// [AppSnack.showAppSnack] on it.
void showAppSnack(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.maybeOf(context)?.showAppSnack(text, action: action);
}

/// [showAppSnack] on a messenger that was taken before an `await`.
extension AppSnack on ScaffoldMessengerState {
  /// [duration] is for a message that needs longer than the default 4 s.
  /// [persist] false lets a message with an [action] leave by itself.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showAppSnack(
    String text, {
    Key? key,
    SnackBarAction? action,
    Duration duration = const Duration(seconds: 4),
    bool? persist,
  }) {
    clearSnackBars();
    return showSnackBar(
      SnackBar(
        key: key,
        content: Text(text),
        duration: duration,
        persist: persist,
        action: action,
      ),
    );
  }
}
