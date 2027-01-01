import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import '../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../shared/widgets/post/card/embedded_post_card.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../data/stories_repository.dart';
import 'bloc/notes_to_rate_cubit.dart';
import 'story_rater.dart';
import 'widgets/my_story_notes_sheet.dart';
import 'widgets/quick_full_story_sheet.dart' show storyRewardsOn;
import 'widgets/story_note_row.dart';

/// `/full-story`: the notes that wait for ratings, each under the post it is
/// about, and (with `story_rewards`) the viewer's own. This is where notes get
/// the ratings that put them under their posts: nobody else approves them.
class FullStoryScreen extends StatefulWidget {
  const FullStoryScreen({super.key, this.now});

  final DateTime? now;

  @override
  State<FullStoryScreen> createState() => _FullStoryScreenState();
}

class _FullStoryScreenState extends State<FullStoryScreen> {
  late final StoriesRepository? _repository = context
      .read<StoriesRepository?>();
  late final NotesToRateCubit? _cubit = switch (_repository) {
    final repository? => NotesToRateCubit(repository),
    null => null,
  };
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_cubit?.loadMore());
  }

  @override
  void dispose() {
    unawaited(_cubit?.close());
    super.dispose();
  }

  void _back() =>
      context.canPop() ? context.pop() : context.go(AppRouter.homePath);

  void _openPost(String postId) =>
      unawaited(context.push(AppRouter.postPath(postId)));

  @override
  Widget build(BuildContext context) {
    final repository = _repository;
    final cubit = _cubit;
    final mine = storyRewardsOn(context);
    final tab = mine ? _tab : 0;
    return Scaffold(
      body: SafeArea(
        // The list ends above the phone's floating bar.
        bottom: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile,
        child: AppMainColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(title: 'Full Story', onBack: _back),
              if (mine)
                AppTabBar(
                  semanticLabel: 'Full Story',
                  selectedIndex: tab,
                  onChanged: (i) => setState(() => _tab = i),
                  tabs: const [
                    AppTab(label: 'To rate'),
                    AppTab(label: 'Your notes'),
                  ],
                ),
              Expanded(
                child: repository == null || cubit == null
                    ? const SizedBox.shrink()
                    : tab == 1
                    ? MyStoryNotes(
                        repository: repository,
                        onOpenPost: _openPost,
                      )
                    : BlocProvider.value(
                        value: cubit,
                        child: _ToRate(now: widget.now, onOpenPost: _openPost),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToRate extends StatelessWidget {
  const _ToRate({required this.now, required this.onOpenPost});

  final DateTime? now;
  final ValueChanged<String> onOpenPost;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NotesToRateCubit>();
    final canRate = watchCanRateStories(context, now: now);
    return BlocConsumer<NotesToRateCubit, NotesToRateState>(
      listenWhen: (a, b) => b.message != null && a.message != b.message,
      listener: (context, state) {
        showAppSnack(context, state.message!);
        cubit.messageShown();
      },
      builder: (context, state) {
        final error = state.error;
        if (state.notes.isEmpty && !state.loading) {
          return Center(
            child: switch (error) {
              FeatureDisabledException() => const AppEmptyView(
                icon: DzIcons.book,
                title: "Full Story isn't available right now.",
              ),
              AppException() => AppEmptyView(
                title: "Couldn't load the notes.",
                action: AppPillButton(
                  label: 'Retry',
                  compact: true,
                  onPressed: cubit.refresh,
                ),
              ),
              null when !canRate => const AppEmptyView(
                icon: DzIcons.book,
                title: 'You can rate notes soon',
                subtitle:
                    'Ratings count once your account is 7 days old and your '
                    'email is verified.',
              ),
              null => AppEmptyView(
                icon: DzIcons.book,
                title: 'Nothing to rate right now',
                subtitle:
                    'When someone adds context to a post, you can rate it '
                    'here.',
                action: AppPillButton(
                  label: 'Check again',
                  compact: true,
                  variant: AppButtonVariant.outline,
                  onPressed: cubit.refresh,
                ),
              ),
            },
          );
        }
        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (error == null && n.metrics.extentAfter < 600) {
              unawaited(cubit.loadMore());
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: cubit.refresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              itemCount: state.notes.length + 2,
              separatorBuilder: (context, i) => i == state.notes.length
                  ? const SizedBox.shrink()
                  : Divider(height: 1, color: context.appColors.hairline),
              itemBuilder: (context, i) {
                if (i == 0) return const _HowItWorks();
                if (i > state.notes.length) {
                  return error != null
                      ? AppLoadMoreFooter.failed(
                          error: error,
                          onRetry: cubit.loadMore,
                        )
                      : state.loading
                      ? const AppLoadMoreFooter.loading()
                      : const SizedBox.shrink();
                }
                final note = state.notes[i - 1];
                return _NoteToRate(
                  key: ValueKey(note.node.nodeId),
                  note: note,
                  now: now,
                  onOpenPost: () => onOpenPost(note.postId),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// What a rating does, over the list.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Text(
        'Readers wrote these notes about posts. The ones enough people find '
        'helpful show under the post for everyone.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// The post, then the note about it with its rating row.
class _NoteToRate extends StatelessWidget {
  const _NoteToRate({
    super.key,
    required this.note,
    required this.now,
    required this.onOpenPost,
  });

  final pb.NoteToRate note;
  final DateTime? now;
  final VoidCallback onOpenPost;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NotesToRateCubit>();
    final theme = Theme.of(context);
    final media = note.postMediaCount == 1
        ? '1 photo or video'
        : '${note.postMediaCount} photos or videos';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.md,
            0,
          ),
          child: EmbeddedPostCard(
            embedded: posts.EmbeddedPost(
              postId: note.postId,
              author: note.postAuthor,
              text: note.postText.isEmpty && note.postMediaCount > 0
                  ? media
                  : note.postText,
            ),
            spokenAs: 'Post',
            maxTextLines: 3,
            onTap: onOpenPost,
          ),
        ),
        if (note.postText.isNotEmpty && note.postMediaCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              0,
            ),
            child: Text(
              'With $media',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        StoryNoteRow(
          node: note.node,
          now: now,
          onRate: (vote) => cubit.vote(note, vote),
          onReport: () => cubit.report(note),
        ),
      ],
    );
  }
}
