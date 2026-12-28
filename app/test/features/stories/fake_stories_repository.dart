import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/stories/data/stories_repository.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The Full Story button's tooltip. `find.byTooltip` skips one that is left out
/// of the semantics (the button's own label says it).
Finder findStoryTooltip(String message) =>
    find.byWidgetPredicate((w) => w is Tooltip && w.message == message);

pb.StorySummary storySummary({
  String id = 's1',
  StoryStatus status = StoryStatus.STORY_STATUS_DEVELOPING,
  StoryType type = StoryType.STORY_TYPE_EVENT,
  int published = 1,
  int pending = 0,
  String title = 'Bridge collapse clip',
}) => pb.StorySummary(
  storyId: id,
  title: title,
  status: status,
  storyType: type,
  publishedNodeCount: published,
  pendingNodeCount: pending,
);

pb.StoryNode storyNode(
  String id, {
  StoryPhase phase = StoryPhase.STORY_PHASE_BEFORE,
  StoryNodeStatus status = StoryNodeStatus.STORY_NODE_STATUS_PENDING,
  String summary = 'The clip is from 2019.',
  int helpful = 0,
  bool mine = false,
}) => pb.StoryNode(
  nodeId: id,
  phase: phase,
  status: status,
  summary: summary,
  sourceUrl: 'https://www.example.org/report',
  sourceDomain: 'example.org',
  helpfulCount: helpful,
  authoredByViewer: mine,
);

/// Answers from fields; [voteError] / [reportError] / [addError] make the
/// call fail, and [voteGate] holds a vote until it completes.
class FakeStoriesRepository implements StoriesRepository {
  FakeStoriesRepository({required this.detail});

  StoryDetail detail;
  Object? voteError;
  AppException? reportError;
  AppException? addError;
  Completer<void>? voteGate;

  /// Holds getStory until it completes (the sheet shows its loading state).
  Completer<void>? loadGate;

  /// Fails getStory while set (a lost connection).
  AppException? loadError;
  final votes = <(String, StoryVote)>[];
  final reports = <String>[];
  final adds = <Map<String, Object>>[];
  final reads = <(String, String)>[];

  /// What contributorStats answers per user id ('' is the viewer), else
  /// [statsError] or an empty answer.
  final stats = <String, pb.ContributorStats>{};
  AppException? statsError;

  /// The pages of myNodes, by token.
  final myPages = <String, pb.ListMyStoryNodesResponse>{};
  AppException? myNodesError;

  /// The post each call named (getStory, vote, report), in order.
  final postIds = <String>[];
  int gets = 0;

  @override
  Future<StoryDetail> getStory({
    required String postId,
    required String storyId,
  }) async {
    postIds.add(postId);
    gets++;
    await loadGate?.future;
    final err = loadError;
    if (err != null) throw err;
    return detail;
  }

  @override
  Future<pb.AddStoryNodeResponse> addNode({
    required String postId,
    String storyId = '',
    String title = '',
    StoryType type = StoryType.STORY_TYPE_EVENT,
    required StoryPhase phase,
    StoryReason reason = StoryReason.STORY_REASON_UNSPECIFIED,
    required String summary,
    String sourceUrl = '',
    bool showAuthor = false,
    String? idempotencyKey,
  }) async {
    adds.add({
      'idempotencyKey': ?idempotencyKey,
      'postId': postId,
      'storyId': storyId,
      'title': title,
      'type': type,
      'phase': phase,
      'summary': summary,
      'sourceUrl': sourceUrl,
      'reason': reason,
      'showAuthor': showAuthor,
    });
    final e = addError;
    if (e != null) throw e;
    return pb.AddStoryNodeResponse(
      story: detail.summary,
      node: storyNode('new', phase: phase, summary: summary, mine: true),
    );
  }

  @override
  Future<pb.VoteStoryNodeResponse> vote({
    required String postId,
    required String nodeId,
    required StoryVote vote,
  }) async {
    postIds.add(postId);
    votes.add((nodeId, vote));
    await voteGate?.future;
    final e = voteError;
    if (e != null) throw e;
    final node = [
      ...detail.pending,
      ...detail.published,
    ].firstWhere((n) => n.nodeId == nodeId).deepCopy();
    node.viewerVote = vote;
    if (vote == StoryVote.STORY_VOTE_HELPFUL) node.helpfulCount += 1;
    return pb.VoteStoryNodeResponse(node: node, story: detail.summary);
  }

  @override
  Future<void> report({required String postId, required String nodeId}) async {
    postIds.add(postId);
    reports.add(nodeId);
    final e = reportError;
    if (e != null) throw e;
  }

  @override
  Future<void> recordRead({
    required String postId,
    required String storyId,
  }) async => reads.add((postId, storyId));

  @override
  Future<pb.ContributorStats> contributorStats({String userId = ''}) async {
    final e = statsError;
    if (e != null) throw e;
    return stats[userId] ?? pb.ContributorStats();
  }

  @override
  Future<pb.ListMyStoryNodesResponse> myNodes({String pageToken = ''}) async {
    final e = myNodesError;
    if (e != null) throw e;
    return myPages[pageToken] ?? pb.ListMyStoryNodesResponse();
  }
}
