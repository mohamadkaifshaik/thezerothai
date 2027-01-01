import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/features/stories/presentation/bloc/full_story_cubit.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_stories_repository.dart';

void main() {
  late FakeStoriesRepository repo;
  late FullStoryCubit cubit;

  setUp(() async {
    repo = FakeStoriesRepository(
      detail: StoryDetail(
        summary: storySummary(),
        published: [
          storyNode(
            'p1',
            status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
            helpful: 6,
          ),
          storyNode(
            'p2',
            phase: StoryPhase.STORY_PHASE_AFTER,
            status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
          ),
        ],
        pending: [storyNode('n1', helpful: 2)],
      ),
    );
    cubit = FullStoryCubit(repository: repo, postId: 'post1', storyId: 's1');
    await cubit.load();
  });

  tearDown(() => cubit.close());

  test(
    'successful report survives refused vote and failed repair after recovery',
    () async {
      final source = _OffRepo(repo.detail);
      final c = FullStoryCubit(
        repository: source,
        postId: 'post1',
        storyId: 's1',
      );
      addTearDown(c.close);
      await c.load();
      expect(c.state.featureOff, isTrue);
      source.error = null;
      await c.load();
      expect(c.state.featureOff, isFalse);
      source.voteGate = Completer<void>();
      final vote = c.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
      await c.report('n1');
      source.voteError = source.error = const NetworkException('down');
      source.voteGate!.complete();
      await vote;
      await pumpEventQueue();
      expect(c.state.status, FullStoryStatus.ready);
      expect(c.state.pending.single.reportedByViewer, isTrue);
      expect(c.state.pending.single.helpfulCount, 2);
    },
  );

  test('load lists the published notes and the ones in review', () {
    expect(cubit.state.status, FullStoryStatus.ready);
    expect(cubit.state.published.map((n) => n.nodeId), ['p1', 'p2']);
    expect(cubit.state.pending.single.nodeId, 'n1');
  });

  test(
    'the most helpful note comes first, and a rating moves no row',
    () async {
      final sorted = FullStoryCubit(
        repository: FakeStoriesRepository(
          detail: StoryDetail(
            summary: storySummary(),
            published: [
              for (final (id, helpful) in [('a', 5), ('b', 9), ('c', 5)])
                storyNode(
                  id,
                  status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
                  helpful: helpful,
                ),
              storyNode(
                'd',
                status: StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED,
                helpful: 8,
              ),
            ],
            pending: const [],
          ),
        ),
        postId: 'post1',
        storyId: 's1',
      );
      addTearDown(sorted.close);
      await sorted.load();
      List<String> order() => [
        for (final n in sorted.state.published) n.nodeId,
      ];
      expect(order(), ['b', 'd', 'a', 'c']);
      await sorted.vote('d', StoryVote.STORY_VOTE_HELPFUL);
      await sorted.vote('d', StoryVote.STORY_VOTE_UNHELPFUL);
      expect(order(), ['b', 'd', 'a', 'c']);
    },
  );

  test('a vote shows at once and the server answer replaces it', () async {
    repo.voteGate = Completer<void>();
    final f = cubit.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
    final shown = cubit.state.pending.single;
    expect(shown.viewerVote, StoryVote.STORY_VOTE_HELPFUL);
    expect(shown.helpfulCount, 3);
    repo.voteGate!.complete();
    await f;
    expect(cubit.state.pending.single.helpfulCount, 3);
    expect(repo.votes, [('n1', StoryVote.STORY_VOTE_HELPFUL)]);
  });

  test('a refused vote is rolled back with the server message', () async {
    repo.voteError = const ProfileRequiredException(
      'Your account needs to be at least 7 days old to rate notes.',
    );
    await cubit.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
    final n = cubit.state.pending.single;
    expect(n.viewerVote, StoryVote.STORY_VOTE_UNSPECIFIED);
    expect(n.helpfulCount, 2);
    expect(cubit.state.message, contains('7 days'));
    cubit.messageShown();
    expect(cubit.state.message, isNull);
  });

  test('any failure rolls the vote back and reloads from the server', () async {
    repo.voteError = StateError('socket closed'); // not an AppException
    final loadsBefore = repo.gets;
    await cubit.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
    await Future<void>.delayed(Duration.zero);
    final n = cubit.state.pending.single;
    expect(n.viewerVote, StoryVote.STORY_VOTE_UNSPECIFIED);
    expect(n.helpfulCount, 2);
    expect(cubit.state.message, isNotNull);
    expect(repo.gets, loadsBefore + 1, reason: 'reloaded');
  });

  test('changing a vote moves one count to the other', () {
    final n = storyNode('x', helpful: 4)
      ..viewerVote = StoryVote.STORY_VOTE_HELPFUL;
    final m = applyLocalVote(n, StoryVote.STORY_VOTE_NO_CONTEXT_NEEDED);
    expect(m.helpfulCount, 3);
    expect(m.noContextNeededCount, 1);
    expect(n.helpfulCount, 4, reason: 'the original is untouched');
  });

  test('the same vote twice sends once', () async {
    await cubit.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
    await cubit.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
    expect(repo.votes, hasLength(1));
  });

  test('a report marks the node and rolls back when refused', () async {
    await cubit.report('p1');
    expect(cubit.state.published.first.reportedByViewer, isTrue);
    repo.reportError = const ProfileRequiredException('Not yet.');
    await cubit.report('p2');
    expect(cubit.state.published.last.reportedByViewer, isFalse);
    expect(cubit.state.message, 'Not yet.');
  });

  test('an added node waits for ratings', () async {
    final r = await repo.addNode(
      postId: 'post1',
      storyId: 's1',
      phase: StoryPhase.STORY_PHASE_AFTER,
      summary: 'Officials confirmed it the next day.',
      sourceUrl: 'https://example.org/b',
    );
    cubit.added(r);
    expect(cubit.state.pending.first.nodeId, 'new');
    expect(cubit.state.pending, hasLength(2));
  });

  test('every call names the post the sheet was opened from', () async {
    await cubit.vote('n1', StoryVote.STORY_VOTE_HELPFUL);
    await cubit.report('p1');
    expect(repo.postIds, isNotEmpty);
    expect(repo.postIds.toSet(), {'post1'});
  });

  test('a story turned off for the account says so', () async {
    final off = _OffRepo(repo.detail);
    final c = FullStoryCubit(repository: off, postId: 'post1', storyId: 's1');
    await c.load();
    expect(c.state.status, FullStoryStatus.failed);
    expect(c.state.featureOff, isTrue);
    await c.close();
  });
}

class _OffRepo extends FakeStoriesRepository {
  AppException? error = const FeatureDisabledException("off");
  _OffRepo(StoryDetail d) : super(detail: d);

  @override
  Future<StoryDetail> getStory({
    required String postId,
    required String storyId,
  }) async {
    if (error != null) throw error!;
    return detail;
  }
}
