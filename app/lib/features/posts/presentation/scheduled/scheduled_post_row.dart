import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ScheduledPostStatus;
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../post_error_messages.dart';
import '../shared/unsent_post_layout.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// One card of the Scheduled list (the dzeroth-mobile, tablet and desktop
/// Scheduled mocks): the raised card, the teal clock line "Will send on
/// `<time>`", the post text, and the actions. The text part is ONE node for
/// a screen reader ("Will send on `<time>`. `<text>`"); each action is its
/// own button.
///
/// - PENDING: the text (up to 3 lines), a photo count when photos are
///   attached (nothing is fetched for them), then Edit and Post now (when
///   [onEdit] / [onPostNow] are given: the `scheduled_posts` flag) and a
///   More menu with "Cancel scheduled post".
/// - FAILED: the time it was due, a sentence for the failure reason, no text
///   (the draft is cleared on failure) and Dismiss. A failed post is never
///   rescheduled: the user dismisses it and writes it again.
///
/// [wide] is the tablet and desktop look: more padding, a step up in type
/// and a navy Post now pill (the phone's is a text button).
///
/// Purely presentational: the callbacks are the taps.
class ScheduledPostRow extends StatelessWidget {
  const ScheduledPostRow({
    super.key,
    required this.item,
    required this.onRemove,
    this.onEdit,
    this.onPostNow,
    this.wide = false,
  });

  final pb.ScheduledPost item;

  /// Cancel (PENDING) or Dismiss (FAILED).
  final VoidCallback onRemove;
  final VoidCallback? onEdit;
  final VoidCallback? onPostNow;
  final bool wide;

  bool get _failed =>
      item.status == ScheduledPostStatus.SCHEDULED_POST_STATUS_FAILED;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = context.appColors.accentText;
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final due = item.hasPublishAt() ? item.publishAt.toDateTime() : null;
    final timeText = due == null
        ? (_failed ? 'Could not send' : 'Scheduled')
        : _failed
        ? 'Could not send on ${formatScheduledTime(due, use24Hour: use24Hour)}'
        : willSendOnText(due, use24Hour: use24Hour);
    final body = _failed
        ? scheduledFailureMessage(item.failure)
        : item.text.trim();
    final photosText = _photoCount(item.media.length);
    final spoken = [timeText, body, ?photosText].where((t) => t.isNotEmpty);
    final timeColor = _failed ? colors.error : accent;

    final content = Semantics(
      container: true,
      label: spoken.join('. '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppScheduledLayout.iconTop),
                child: Icon(
                  _failed ? Icons.error_outline : Icons.schedule_outlined,
                  size: AppIconSize.sm,
                  color: timeColor,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  timeText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: wide
                        ? AppScheduledLayout.wideTimeSize
                        : AppScheduledLayout.phoneTimeSize,
                    fontWeight: AppTypeTokens.weightUi,
                    color: timeColor,
                  ),
                ),
              ),
            ],
          ),
          if (body.isNotEmpty) ...[
            SizedBox(
              height: wide
                  ? AppScheduledLayout.wideTextGap
                  : AppScheduledLayout.phoneTextGap,
            ),
            Text(
              body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: wide
                    ? AppScheduledLayout.wideTextSize
                    : AppScheduledLayout.phoneTextSize,
                color: _failed ? colors.error : colors.onSurface,
              ),
            ),
          ],
          if (photosText != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _PhotoCountChip(label: photosText),
          ],
        ],
      ),
    );

    final onEdit = this.onEdit;
    final onPostNow = this.onPostNow;
    final actions = Wrap(
      spacing: wide ? AppSpacing.smd : AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: _failed
          ? [
              _Spoken(
                label: 'Dismiss failed post',
                onTap: onRemove,
                child: AppPillButton(
                  label: 'Dismiss',
                  compact: true,
                  variant: AppButtonVariant.outline,
                  onPressed: onRemove,
                ),
              ),
            ]
          : [
              if (onEdit != null)
                AppPillButton(
                  label: 'Edit',
                  compact: true,
                  variant: AppButtonVariant.outline,
                  onPressed: onEdit,
                ),
              if (onPostNow != null)
                AppPillButton(
                  label: 'Post now',
                  compact: true,
                  variant: wide ? AppButtonVariant.navy : AppButtonVariant.text,
                  onPressed: onPostNow,
                ),
              // Without Edit and Post now (scheduling off for this caller),
              // Cancel is the one action and stays in sight.
              if (onEdit == null && onPostNow == null)
                _Spoken(
                  label: 'Cancel scheduled post',
                  onTap: onRemove,
                  child: AppPillButton(
                    label: 'Cancel',
                    compact: true,
                    variant: AppButtonVariant.outline,
                    onPressed: onRemove,
                  ),
                ),
            ],
    );
    final more = !_failed && (onEdit != null || onPostNow != null)
        // A MenuAnchor (no modal barrier), so the list still scrolls while it
        // is open; the anchor closes it on that scroll.
        ? MenuAnchor(
            menuChildren: [
              MenuItemButton(
                onPressed: onRemove,
                child: const Text('Cancel scheduled post'),
              ),
            ],
            builder: (context, controller, _) => IconButton(
              tooltip: 'More options',
              icon: const Icon(Icons.more_horiz, size: AppIconSize.md),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
          )
        : null;

    return AppCard(
      margin: wide
          ? const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppScheduledLayout.wideCardGap / 2,
            )
          : EdgeInsets.zero,
      padding: wide
          ? const EdgeInsetsDirectional.fromSTEB(
              AppScheduledLayout.wideCardPaddingH,
              AppScheduledLayout.wideCardPaddingV,
              AppSpacing.sm,
              AppScheduledLayout.wideCardPaddingV,
            )
          : const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: more == null ? AppSpacing.sm : 0,
                  ),
                  child: content,
                ),
              ),
              ?more,
            ],
          ),
          SizedBox(
            height: wide
                ? AppScheduledLayout.wideActionsGap
                : AppScheduledLayout.phoneTextGap,
          ),
          Align(alignment: AlignmentDirectional.centerStart, child: actions),
        ],
      ),
    );
  }
}

/// "2 photos": a small outlined chip, so a photo-only post is not an empty
/// row. Decorative to a screen reader (the row's label already says it).
class _PhotoCountChip extends StatelessWidget {
  const _PhotoCountChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.smd,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_outlined,
              size: AppIconSize.sm,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Speaks [label] for a pill whose visible word is shorter ("Cancel" reads
/// as "Cancel scheduled post"): one button node with the pill's tap.
class _Spoken extends StatelessWidget {
  const _Spoken({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: child,
  );
}

String? _photoCount(int count) => switch (count) {
  0 => null,
  1 => '1 photo',
  _ => '$count photos',
};

/// A scheduled post in the Unsent posts tabs.
class UnsentScheduledRow extends StatelessWidget {
  const UnsentScheduledRow({
    super.key,
    required this.item,
    this.onEdit,
    this.onPostNow,
    this.onDismiss,
    this.selected,
    this.onSelect,
  });

  final pb.ScheduledPost item;
  final VoidCallback? onEdit;
  final VoidCallback? onPostNow;
  final VoidCallback? onDismiss;
  final bool? selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final failed =
        item.status == ScheduledPostStatus.SCHEDULED_POST_STATUS_FAILED;
    final due = item.hasPublishAt()
        ? item.publishAt.toDateTime().toLocal()
        : null;
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final when = due == null
        ? (failed ? 'Could not send' : 'Scheduled')
        : failed
        ? 'Could not send on ${formatScheduledTime(due, use24Hour: use24Hour)}'
        : '${formatWeekday(due)} · '
              '${formatScheduledClock(due, use24Hour: use24Hour)}';
    final text = failed
        ? scheduledFailureMessage(item.failure)
        : item.text.trim();
    final photoCount = _photoCount(item.media.length);
    final label = [
      text,
      when,
      ?photoCount,
    ].where((part) => part.isNotEmpty).join('. ');
    final time = failed
        ? Text(
            when,
            style: unsentMetadataStyle(context).copyWith(color: colors.error),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: context.appColors.tealTint,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                when,
                style: unsentMetadataStyle(context).copyWith(
                  color: light
                      ? AppPalette.tealText
                      : colors.onSecondaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (text.isNotEmpty) ...[
          UnsentPreview(text),
          const SizedBox(height: 8),
        ],
        if (photoCount == null)
          time
        else
          LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                Flexible(child: time),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth / 4,
                  ),
                  child: Text(
                    '· $photoCount',
                    style: unsentMetadataStyle(context),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    final edit = onEdit;
    final postNow = onPostNow;
    final dismiss = onDismiss;
    return UnsentCard(
      selected: selected,
      onTap: onSelect,
      semanticLabel: selected != null ? label : null,
      content: selected != null
          ? content
          : Semantics(
              container: true,
              button: edit != null,
              label: label,
              onTap: edit,
              excludeSemantics: true,
              child: InkWell(onTap: edit, child: content),
            ),
      action: postNow != null
          ? AppTapArea(
              child: FilledButton(
                onPressed: postNow,
                style: FilledButton.styleFrom(
                  backgroundColor: context.appColors.strongPillFill,
                  foregroundColor: context.appColors.strongPillLabel,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.standard,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: AppFontSize.small,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Post now'),
              ),
            )
          : dismiss != null
          ? TextButton(onPressed: dismiss, child: const Text('Dismiss'))
          : null,
    );
  }
}
