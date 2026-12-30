part of '../articles_screen.dart';

class _PublishOptions {
  const _PublishOptions(this.caption, this.policy);
  final String caption;
  final ReplyAudience policy;
}

class _PublishDialog extends StatefulWidget {
  const _PublishDialog({
    required this.draft,
    this.cover,
    this.initialCaption = '',
    this.initialPolicy = ReplyAudience.everyone,
    this.locked = false,
    this.canChooseReplyAudience = false,
  });
  final ArticleDraft draft;

  /// The cover as the post preview shows it; null without one.
  final Widget? cover;

  final String initialCaption;
  final ReplyAudience initialPolicy;

  /// A publication is pending (or being retried): the caption and policy
  /// of its first attempt are shown read-only and sent again.
  final bool locked;

  /// `reply_audience` is usable ([ArticlesRepository.canChooseReplyAudience]).
  /// Without it, like the composer, there is no reply control and the
  /// article goes out as Everyone.
  final bool canChooseReplyAudience;
  @override
  State<_PublishDialog> createState() => _PublishDialogState();
}

class _PublishDialogState extends State<_PublishDialog> {
  final _caption = TextEditingController();
  ReplyAudience _policy = ReplyAudience.everyone;

  /// A locked retry keeps its stored choice visible (disabled) even with the
  /// capability gone: it must be sent again unchanged.
  bool get _showReplyAudience => widget.canChooseReplyAudience || widget.locked;

  @override
  void initState() {
    super.initState();
    _caption.text = widget.initialCaption;
    // A refused earlier choice may still be stored on the record.
    _policy = _showReplyAudience
        ? widget.initialPolicy
        : ReplyAudience.everyone;
  }

  /// The caption becomes the text of a post, which holds so many lines.
  static bool _tooManyLines(String caption) =>
      analyzePostDraft(caption).problem == PostDraftProblem.tooManyLines;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Publish Article',
    body: SizedBox(
      width: AppSize.contentMax,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Choose your audience',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            const _AudienceRow(),
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            if (_showReplyAudience) ...[
              // Room above and below the heading, so the section does not
              // crowd the divider or its field.
              const SizedBox(height: AppSpacing.md),
              Text(
                'Who can reply?',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.smd),
              _ReplyAudienceField(
                value: _policy,
                labelText: 'Choose who can reply to this Article',
                onChanged: widget.locked
                    ? null
                    : (value) => setState(() => _policy = value),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _caption,
              builder: (_, value, _) => AppTextField(
                label: 'Add a caption to your article',
                controller: _caption,
                readOnly: widget.locked,
                maxLines: 3,
                // The server counts characters as code points: so does the
                // limit (an emoji of several code points counts as several).
                inputFormatters: [_CodePointLimit(articleMaxCaptionCodePoints)],
                helper:
                    'Optional. Your Article link will be added automatically.',
                error: _tooManyLines(value.text)
                    ? 'Use at most $kMaxPostLines lines.'
                    : null,
                limit: articleMaxCaptionCodePoints,
                remaining:
                    articleMaxCaptionCodePoints - value.text.runes.length,
              ),
            ),
            const Divider(),
            const Text('Post preview'),
            const SizedBox(height: AppSpacing.xs),
            AppSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.cover case final cover?) ...[
                    ClipRRect(
                      key: const ValueKey('publish-preview-cover'),
                      borderRadius: BorderRadius.circular(AppRadius.field),
                      child: AspectRatio(aspectRatio: 5 / 2, child: cover),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Text(
                    'Article',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: context.appColors.accentText),
                  ),
                  Text(
                    widget.draft.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(widget.draft.excerpt()),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      AppPillButton(
        label: 'Cancel',
        variant: AppButtonVariant.outline,
        onPressed: () => Navigator.pop(context),
      ),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _caption,
        builder: (context, value, _) => AppPillButton(
          label: 'Publish',
          onPressed: _tooManyLines(value.text)
              ? null
              : () => Navigator.pop(
                  context,
                  _PublishOptions(_caption.text, _policy),
                ),
        ),
      ),
    ],
  );
}

/// The audience, which is Everyone for now: a plain row, not a control
/// (nothing to choose, so nothing that looks tappable).
class _AudienceRow extends StatelessWidget {
  const _AudienceRow();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      key: const ValueKey('publish-audience'),
      children: [
        DzIcon(
          DzIcons.globe,
          size: AppIconSize.sm,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text('Everyone', style: theme.textTheme.bodyLarge)),
      ],
    );
  }
}

/// The "Who can reply?" field. It takes the width it is given: the chosen
/// option shows on one line, ellipsized when it does not fit (a phone, a
/// large text scale), and the open menu shows every option whole, wrapping
/// if it must (no fixed item height). [onChanged] null: read-only.
class _ReplyAudienceField extends StatelessWidget {
  const _ReplyAudienceField({
    required this.value,
    required this.labelText,
    required this.onChanged,
  });

  final ReplyAudience value;
  final String labelText;
  final ValueChanged<ReplyAudience>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return DropdownButtonFormField<ReplyAudience>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: labelText),
      selectedItemBuilder: (_) => [
        for (final audience in ReplyAudience.values)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              audience.optionLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      items: [
        for (final audience in ReplyAudience.values)
          DropdownMenuItem(value: audience, child: Text(audience.optionLabel)),
      ],
      onChanged: onChanged == null ? null : (value) => onChanged(value!),
    );
  }
}

/// Clips input to [max] code points (the unit the server counts).
class _CodePointLimit extends TextInputFormatter {
  _CodePointLimit(this.max);
  final int max;
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.text.runes.length <= max ? newValue : oldValue;
}
