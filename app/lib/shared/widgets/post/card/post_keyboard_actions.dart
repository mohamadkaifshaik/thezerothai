import 'package:material_ui/material_ui.dart';

import 'post_action_bar.dart';

/// Where a [PostActionBar] leaves its [PostActions] for the keyboard: the
/// feed row that holds the bar reads them when `l`, `r` or `b` is pressed
/// on it, so the keys run exactly what the buttons run.
class PostKeyboardActionsSlot {
  PostActions? actions;
}

/// Provides a [PostKeyboardActionsSlot] to the post below it. Never rebuilds
/// its dependants: the slot is read only when a key is pressed.
class PostKeyboardActionsScope extends InheritedWidget {
  const PostKeyboardActionsScope({
    super.key,
    required this.slot,
    required super.child,
  });

  final PostKeyboardActionsSlot slot;

  static PostKeyboardActionsSlot? maybeSlotOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<PostKeyboardActionsScope>()
      ?.slot;

  @override
  bool updateShouldNotify(PostKeyboardActionsScope oldWidget) =>
      slot != oldWidget.slot;
}
