part of 'composer_screen.dart';

/// The plan the post shares, under the text field: the compact plan card
/// ([PostBeaconEmbed] in preview mode: no tap, no Join) with a remove button,
/// or a plain line after a page reload (the plan is still sent by id).
class _PlanPreview extends StatelessWidget {
  const _PlanPreview({required this.plan, required this.onRemove});

  final DraftPlan plan;

  /// Null while the post is being sent.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      key: const ValueKey('composer-plan-preview'),
      children: [
        if (plan.title.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 56, 16),
            decoration: BoxDecoration(
              color: AppPalette.navy,
              borderRadius: BorderRadius.circular(AppRadius.box),
            ),
            child: Text(
              'Sharing a plan',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppPalette.pearl,
              ),
            ),
          )
        else
          PostBeaconEmbed(
            beacon: previewOfDraftPlan(plan),
            authorIsViewer: true,
            preview: true,
          ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: AppTapArea(
            child: IconButton(
              tooltip: 'Remove plan',
              onPressed: onRemove,
              icon: const DzIcon(DzIcons.close, size: 17),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(36),
                minimumSize: const Size.square(36),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const CircleBorder(),
                foregroundColor: AppPalette.white,
                backgroundColor: AppPalette.navyDeep.withValues(alpha: .78),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The quoted post under the text field: the frozen snapshot the router
/// passed, or a plain line after a page reload (the server still embeds the
/// original). It lives in the scroll area under the input, never above it.
class _QuotePreview extends StatelessWidget {
  const _QuotePreview({required this.preview});

  final pb.EmbeddedPost? preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quoted = preview;
    return quoted == null
        ? Text(
            'Quoting a post',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        : EmbeddedPostCard(embedded: quoted, maxTextLines: 4);
  }
}
