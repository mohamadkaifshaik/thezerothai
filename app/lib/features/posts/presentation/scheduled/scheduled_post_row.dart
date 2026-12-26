import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ScheduledPostStatus;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_network_image.dart';
import '../post_error_messages.dart';
import '../shared/unsent_post_layout.dart';

/// Whether the server gave up on [item].
bool scheduledPostFailed(pb.ScheduledPost item) =>
    item.status == ScheduledPostStatus.SCHEDULED_POST_STATUS_FAILED;

/// A scheduled post, under the heading of its day.
///
/// - PENDING: its text, the clock, a photo count and the first photo, and a
///   menu with Edit and Post now (when given: the `scheduled_posts` flag) and
///   "Cancel scheduled post".
/// - FAILED: when it was due and why it was not sent (the server clears the
///   text), and Dismiss. A failed post is never rescheduled: the user
///   dismisses it and writes it again.
class ScheduledPostRow extends StatelessWidget {
  const ScheduledPostRow({
    super.key,
    required this.item,
    required this.onRemove,
    this.onEdit,
    this.onPostNow,
    this.selected,
    this.onSelect,
  });

  final pb.ScheduledPost item;

  /// Cancel (PENDING) or Dismiss (FAILED).
  final VoidCallback onRemove;
  final VoidCallback? onEdit;
  final VoidCallback? onPostNow;

  /// Set in Select mode.
  final bool? selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final due = item.hasPublishAt() ? item.publishAt.toDateTime() : null;
    if (scheduledPostFailed(item)) {
      return UnsentRow(
        text: due == null
            ? 'A scheduled post'
            : 'A post due ${formatScheduledTime(due, use24Hour: use24Hour)}',
        icon: DzIcons.warning,
        when: scheduledFailureMessage(item.failure),
        failed: true,
        action: Semantics(
          button: true,
          label: 'Dismiss failed post',
          onTap: onRemove,
          excludeSemantics: true,
          child: AppPillButton(
            label: 'Dismiss',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: onRemove,
          ),
        ),
      );
    }
    final photos = switch (item.media.length) {
      0 => '',
      1 => ', 1 photo',
      final n => ', $n photos',
    };
    final thumb = item.media.isEmpty ? '' : item.media.first.thumbUrl;
    return UnsentRow(
      text: item.text.trim(),
      icon: DzIcons.clock,
      when: due == null
          ? 'Scheduled$photos'
          : '${formatScheduledClock(due, use24Hour: use24Hour)}$photos',
      spokenWhen: due == null
          ? null
          : '${willSendOnText(due, use24Hour: use24Hour)}$photos',
      thumbnail: thumb.isEmpty
          ? null
          : AppNetworkImage(
              thumb,
              expand: true,
              decodeWidth: UnsentRow.pictureWidth(context),
            ),
      selected: selected,
      onTap: selected != null ? onSelect : onEdit,
      menu: UnsentMenu(
        items: [
          if (onEdit case final edit?) ('Edit', edit),
          if (onPostNow case final postNow?) ('Post now', postNow),
          ('Cancel scheduled post', onRemove),
        ],
      ),
    );
  }
}
