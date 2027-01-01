import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';
import '../bloc/full_story_cubit.dart';
import 'full_story_pill.dart';
import 'quick_full_story_sheet.dart';
import 'story_note_row.dart';

/// Opens [postId]'s Full Story: one list, the published notes first and then
/// the ones people still rate, with "Add context" at the bottom. [summary] is
/// what the feed already knows; the sheet loads the rest. [toRate] says it was
/// opened to rate notes, not to read them. [onAnswer] offers to post the full
/// story beside writing a note. Answers how the story stood when it closed.
Future<FullStoryState> showFullStorySheet(
  BuildContext context, {
  required StoriesRepository repository,
  required String postId,
  required pb.StorySummary summary,
  bool toRate = false,
  StoryAnswerOpener? onAnswer,
  DateTime? now,
}) async {
  final cubit = FullStoryCubit(
    repository: repository,
    postId: postId,
    storyId: summary.storyId,
    recordReads: !toRate && storyRewardsOn(context),
    initial: summary,
  );
  unawaited(cubit.load());
  await showAppSheet<void>(
    context: context,
    semanticLabel: 'Full story',
    builder: (_) => BlocProvider(
      create: (_) => cubit, // closed with the sheet; its state stays readable
      child: FullStorySheet(
        repository: repository,
        postId: postId,
        onAnswer: onAnswer,
        now: now,
      ),
    ),
  );
  return cubit.state;
}

class FullStorySheet extends StatefulWidget {
  const FullStorySheet({
    super.key,
    required this.repository,
    required this.postId,
    this.onAnswer,
    this.now,
  });

  final StoriesRepository repository;
  final String postId;

  /// Null where a post can't answer.
  final StoryAnswerOpener? onAnswer;

  /// The time the notes' ages are counted from; the clock's when null.
  final DateTime? now;

  @override
  State<FullStorySheet> createState() => _FullStorySheetState();
}

class _FullStorySheetState extends State<FullStorySheet> {
  final _waiting = GlobalKey();

  Future<void> _add() async {
    final cubit = context.read<FullStoryCubit>();
    final r = await showQuickFullStorySheet(
      context,
      repository: widget.repository,
      postId: widget.postId,
      story: cubit.state.summary,
    );
    if (r == null || cubit.isClosed) return;
    cubit.added(r);
    // The new note opens the second list: bring it into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final waiting = _waiting.currentContext;
      if (waiting == null || !waiting.mounted) return;
      Scrollable.ensureVisible(
        waiting,
        duration: AppMotion.of(context).movement
            ? AppMotion.pageTransition
            : Duration.zero,
        curve: AppMotion.pageCurve,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = math.min(MediaQuery.sizeOf(context).height * 0.66, 600.0);
    return BlocConsumer<FullStoryCubit, FullStoryState>(
      listenWhen: (a, b) => b.message != null && a.message != b.message,
      listener: (context, state) {
        showAppSnack(context, state.message!);
        context.read<FullStoryCubit>().messageShown();
      },
      builder: (context, state) {
        final summary = state.summary ?? pb.StorySummary();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: _Header(summary: summary),
            ),
            Divider(height: 1, color: context.appColors.hairline),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height),
                child: switch (state.status) {
                  FullStoryStatus.loading => const _LoadingNotes(),
                  FullStoryStatus.failed => _Failed(
                    featureOff: state.featureOff,
                    onRetry: context.read<FullStoryCubit>().load,
                  ),
                  FullStoryStatus.ready => _Notes(
                    state: state,
                    waitingKey: _waiting,
                    now: widget.now,
                  ),
                },
              ),
            ),
            // A scam warning takes no context.
            if (!state.featureOff && !storyIsScam(summary))
              Material(
                color: theme.colorScheme.surface,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: _AddButtons(
                      onNote: widget.postId.isEmpty ? null : _add,
                      onPost: switch (widget.onAnswer) {
                        final onAnswer? when widget.postId.isNotEmpty => () {
                          Navigator.of(context).pop();
                          onAnswer(null);
                        },
                        _ => null,
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The ways to add context: a note, and with [onPost] a post of one's own.
class _AddButtons extends StatelessWidget {
  const _AddButtons({required this.onNote, required this.onPost});

  final VoidCallback? onNote;
  final VoidCallback? onPost;

  /// Side by side from here on; stacked in less, and with large text.
  static const _sideBySide = 340.0;

  @override
  Widget build(BuildContext context) {
    final onPost = this.onPost;
    final note = AppPillButton(
      key: const ValueKey('full-story-add'),
      label: onPost == null ? 'Add context' : 'Write a note',
      icon: onPost == null ? DzIcons.plus : null,
      variant: onPost == null
          ? AppButtonVariant.primary
          : AppButtonVariant.outline,
      stretch: true,
      onPressed: onNote,
    );
    if (onPost == null) return note;
    final post = AppPillButton(
      key: const ValueKey('full-story-post'),
      label: 'Post the full story',
      stretch: true,
      onPressed: onPost,
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= _sideBySide &&
              MediaQuery.textScalerOf(context).scale(1) <= 1.15
          ? Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(flex: 4, child: note),
                Expanded(flex: 5, child: post),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.sm,
              children: [post, note],
            ),
    );
  }
}

/// The published notes, then the ones that wait for ratings.
class _Notes extends StatelessWidget {
  const _Notes({
    required this.state,
    required this.waitingKey,
    required this.now,
  });

  final FullStoryState state;
  final Key waitingKey;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    if (state.published.isEmpty && state.pending.isEmpty) {
      return const AppEmptyView(
        title: 'Nobody has added context yet. Add what readers should know.',
        centered: true,
      );
    }
    final cubit = context.read<FullStoryCubit>();
    List<Widget> rows(List<pb.StoryNode> notes) => [
      for (final (i, n) in notes.indexed) ...[
        if (i > 0) Divider(height: 1, color: context.appColors.hairline),
        StoryNoteRow(
          node: n,
          now: now,
          onRate: (vote) => cubit.vote(n.nodeId, vote),
          onReport: () => cubit.report(n.nodeId),
        ),
      ],
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.published.isNotEmpty) ...[
            const _ListTitle('Context'),
            ...rows(state.published),
          ],
          if (state.pending.isNotEmpty) ...[
            if (state.published.isNotEmpty)
              Divider(height: 1, color: context.appColors.hairline),
            _ListTitle('Waiting for ratings', key: waitingKey),
            ...rows(state.pending),
          ],
        ],
      ),
    );
  }
}

class _ListTitle extends StatelessWidget {
  const _ListTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.smd,
        AppSpacing.md,
        0,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.summary});

  final pb.StorySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = storyPillTone(summary.status);
    final c = storyToneColors(context, tone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // "Developing" is every story's start: it would only repeat the title.
        if (tone != StoryPillTone.developing) ...[
          DecoratedBox(
            decoration: ShapeDecoration(
              color: c.bg,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 2,
              ),
              child: Text(
                storyPillLabel(summary),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: c.fg,
                  fontWeight: AppTypeTokens.weightUi,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Text(
          storyHeading(summary),
          key: const ValueKey('story-heading'),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.featureOff, required this.onRetry});

  final bool featureOff;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            featureOff
                ? "Full Story isn't available right now."
                : "Couldn't load the full story.",
            textAlign: TextAlign.center,
          ),
          if (!featureOff) ...[
            const SizedBox(height: AppSpacing.sm),
            AppPillButton(
              label: 'Retry',
              variant: AppButtonVariant.text,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    ),
  );
}

/// What the sheet shows while the notes load: the shape of two note cards,
/// announced once as "Loading the full story".
class _LoadingNotes extends StatelessWidget {
  const _LoadingNotes();

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    key: const ValueKey('story-loading'),
    semanticsLabel: 'Loading the full story',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        for (var i = 0; i < 2; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                AppSkeletonBlock(width: 96, height: 12),
                SizedBox(height: AppSpacing.sm),
                AppSkeletonBlock(height: 14),
                SizedBox(height: AppSpacing.xs),
                FractionallySizedBox(
                  widthFactor: 0.7,
                  child: AppSkeletonBlock(height: 14),
                ),
                SizedBox(height: AppSpacing.sm),
                AppSkeletonBlock(
                  width: 120,
                  height: 28,
                  radius: AppRadius.field,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
