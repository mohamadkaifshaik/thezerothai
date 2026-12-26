import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/display/app_icon_disc.dart';

/// How far a bubble must be dragged toward the end side to reply.
const double kSwipeReplyTrigger = 56;

/// How far it follows the finger at most.
const double kSwipeReplyMax = 80;

/// Swipe-to-reply: [child] follows a horizontal drag toward the end side
/// (right in LTR) up to [kSwipeReplyMax], a reply icon fades in behind it,
/// and passing [kSwipeReplyTrigger] gives one light haptic tick; letting go
/// past it calls [onReply]. The child springs back either way. Vertical
/// drags stay with the list. Null [onReply]: just [child].
///
/// The gesture has a button equivalent ("Reply" in the message menu), so it
/// adds no semantics of its own.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.onReply, required this.child});

  final VoidCallback? onReply;
  final Widget child;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply>
    with SingleTickerProviderStateMixin {
  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(() => setState(() => _dx = _from * (1 - _back.value)));

  double _dx = 0;
  double _from = 0;
  bool _armed = false;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final delta = rtl ? -d.delta.dx : d.delta.dx;
    final next = (_dx + delta).clamp(0.0, kSwipeReplyMax);
    final armed = next >= kSwipeReplyTrigger;
    if (armed && !_armed) HapticFeedback.lightImpact();
    setState(() {
      _dx = next;
      _armed = armed;
    });
  }

  void _end([DragEndDetails? _]) {
    if (_armed) widget.onReply?.call();
    _armed = false;
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final progress = (_dx / kSwipeReplyTrigger).clamp(0.0, 1.0);
    final theme = Theme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          if (_dx > 0)
            PositionedDirectional(
              start: 12,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.6 + 0.4 * progress,
                  child: AppIconDisc(
                    icon: DzIcons.reply,
                    size: 32,
                    iconSize: 18,
                    fill: theme.colorScheme.surfaceContainerHigh,
                    ink: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(rtl ? -_dx : _dx, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
