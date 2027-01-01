import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';

/// Opens the viewer's own Full Story notes, newest first: where each one
/// stands and what it earned. Only they see this list.
Future<void> showMyStoryNotesSheet(
  BuildContext context, {
  required StoriesRepository repository,
}) => showAppSheet<void>(
  context: context,
  semanticLabel: 'Your Full Story notes',
  builder: (sheet) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: math.min(MediaQuery.sizeOf(sheet).height * 0.7, 640.0),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            'Your Full Story notes',
            style: Theme.of(sheet).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Flexible(
          child: MyStoryNotes(
            repository: repository,
            onOpenPost: (postId) {
              Navigator.of(sheet).pop();
              unawaited(context.push(AppRouter.postPath(postId)));
            },
          ),
        ),
      ],
    ),
  ),
);

/// Where a note stands, in its author's words.
String myNoteStatus(StoryNodeStatus status) => switch (status) {
  StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED => 'Live',
  StoryNodeStatus.STORY_NODE_STATUS_REJECTED => 'Not shown',
  StoryNodeStatus.STORY_NODE_STATUS_FLAGGED_FOR_REVIEW =>
    'On hold for about an hour',
  _ => 'Waiting for ratings',
};

/// The list itself, as the sheet and the Full Story page show it.
class MyStoryNotes extends StatefulWidget {
  const MyStoryNotes({
    super.key,
    required this.repository,
    required this.onOpenPost,
  });

  final StoriesRepository repository;
  final ValueChanged<String> onOpenPost;

  @override
  State<MyStoryNotes> createState() => _MyStoryNotesState();
}

class _MyStoryNotesState extends State<MyStoryNotes> {
  final _nodes = <pb.MyStoryNode>[];
  String? _next = '';
  bool _loading = false;
  AppException? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final token = _next;
    if (_loading || token == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.repository.myNodes(pageToken: token);
      if (!mounted) return;
      setState(() {
        _nodes.addAll(page.nodes);
        _next = page.nextPageToken.isEmpty ? null : page.nextPageToken;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (_error == null && n.metrics.extentAfter < 400) unawaited(_load());
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (_nodes.isEmpty && error != null) {
      return AppEmptyView(
        title: "Couldn't load your notes.",
        centered: true,
        action: AppPillButton(label: 'Retry', compact: true, onPressed: _load),
      );
    }
    if (_nodes.isEmpty && !_loading) {
      return const AppEmptyView(
        title: "You haven't added any context yet.",
        centered: true,
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        itemCount: _nodes.length + 1,
        separatorBuilder: (_, _) =>
            Divider(height: 1, color: context.appColors.hairline),
        itemBuilder: (context, i) => i < _nodes.length
            ? _NoteRow(node: _nodes[i], onOpen: widget.onOpenPost)
            : error != null
            ? AppLoadMoreFooter.failed(error: error, onRetry: _load)
            : _loading
            ? const AppLoadMoreFooter.loading()
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.node, required this.onOpen});

  final pb.MyStoryNode node;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    // A full story is a post of its own; a note opens the post it is about.
    final answer = node.node.answerPostId;
    final opens = answer.isEmpty ? node.postId : answer;
    final live =
        node.node.status == StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED;
    final line = [
      myNoteStatus(node.node.status),
      if (node.contextPoints > 0) '+${node.contextPoints} points',
      if (node.node.sourceUrl.isNotEmpty) sourceChipLabel(node.node),
      if (answer.isNotEmpty)
        'Your post'
      else if (node.showsAuthor)
        'With your name'
      else
        'Without your name',
    ].join(' · ');
    return MergeSemantics(
      child: Semantics(
        button: opens.isNotEmpty,
        child: AppInkWell(
          key: ValueKey('my-note-${node.node.nodeId}'),
          onTap: opens.isEmpty ? null : () => onOpen(opens),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.smd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  node.node.summary,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  line,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: live
                        ? colors.accentText
                        : theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
