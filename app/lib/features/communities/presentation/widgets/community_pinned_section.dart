import 'package:material_ui/material_ui.dart';

import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/post/menus/post_moderation_control.dart';
import '../../../../shared/widgets/post/pinned_post_label.dart';
import '../../../timeline/presentation/widgets/feed_post_row.dart';

/// The community's pinned posts above its feed: a "Pinned" label over each
/// post (the profile's pinned-row geometry), newest pin first, then a
/// hairline. Shows nothing for no pins. The rows are normal feed rows, so a
/// moderator's menu offers Unpin and Remove on them too.
class CommunityPinnedSection extends StatelessWidget {
  const CommunityPinnedSection({
    super.key,
    required this.posts,
    required this.viewerUserId,
    required this.graphEnabled,
    required this.reportsEnabled,
    required this.engagementEnabled,
    this.moderationControl,
  });

  final List<pb.PostView> posts;
  final String? viewerUserId;
  final PostModerationControl? moderationControl;

  /// The viewer's flags, read once by the screen (as [FeedPostRow] takes them).
  final bool graphEnabled;
  final bool reportsEnabled;
  final bool engagementEnabled;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('community-pinned-section'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final view in posts) ...[
          const PinnedPostLabel(),
          FeedPostRow(
            key: ValueKey('community-pinned-${view.post.postId}'),
            view: view,
            viewerUserId: viewerUserId,
            graphEnabled: graphEnabled,
            reportsEnabled: reportsEnabled,
            engagementEnabled: engagementEnabled,
            moderationControl: moderationControl,
            homeReferenceStyle: true,
          ),
        ],
        const Divider(height: 1),
      ],
    );
  }
}
