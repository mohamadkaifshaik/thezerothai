import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/stories_repository.dart';
import '../../domain/stories_feature_flag.dart';
import '../../domain/story_labels.dart';
import '../../domain/story_reason.dart';

/// Opens the quick "add context" form for [postId]. [story] is the post's
/// story when it has one. Resolves to the new note (it waits in Pending
/// Review), or null when the form was closed.
Future<pb.AddStoryNodeResponse?> showQuickFullStorySheet(
  BuildContext context, {
  required StoriesRepository repository,
  required String postId,
  pb.StorySummary? story,
}) {
  final rewards = storyRewardsOn(context);
  return showAppSheet<pb.AddStoryNodeResponse>(
    context: context,
    semanticLabel: 'Add Full Story',
    tabletScrollable: true,
    builder: (_) => QuickFullStorySheet(
      repository: repository,
      postId: postId,
      story: story,
      showPoints: rewards,
    ),
  );
}

/// Whether contributor recognition is on for the viewer. Non-reactive: for
/// callbacks.
bool storyRewardsOn(BuildContext context) {
  try {
    return featureEnabledSnapshot(context, kFeatureStoryRewards);
  } on ProviderNotFoundException {
    return false; // no session above (some tests)
  }
}

/// Context in about ten seconds: tap a reason, say what is missing, send. The
/// link is optional, and the title, the kind of story and the place on the
/// timeline follow from the reason (they can be changed under the options).
class QuickFullStorySheet extends StatefulWidget {
  const QuickFullStorySheet({
    super.key,
    required this.repository,
    required this.postId,
    this.story,
    this.showPoints = false,
  });

  final StoriesRepository repository;
  final String postId;
  final pb.StorySummary? story;

  /// Say what a helpful note earns (`story_rewards`).
  final bool showPoints;

  @override
  State<QuickFullStorySheet> createState() => _QuickFullStorySheetState();
}

class _QuickFullStorySheetState extends State<QuickFullStorySheet> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _url = TextEditingController();
  var _reason = StoryQuickReason.missingContext;
  late StoryType _type = _reason.type;
  late StoryPhase _phase = _reason.phase;
  bool _showAuthor = false;
  bool _options = false;
  bool _sending = false;

  /// The key of the last add sent and what it carried. Sending the same note
  /// again reuses the key, so a retry after a lost answer replays the first
  /// add instead of adding the note twice. Once the note is edited it is a
  /// different request and gets a fresh key (the server refuses a key reused
  /// for other content).
  String _idempotencyKey = StoriesRepository.newIdempotencyKey();
  String? _keyedRequest;
  String? _urlError;
  String? _summaryError;
  String? _titleError;
  String? _error;

  bool get _newStory => (widget.story?.storyId ?? '').isEmpty;

  StoryType get _effectiveType => _newStory
      ? _type
      : (widget.story?.storyType ?? StoryType.STORY_TYPE_EVENT);

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _url.dispose();
    super.dispose();
  }

  void _pick(StoryQuickReason reason) => setState(() {
    _reason = reason;
    _type = reason.type;
    _phase = reason.phase;
  });

  bool get _canSend => !_sending && storySummaryLongEnough(_summary.text);

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    } on PlatformException {
      // The browser refused: the field still takes a paste by hand.
    }
    if (!mounted) return;
    setState(() {
      if (text == null || text.isEmpty) {
        _urlError = 'There is no link to paste.';
        return;
      }
      _url.text = text;
      _urlError = sourceUrlError(text);
    });
  }

  Future<void> _submit() async {
    final urlError = sourceUrlError(_url.text);
    setState(() {
      _urlError = urlError;
      _titleError = null;
      _summaryError = null;
      _error = null;
    });
    if (urlError != null) return;
    final title = _newStory ? _title.text.trim() : '';
    final request = [
      widget.story?.storyId ?? '',
      title,
      _effectiveType.value,
      _phase.value,
      _reason.wire.value,
      _showAuthor,
      _summary.text,
      _url.text,
    ].join('\u0000');
    if (_keyedRequest != null && _keyedRequest != request) {
      _idempotencyKey = StoriesRepository.newIdempotencyKey();
    }
    _keyedRequest = request;
    setState(() => _sending = true);
    try {
      final r = await widget.repository.addNode(
        postId: widget.postId,
        storyId: widget.story?.storyId ?? '',
        title: title,
        type: _effectiveType,
        phase: _phase,
        reason: _reason.wire,
        summary: _summary.text,
        sourceUrl: _url.text,
        showAuthor: _showAuthor,
        idempotencyKey: _idempotencyKey,
      );
      if (mounted) Navigator.of(context).pop(r);
    } on ValidationException catch (e) {
      // A field the server refused shows under that field.
      if (!mounted) return;
      setState(() {
        switch (e.field) {
          case 'source_url':
            _urlError = e.message;
          case 'title':
            _titleError = e.message;
            _options = true;
          case 'summary':
            _summaryError = e.message;
          default:
            _error = e.message;
        }
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = storyErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      // Outside the scroll view, so that it scrolls the field clear of the
      // keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add Full Story', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Reason',
              child: Wrap(
                key: const ValueKey('quick-story-reasons'),
                spacing: AppPillTokens.gap,
                children: [
                  for (final reason in StoryQuickReason.values)
                    AppFilterPill(
                      key: ValueKey('quick-story-reason-${reason.name}'),
                      label: reason.label,
                      selected: reason == _reason,
                      onPressed: () => _pick(reason),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              key: const ValueKey('quick-story-summary'),
              label: 'What is missing?',
              controller: _summary,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(kStorySummaryMax),
              ],
              onChanged: (_) => setState(() => _summaryError = null),
              helper: storySummaryLongEnough(_summary.text)
                  ? null
                  : 'At least $kStorySummaryMin characters.',
              error: _summaryError,
              limit: kStorySummaryMax,
              remaining: kStorySummaryMax - _summary.text.characters.length,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              key: const ValueKey('quick-story-url'),
              label: 'Source link (optional)',
              kind: AppFieldKind.verbatim,
              controller: _url,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() => _urlError = null),
              hint: 'https://',
              helper: 'A note with a link needs fewer ratings to go live.',
              error: _urlError,
              suffixIcon: Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.smd),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: AppTextAction(
                    key: const ValueKey('quick-story-paste'),
                    label: 'Paste',
                    semanticsLabel: 'Paste the link',
                    onPressed: _paste,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            SettingsRow(
              key: const ValueKey('quick-story-show-name'),
              icon: null,
              title: 'Show my name on this note',
              subtitle: _showAuthor
                  ? 'Your name shows once the note is live.'
                  : 'Shown as "Context by a community member".',
              toggled: _showAuthor,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              onTap: () => setState(() => _showAuthor = !_showAuthor),
            ),
            _OptionsHeader(
              open: _options,
              onTap: () => setState(() => _options = !_options),
            ),
            if (_options) ..._optionFields(theme),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  key: const ValueKey('quick-story-error'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppPillButton(
              key: const ValueKey('quick-story-submit'),
              label: 'Submit Full Story',
              busy: _sending,
              stretch: true,
              onPressed: _canSend ? _submit : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              widget.showPoints
                  ? 'Earns +10 Context Points (+15 with source link) if rated '
                        'helpful.'
                  : 'It goes live once enough people rate it helpful.',
              key: const ValueKey('quick-story-footnote'),
              textAlign: TextAlign.center,
              style: muted,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _optionFields(ThemeData theme) {
    final labels = StoryActLabels.of(_effectiveType);
    String cap(String s) => s.isEmpty ? s : s[0] + s.substring(1).toLowerCase();
    return [
      if (_newStory) ...[
        AppTextField(
          key: const ValueKey('quick-story-title'),
          label: 'Custom story title',
          controller: _title,
          hint: _reason.label,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(kStoryTitleMax)],
          onChanged: (_) => setState(() => _titleError = null),
          error: _titleError,
          limit: kStoryTitleMax,
          remaining: kStoryTitleMax - _title.text.characters.length,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppSegmentedChoice<StoryType>(
          key: const ValueKey('quick-story-type'),
          label: 'Story type',
          choices: const [
            (StoryType.STORY_TYPE_EVENT, 'Event'),
            (StoryType.STORY_TYPE_CLAIM, 'Claim'),
          ],
          selected: _type,
          onChanged: (type) => setState(() => _type = type),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      Text('Where does it go?', style: theme.textTheme.labelLarge),
      const SizedBox(height: AppSpacing.sm),
      AppSegmentedChoice<StoryPhase>(
        key: const ValueKey('quick-story-phase'),
        label: 'Where does it go?',
        choices: [
          (StoryPhase.STORY_PHASE_BEFORE, cap(labels.before)),
          (StoryPhase.STORY_PHASE_AFTER, cap(labels.after)),
        ],
        selected: _phase,
        onChanged: (phase) => setState(() => _phase = phase),
      ),
      const SizedBox(height: AppSpacing.sm),
    ];
  }
}

/// The row that opens and closes the options.
class _OptionsHeader extends StatelessWidget {
  const _OptionsHeader({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      expanded: open,
      child: AppInkWell(
        key: const ValueKey('quick-story-options'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Custom title & timeline options (optional)',
                  style: theme.textTheme.bodyMedium?.copyWith(color: color),
                ),
              ),
              DzIcon(
                open ? DzIcons.chevronUp : DzIcons.chevronDown,
                size: AppIconSize.action,
                color: color,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
