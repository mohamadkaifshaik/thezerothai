import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ScheduledPostStatus;
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../post_error_messages.dart';
import '../shared/unsent_post_layout.dart';

/// Whether the server gave up on [item].
bool scheduledPostFailed(pb.ScheduledPost item) =>
    item.status == ScheduledPostStatus.SCHEDULED_POST_STATUS_FAILED;

/// Whether [item] failed and the server still holds its words: a long post
/// whose author no longer had Plus. It keeps them for 7 days, or until it is
/// dismissed.
bool scheduledPostKeptText(pb.ScheduledPost item) =>
    scheduledPostFailed(item) && item.text.trim().isNotEmpty;

/// A scheduled post, under the heading of its day.
///
/// - PENDING: its text, the clock, a photo count and a
///   menu with Edit and Post now (when given: the `scheduled_posts` flag) and
///   "Cancel scheduled post".
/// - FAILED: when it was due and why it was not sent (the server clears the
///   text), and Dismiss. A failed post is never rescheduled: the user
///   dismisses it and writes it again.
/// - FAILED with its text kept ([scheduledPostKeptText]): the text, why, and
///   what saves it ([onSaveText]); Dismiss moves into the menu.
class ScheduledPostRow extends StatelessWidget {
  const ScheduledPostRow({
    super.key,
    required this.item,
    required this.onRemove,
    this.onEdit,
    this.onPostNow,
    this.onSaveText,
    this.saveTextLabel = 'Save as draft',
    this.selected,
    this.onSelect,
  });

  final pb.ScheduledPost item;

  /// Cancel (PENDING) or Dismiss (FAILED).
  final VoidCallback onRemove;
  final VoidCallback? onEdit;
  final VoidCallback? onPostNow;

  /// Saves the text of a failed post that still has it.
  final VoidCallback? onSaveText;
  final String saveTextLabel;

  /// Set in Select mode.
  final bool? selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final due = item.hasPublishAt() ? item.publishAt.toDateTime() : null;
    if (scheduledPostKeptText(item)) {
      return UnsentRow(
        text: item.text.trim(),
        icon: DzIcons.warning,
        when: scheduledFailureMessage(item.failure),
        failed: true,
        action: AppPillButton(
          label: saveTextLabel,
          compact: true,
          onPressed: onSaveText,
        ),
        menu: UnsentMenu(items: [('Dismiss', onRemove)]),
      );
    }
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
    return UnsentRow(
      text: item.text.trim(),
      icon: DzIcons.clock,
      when: due == null
          ? 'Scheduled$photos'
          : '${formatScheduledClock(due, use24Hour: use24Hour)}$photos',
      spokenWhen: due == null
          ? null
          : '${willSendOnText(due, use24Hour: use24Hour)}$photos',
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
