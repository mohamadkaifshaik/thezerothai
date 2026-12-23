import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'post_card.dart';

/// Joins a post to the one below or above it with a thin rail. The rail runs
/// down the photo column, never across text or controls. Only posts with an
/// actual parent and answer are joined.
class ConversationRow extends StatelessWidget {
  const ConversationRow({
    super.key,
    required this.child,
    this.connectBefore = false,
    this.connectAfter = false,
  });

  final Widget child;
  final bool connectBefore;
  final bool connectAfter;

  /// The middle of the photo column, from the row's start.
  static const double railCentre = kFeedPostGutter + kFeedPostAvatar / 2;

  /// Where the text of a conversation row starts.
  static const double textStart =
      kFeedPostGutter + kFeedPostAvatar + kPostAvatarGap;

  static const double _photoTop = AppSpacing.smd;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (connectBefore)
          const PositionedDirectional(
            start: railCentre - AppThread.railWidth / 2,
            top: 0,
            height: _photoTop - AppThread.railGap,
            child: ConversationRail(),
          ),
        if (connectAfter)
          const PositionedDirectional(
            start: railCentre - AppThread.railWidth / 2,
            top: _photoTop + kFeedPostAvatar + AppThread.railGap,
            bottom: 0,
            child: ConversationRail(),
          ),
        child,
      ],
    );
  }
}

/// The rail itself, as tall as it is given.
class ConversationRail extends StatelessWidget {
  const ConversationRail({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('conversation-rail'),
    width: AppThread.railWidth,
    child: ColoredBox(color: AppThread.railOf(context)),
  );
}
