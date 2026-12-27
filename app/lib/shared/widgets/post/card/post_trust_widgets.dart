import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' as pb;
import '../../primitives/buttons/app_ink_well.dart';
import '../../primitives/buttons/app_pill_button.dart';
import '../../primitives/overlays/app_sheet.dart';

/// Human-readable label and explanation for `PostView.feed_reason`
/// (`FEATURE_FEED_EXPLAINER`).
(String label, String detail, DzIconData icon)? feedReasonCopy(
  pb.FeedReason reason,
) => switch (reason) {
  pb.FeedReason.FEED_REASON_FOLLOWED => (
    'Following',
    'You are seeing this post because you follow this account.',
    DzIcons.person,
  ),
  pb.FeedReason.FEED_REASON_LIST => (
    'From a list',
    'You are seeing this post because its author is in this list.',
    DzIcons.list,
  ),
  pb.FeedReason.FEED_REASON_COMMUNITY => (
    'Community',
    'You are seeing this post because it was shared in this community.',
    DzIcons.people,
  ),
  pb.FeedReason.FEED_REASON_TRENDING => (
    'Trending',
    'You are seeing this post because it is trending across DZEROTH.',
    DzIcons.studio,
  ),
  _ => null,
};

/// Subtle, tappable "Why am I seeing this?" chip shown on feed rows when
/// `PostView.feed_reason` is populated by the server (`FEATURE_FEED_EXPLAINER`).
class FeedReasonChip extends StatelessWidget {
  const FeedReasonChip({super.key, required this.reason});

  final pb.FeedReason reason;

  @override
  Widget build(BuildContext context) {
    final copy = feedReasonCopy(reason);
    if (copy == null) return const SizedBox.shrink();
    final (label, detail, icon) = copy;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      label: 'Why am I seeing this? $label',
      child: AppInkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: () => showAppSheet<void>(
          context: context,
          semanticLabel: 'Why am I seeing this?',
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      DzIcon(icon, size: 20, color: muted),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'Why am I seeing this?',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: AppTypeTokens.weightLabel,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(detail, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DzIcon(icon, size: 13, color: muted),
              const SizedBox(width: AppSpacing.xs),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: muted,
                  fontSize: AppFontSize.badge,
                ),
              ),
              const SizedBox(width: 2),
              DzIcon(DzIcons.info, size: 12, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Factual notice shown on profiles (`Profile.limits_replies`) and on posts
/// whose `reply_policy` is restricted (`FOLLOWING` or `MENTIONED_ONLY`).
class ReplyLimitsNotice extends StatelessWidget {
  const ReplyLimitsNotice({super.key, this.compact = false});

  final bool compact;

  static const kText = 'This account limits who can reply';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      label: kText,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DzIcon(DzIcons.reply, size: compact ? 13 : 15, color: muted),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              kText,
              style:
                  (compact
                          ? theme.textTheme.labelSmall
                          : theme.textTheme.bodySmall)
                      ?.copyWith(color: muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wraps a reply marked `PostView.hidden_by_author = true` in a collapsed
/// "Hidden by author" banner with tap-to-reveal so replies are never silently
/// removed.
class HiddenByAuthorReplyRow extends StatefulWidget {
  const HiddenByAuthorReplyRow({super.key, required this.child});

  final Widget child;

  @override
  State<HiddenByAuthorReplyRow> createState() => _HiddenByAuthorReplyRowState();
}

class _HiddenByAuthorReplyRowState extends State<HiddenByAuthorReplyRow> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    if (!_revealed) {
      return Semantics(
        label: 'Hidden by author. Tap to view reply.',
        child: AppInkWell(
          onTap: () => setState(() => _revealed = true),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            color: cs.surfaceContainerLow,
            child: Row(
              children: [
                DzIcon(DzIcons.eyeOff, size: 16, color: cs.onSurfaceVariant),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Hidden by author',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: AppTypeTokens.weightMedium,
                    ),
                  ),
                ),
                Text(
                  'View',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.primary,
                    fontWeight: AppTypeTokens.weightLabel,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          color: cs.surfaceContainerLow,
          child: Row(
            children: [
              DzIcon(DzIcons.eyeOff, size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Hidden by author',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              AppPillButton(
                label: 'Collapse',
                variant: AppButtonVariant.text,
                onPressed: () => setState(() => _revealed = false),
              ),
            ],
          ),
        ),
        widget.child,
      ],
    );
  }
}
