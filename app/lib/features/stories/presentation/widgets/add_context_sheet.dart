import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';

/// Opens the "Add Missing Context" form for [postId]. [story] is the post's
/// story when it has one; without it the form also asks for a title and
/// whether the post shows an event or makes a claim. Resolves to the new
/// node (it waits in Pending Review), or null when the form was closed.
Future<pb.AddStoryNodeResponse?> showAddContextSheet(
  BuildContext context, {
  required StoriesRepository repository,
  required String postId,
  pb.StorySummary? story,
}) => showAppSheet<pb.AddStoryNodeResponse>(
  context: context,
  semanticLabel: 'Add missing context',
  tabletScrollable: true,
  builder: (_) =>
      AddContextForm(repository: repository, postId: postId, story: story),
);

class AddContextForm extends StatefulWidget {
  const AddContextForm({
    super.key,
    required this.repository,
    required this.postId,
    this.story,
  });

  final StoriesRepository repository;
  final String postId;
  final pb.StorySummary? story;

  @override
  State<AddContextForm> createState() => _AddContextFormState();
}

class _AddContextFormState extends State<AddContextForm> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _url = TextEditingController();
  StoryPhase _phase = StoryPhase.STORY_PHASE_BEFORE;
  StoryType _type = StoryType.STORY_TYPE_EVENT;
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
  void initState() {
    super.initState();
    _summary.addListener(_refresh);
  }

  void _refresh() => setState(() => _summaryError = null);

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _url.dispose();
    super.dispose();
  }

  bool get _canSend =>
      !_sending &&
      _summary.text.trim().isNotEmpty &&
      _url.text.trim().isNotEmpty &&
      (!_newStory || _title.text.trim().isNotEmpty);

  Future<void> _submit() async {
    final urlError = sourceUrlError(_url.text);
    final titleError = _newStory && _title.text.trim().isEmpty
        ? 'Give the story a short title.'
        : null;
    setState(() {
      _urlError = urlError;
      _titleError = titleError;
      _summaryError = null;
      _error = null;
    });
    if (urlError != null || titleError != null) return;
    final request = [
      widget.story?.storyId ?? '',
      _newStory ? _title.text : '',
      _effectiveType.value,
      _phase.value,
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
        title: _newStory ? _title.text : '',
        type: _effectiveType,
        phase: _phase,
        summary: _summary.text,
        sourceUrl: _url.text,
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
          case 'summary':
            _summaryError = e.message;
          default:
            _error = e.message;
        }
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labels = StoryActLabels.of(_effectiveType);
    String cap(String s) => s.isEmpty ? s : s[0] + s.substring(1).toLowerCase();
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add missing context', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Your note goes to Pending Review. It joins the timeline once '
            'enough people rate it helpful.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_newStory) ...[
            TextField(
              key: const ValueKey('add-context-title'),
              controller: _title,
              maxLength: kStoryTitleMax,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Story title',
                errorText: _titleError,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<StoryType>(
              key: const ValueKey('add-context-type'),
              segments: const [
                ButtonSegment(
                  value: StoryType.STORY_TYPE_EVENT,
                  label: Text('An event'),
                ),
                ButtonSegment(
                  value: StoryType.STORY_TYPE_CLAIM,
                  label: Text('A claim'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Text('Where does it go?', style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<StoryPhase>(
            key: const ValueKey('add-context-phase'),
            segments: [
              ButtonSegment(
                value: StoryPhase.STORY_PHASE_BEFORE,
                label: Text(cap(labels.before)),
              ),
              ButtonSegment(
                value: StoryPhase.STORY_PHASE_AFTER,
                label: Text(cap(labels.after)),
              ),
            ],
            selected: {_phase},
            onSelectionChanged: (s) => setState(() => _phase = s.first),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey('add-context-summary'),
            controller: _summary,
            minLines: 3,
            maxLines: 6,
            maxLength: kStorySummaryMax,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            decoration: InputDecoration(
              labelText: 'What is missing?',
              alignLabelWithHint: true,
              errorText: _summaryError,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const ValueKey('add-context-url'),
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) => setState(() => _urlError = null),
            decoration: InputDecoration(
              labelText: 'Source link',
              hintText: 'https://',
              helperText: 'Required. Link the page that shows it.',
              errorText: _urlError,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const ValueKey('add-context-error'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            key: const ValueKey('add-context-submit'),
            onPressed: _canSend ? _submit : null,
            child: _sending
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit for review'),
          ),
        ],
      ),
    );
  }
}
