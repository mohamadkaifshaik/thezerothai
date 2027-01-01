part of 'composer_screen.dart';

/// What publishes a quote as the full story of the post it quotes: why, over
/// the words.
class _StoryReasons extends StatelessWidget {
  const _StoryReasons({required this.selected, required this.onPicked});

  final StoryQuickReason? selected;

  /// Null while the post is being sent.
  final ValueChanged<StoryQuickReason>? onPicked;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Reason',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'What is wrong with this post?',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Wrap(
          key: const ValueKey('composer-story-reasons'),
          spacing: AppPillTokens.gap,
          children: [
            for (final reason in StoryQuickReason.values)
              AppFilterPill(
                key: ValueKey('composer-story-reason-${reason.name}'),
                label: reason.label,
                selected: reason == selected,
                onPressed: onPicked == null ? null : () => onPicked!(reason),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Under the quoted post: what is still needed, or when the post joins the
/// Full Story; and the way back to an ordinary quote.
class _StoryAnswerNote extends StatelessWidget {
  const _StoryAnswerNote({required this.state, required this.onQuoteOnly});

  final ComposerState state;
  final VoidCallback? onQuoteOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final said = Row(
      children: [
        DzIcon(DzIcons.book, size: 18, color: context.appColors.accentText),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            state.answer?.reason == null
                ? 'Pick what is wrong with this post.'
                : !storySummaryLongEnough(state.draft.text)
                ? 'Write at least $kStorySummaryMin characters.'
                : 'Joins the Full Story once readers find it helpful.',
            key: const ValueKey('composer-story-note'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    final quoteOnly = AppTextAction(
      key: const ValueKey('composer-quote-only'),
      label: 'Just quote',
      semanticsLabel: 'Post it as an ordinary quote',
      onPressed: onQuoteOnly,
    );
    // Large text needs the line for itself.
    return MediaQuery.textScalerOf(context).scale(1) > 1.3
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [said, quoteOnly],
          )
        : Row(
            children: [
              Expanded(child: said),
              const SizedBox(width: AppSpacing.smd),
              quoteOnly,
            ],
          );
  }
}
