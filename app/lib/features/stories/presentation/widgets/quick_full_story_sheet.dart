import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/stories_repository.dart';
import '../../domain/stories_feature_flag.dart';
import '../../domain/story_labels.dart';
import '../../domain/story_reason.dart';

/// Opens the composer to answer a post with a post of one's own, for a reason
/// already picked or none.
typedef StoryAnswerOpener = void Function(StoryQuickReason? reason);

/// Opens the quick "add context" form for [postId]. [story] is the post's
/// story when it has one. Resolves to the new note (it waits for ratings), or
/// null when the form was closed. With [onAnswer] it also offers to post the
/// full story instead, which closes the form first.
Future<pb.AddStoryNodeResponse?> showQuickFullStorySheet(
  BuildContext context, {
  required StoriesRepository repository,
  required String postId,
  pb.StorySummary? story,
  StoryAnswerOpener? onAnswer,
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
      onAnswer: onAnswer,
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

/// Context in about ten seconds: tap a reason, answer its question, send. The
/// link is optional, and the kind of story and the note's place in it follow
/// from the reason.
class QuickFullStorySheet extends StatefulWidget {
  const QuickFullStorySheet({
    super.key,
    required this.repository,
    required this.postId,
    this.story,
    this.showPoints = false,
    this.onAnswer,
  });

  final StoriesRepository repository;
  final String postId;
  final pb.StorySummary? story;

  /// Say what a helpful note earns (`story_rewards`).
  final bool showPoints;

  /// Null where a post can't answer (quotes are off, a protected account).
  final StoryAnswerOpener? onAnswer;

  @override
  State<QuickFullStorySheet> createState() => _QuickFullStorySheetState();
}

class _QuickFullStorySheetState extends State<QuickFullStorySheet> {
  final _summary = TextEditingController();
  final _url = TextEditingController();

  /// None until it is tapped: it labels the note for every reader, so a preset
  /// one would be wrong on most of them.
  StoryQuickReason? _reason;
  final _summaryFocus = FocusNode();
  bool _showAuthor = false;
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
  String? _error;

  @override
  void dispose() {
    _summaryFocus.dispose();
    _summary.dispose();
    _url.dispose();
    super.dispose();
  }

  void _pick(StoryQuickReason reason) {
    setState(() => _reason = reason);
    // On to its question.
    if (_summary.text.isEmpty) _summaryFocus.requestFocus();
  }

  bool get _canSend =>
      !_sending && _reason != null && storySummaryLongEnough(_summary.text);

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
    final reason = _reason;
    if (reason == null) return;
    final urlError = sourceUrlError(_url.text);
    setState(() {
      _urlError = urlError;
      _summaryError = null;
      _error = null;
    });
    if (urlError != null) return;
    final request = [
      widget.story?.storyId ?? '',
      reason.wire.value,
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
        type: reason.type,
        phase: reason.phase,
        reason: reason.wire,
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
            if (widget.onAnswer case final onAnswer?) ...[
              const SizedBox(height: AppSpacing.smd),
              _PostInstead(
                onTap: _sending
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        onAnswer(_reason);
                      },
              ),
              const SizedBox(height: AppSpacing.smd),
              Text('Or write a note', style: theme.textTheme.titleSmall),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text('Pick a reason. It labels your note.', style: muted),
            const SizedBox(height: AppSpacing.sm),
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
              label: _reason?.question ?? 'What should readers know?',
              controller: _summary,
              focusNode: _summaryFocus,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(kStorySummaryMax),
              ],
              onChanged: (_) => setState(() => _summaryError = null),
              helper: !storySummaryLongEnough(_summary.text)
                  ? 'At least $kStorySummaryMin characters.'
                  : _reason == null
                  ? 'Pick a reason above to send it.'
                  : null,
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
                  : 'Shown as "Community member".',
              toggled: _showAuthor,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              onTap: () => setState(() => _showAuthor = !_showAuthor),
            ),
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
}

/// The other way to add context: a post of one's own, with photos or a video.
class _PostInstead extends StatelessWidget {
  const _PostInstead({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    const title = 'Post the full story';
    const line = 'With photos or a video, under your name';
    return Semantics(
      button: true,
      label: '$title. $line',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: colors.tealTint,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: AppInkWell(
          key: const ValueKey('quick-story-post'),
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.smd),
            child: Row(
              children: [
                DzIcon(DzIcons.image, color: colors.accentText),
                const SizedBox(width: AppSpacing.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      Text(
                        line,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                DzIcon(
                  DzIcons.chevronRight,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
