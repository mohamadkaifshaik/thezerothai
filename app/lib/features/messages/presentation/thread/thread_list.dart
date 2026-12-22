import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../widgets/sliver_keep_place.dart';
import '../widgets/sliver_top_when_short.dart';
import 'newest_button.dart';

/// How close to the newest message (dp) still counts as "at the bottom".
const double kThreadAtBottomSlack = 24;

/// The rows of a thread, newest first from the bottom, with the
/// [NewestButton] over them. For a one-to-one chat and a group alike.
///
/// Only the rows near the screen are built. A row keeps its element while its
/// key does, whatever is added around it. While it is scrolled up new messages
/// do not move what is being read ([SliverKeepPlace]).
class ThreadList extends StatelessWidget {
  const ThreadList({
    super.key,
    required this.controller,
    required this.keys,
    required this.rowBuilder,
    required this.footer,
    required this.topWhenShort,
    required this.onTouched,
    required this.newest,
    required this.onNewest,
    this.heldBack = 0,
  });

  final ScrollController controller;

  /// One key per row, each once.
  final List<String> keys;
  final IndexedWidgetBuilder rowBuilder;

  /// Past the oldest row: the older page on its way.
  final Widget footer;

  /// A chat that does not fill the screen starts under the header, else it
  /// sits above the composer.
  final bool topWhenShort;

  /// A tap or a scroll: the thread is in use.
  final VoidCallback onTouched;

  /// What the button over the list says and whether it is there.
  final NewestCount newest;
  final VoidCallback onNewest;

  /// New messages the list does not have yet: they wait for the button.
  final int heldBack;

  @override
  Widget build(BuildContext context) {
    final indexOfKey = {for (var i = 0; i < keys.length; i++) keys[i]: i};
    final rows = SliverMainAxisGroup(
      slivers: [
        SliverSemantics(
          role: SemanticsRole.list,
          label: 'Messages',
          sliver: SliverKeepPlace(
            slack: kThreadAtBottomSlack,
            child: SliverList.builder(
              itemCount: keys.length,
              findChildIndexCallback: (key) =>
                  key is ValueKey<String> ? indexOfKey[key.value] : null,
              // One list item per row, so the list node does not absorb the
              // times and day labels.
              itemBuilder: (context, index) => Semantics(
                key: ValueKey(keys[index]),
                role: SemanticsRole.listItem,
                container: true,
                child: rowBuilder(context, index),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(child: footer),
      ],
    );
    return Stack(
      children: [
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => onTouched(),
          onPointerSignal: (_) => onTouched(),
          child: CustomScrollView(
            reverse: true,
            controller: controller,
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
              if (topWhenShort) SliverTopWhenShort(child: rows) else rows,
            ],
          ),
        ),
        ListenableBuilder(
          listenable: newest,
          builder: (context, _) => newest.away || heldBack > 0
              ? NewestButton.over(
                  count: newest.count + heldBack,
                  onPressed: onNewest,
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
