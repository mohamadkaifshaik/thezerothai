import 'package:material_ui/material_ui.dart';

import 'package:dzeroth/gen/dzeroth/moderation/v1/challenges.pb.dart'
    as mod_proto;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' as posts_proto;
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';

/// Bottom sheet showing a post's user-visible open moderation log and any active
/// classification challenge. Sanitized: never shows reporter, challenger, or voter IDs.
class PostModLogSheet extends StatelessWidget {
  const PostModLogSheet({
    super.key,
    required this.entries,
    this.activeChallenge,
  });

  final List<mod_proto.ModLogEntry> entries;
  final mod_proto.Challenge? activeChallenge;

  static Future<void> show(
    BuildContext context, {
    required List<mod_proto.ModLogEntry> entries,
    mod_proto.Challenge? activeChallenge,
  }) {
    // A bottom sheet on a phone, a dialog on the tablet and desktop layouts.
    return showAppSheet<void>(
      context: context,
      semanticLabel: 'Moderation log',
      builder: (_) => PostModLogSheet(
        entries: entries,
        activeChallenge: activeChallenge,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final challenge = activeChallenge;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history_edu_outlined,
                    size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'Moderation log',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (challenge != null) ...[
              _ActiveChallengeCard(challenge: challenge),
              const SizedBox(height: 12),
            ],
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No moderation actions recorded for this post.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 16),
                  itemBuilder: (context, index) =>
                      _ModLogRow(entry: entries[index]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActiveChallengeCard extends StatelessWidget {
  const _ActiveChallengeCard({required this.challenge});

  final mod_proto.Challenge challenge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Active classification challenge',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _stageLabel(challenge.stage),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Proposed label: ${_contentLabelName(challenge.proposedLabel)}',
            style: theme.textTheme.bodySmall,
          ),
          if (challenge.upholdVotes > 0 || challenge.rejectVotes > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Peer votes: ${challenge.upholdVotes} uphold · ${challenge.rejectVotes} reject',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _stageLabel(mod_proto.ChallengeStage stage) {
    switch (stage) {
      case mod_proto.ChallengeStage.CHALLENGE_STAGE_AUTHOR_RESPONSE:
        return 'Author response';
      case mod_proto.ChallengeStage.CHALLENGE_STAGE_PEER_VALIDATION:
        return 'Peer review';
      case mod_proto.ChallengeStage.CHALLENGE_STAGE_OPERATOR_REVIEW:
        return 'Operator review';
      case mod_proto.ChallengeStage.CHALLENGE_STAGE_CLOSED:
        return 'Closed';
      default:
        return 'Open';
    }
  }

  String _contentLabelName(posts_proto.ContentLabel label) {
    switch (label) {
      case posts_proto.ContentLabel.CONTENT_LABEL_FACT:
        return 'Fact';
      case posts_proto.ContentLabel.CONTENT_LABEL_OPINION:
        return 'Opinion';
      case posts_proto.ContentLabel.CONTENT_LABEL_RUMOR:
        return 'Rumor';
      case posts_proto.ContentLabel.CONTENT_LABEL_HUMOR:
        return 'Humor';
      case posts_proto.ContentLabel.CONTENT_LABEL_QUESTION:
        return 'Question';
      default:
        return 'None';
    }
  }
}

class _ModLogRow extends StatelessWidget {
  const _ModLogRow({required this.entry});

  final mod_proto.ModLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(_kindIcon(entry.kind), size: 18, color: colors.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _kindTitle(entry.kind),
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (entry.summary.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(entry.summary, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
  }

  IconData _kindIcon(mod_proto.ModLogKind kind) {
    switch (kind) {
      case mod_proto.ModLogKind.MOD_LOG_KIND_LABEL_SET:
        return Icons.label_outline;
      case mod_proto.ModLogKind.MOD_LOG_KIND_CHALLENGE_OPENED:
        return Icons.flag_outlined;
      case mod_proto.ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED:
        return Icons.gavel_outlined;
      case mod_proto.ModLogKind.MOD_LOG_KIND_LOCKDOWN:
        return Icons.lock_outline;
      case mod_proto.ModLogKind.MOD_LOG_KIND_TAKEDOWN:
        return Icons.block_outlined;
      case mod_proto.ModLogKind.MOD_LOG_KIND_RESTORED:
        return Icons.restore_outlined;
      default:
        return Icons.info_outline;
    }
  }

  String _kindTitle(mod_proto.ModLogKind kind) {
    switch (kind) {
      case mod_proto.ModLogKind.MOD_LOG_KIND_LABEL_SET:
        return 'Label updated';
      case mod_proto.ModLogKind.MOD_LOG_KIND_CHALLENGE_OPENED:
        return 'Challenge opened';
      case mod_proto.ModLogKind.MOD_LOG_KIND_CHALLENGE_RESOLVED:
        return 'Challenge resolved';
      case mod_proto.ModLogKind.MOD_LOG_KIND_LOCKDOWN:
        return 'Lockdown enabled';
      case mod_proto.ModLogKind.MOD_LOG_KIND_TAKEDOWN:
        return 'Post removed';
      case mod_proto.ModLogKind.MOD_LOG_KIND_RESTORED:
        return 'Post restored';
      default:
        return 'Moderation event';
    }
  }
}
