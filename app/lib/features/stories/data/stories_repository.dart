import 'dart:math';

import '../../../core/network/api_client.dart';
import '../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// A story as its sheet shows it.
class StoryDetail {
  const StoryDetail({
    required this.summary,
    required this.published,
    required this.pending,
  });

  final pb.StorySummary summary;
  final List<pb.StoryNode> published;
  final List<pb.StoryNode> pending;
}

/// Repository talking to `dzeroth.stories.v1.StoryService`, the only caller
/// of it. Every call names the post the story is reached through: the server
/// answers a story only through a post the viewer can see.
abstract class StoriesRepository {
  Future<StoryDetail> getStory({
    required String postId,
    required String storyId,
  });

  /// Adds one context node to [postId]'s story (creating the story when the
  /// post has none, named [title], or after [reason] when that is empty).
  /// [sourceUrl] is optional; [showAuthor] puts the viewer's name on the note
  /// once it is published. [idempotencyKey] is made once per
  /// form, so a retry after a lost answer never adds the note twice.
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
  });

  Future<pb.VoteStoryNodeResponse> vote({
    required String postId,
    required String nodeId,
    required StoryVote vote,
  });

  Future<void> report({required String postId, required String nodeId});

  /// Tells the server that the published notes were shown (`story_rewards`).
  /// Best effort: it never fails the reader.
  Future<void> recordRead({required String postId, required String storyId});

  /// The Full Story impact of [userId], or of the viewer when it is empty.
  Future<pb.ContributorStats> contributorStats({String userId = ''});

  /// The viewer's own notes, newest first.
  Future<pb.ListMyStoryNodesResponse> myNodes({String pageToken = ''});

  /// The notes in review the viewer can rate, newest first.
  Future<pb.ListNotesToRateResponse> notesToRate({String pageToken = ''});

  /// A fresh key for one add intent.
  static String newIdempotencyKey() => 'story_add_${_randomString(24)}';
}

final Random _keyRng = Random.secure();

String _randomString(int n) {
  const chars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  return List.generate(n, (_) => chars[_keyRng.nextInt(chars.length)]).join();
}

/// The per-install token the server hashes (per node) to count one vote per
/// device. Never sent anywhere else.
typedef DeviceTokenSource = Future<String> Function();

class ApiStoriesRepository implements StoriesRepository {
  ApiStoriesRepository(this._api, {DeviceTokenSource? deviceToken})
    : _deviceToken = deviceToken;

  final ApiClient _api;
  final DeviceTokenSource? _deviceToken;
  String? _processToken;

  String _idemKey(String prefix) => '${prefix}_${_randomString(24)}';

  /// The stored install token when one is wired; otherwise one random token
  /// for this run of the app. A failure to read it sends none (the vote still
  /// counts by account and network).
  Future<String> _token() async {
    final source = _deviceToken;
    if (source != null) {
      try {
        final t = await source();
        if (t.isNotEmpty && t.length <= 128) return t;
      } catch (_) {}
    }
    return _processToken ??= _randomString(32);
  }

  @override
  Future<StoryDetail> getStory({
    required String postId,
    required String storyId,
  }) => guardApiCall(() async {
    final r = await _api.stories.getStory(
      pb.GetStoryRequest(storyId: storyId, postId: postId),
    );
    return StoryDetail(
      summary: r.story.summary,
      published: r.published,
      pending: r.pending,
    );
  });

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
  }) => guardApiCall(
    () => _api.stories.addStoryNode(
      pb.AddStoryNodeRequest(
        postId: postId,
        storyId: storyId,
        title: title.trim(),
        storyType: type,
        phase: phase,
        summary: summary.trim(),
        sourceUrl: sourceUrl.trim(),
        reason: reason,
        showAuthor: showAuthor,
        idempotencyKey: idempotencyKey ?? _idemKey('story_add'),
      ),
    ),
  );

  @override
  Future<pb.VoteStoryNodeResponse> vote({
    required String postId,
    required String nodeId,
    required StoryVote vote,
  }) => guardApiCall(() async {
    return _api.stories.voteStoryNode(
      pb.VoteStoryNodeRequest(
        postId: postId,
        nodeId: nodeId,
        vote: vote,
        idempotencyKey: _idemKey('story_vote'),
        deviceToken: await _token(),
      ),
    );
  });

  @override
  Future<void> report({required String postId, required String nodeId}) =>
      guardApiCall(() async {
        await _api.stories.reportStoryNode(
          pb.ReportStoryNodeRequest(
            postId: postId,
            nodeId: nodeId,
            idempotencyKey: _idemKey('story_report'),
            deviceToken: await _token(),
          ),
        );
      });

  @override
  Future<void> recordRead({
    required String postId,
    required String storyId,
  }) async {
    try {
      await _api.stories.recordStoryRead(
        pb.RecordStoryReadRequest(storyId: storyId, postId: postId),
      );
    } catch (_) {}
  }

  @override
  Future<pb.ContributorStats> contributorStats({String userId = ''}) =>
      guardApiCall(() async {
        final r = await _api.stories.getContributorStats(
          pb.GetContributorStatsRequest(userId: userId),
        );
        return r.stats;
      });

  @override
  Future<pb.ListMyStoryNodesResponse> myNodes({String pageToken = ''}) =>
      guardApiCall(
        () => _api.stories.listMyStoryNodes(
          pb.ListMyStoryNodesRequest(pageToken: pageToken),
        ),
      );

  @override
  Future<pb.ListNotesToRateResponse> notesToRate({String pageToken = ''}) =>
      guardApiCall(
        () => _api.stories.listNotesToRate(
          pb.ListNotesToRateRequest(pageToken: pageToken),
        ),
      );
}
