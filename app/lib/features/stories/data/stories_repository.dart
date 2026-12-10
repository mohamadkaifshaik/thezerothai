import 'dart:math';

import '../../../core/network/api_client.dart';
import '../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// A story as the timeline sheet shows it.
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
/// of it.
abstract class StoriesRepository {
  Future<StoryDetail> getStory(String storyId);

  /// Adds one context node to [postId]'s story (creating the story, named
  /// [title], when the post has none).
  Future<pb.AddStoryNodeResponse> addNode({
    required String postId,
    String storyId = '',
    String title = '',
    StoryType type = StoryType.STORY_TYPE_EVENT,
    required StoryPhase phase,
    required String summary,
    required String sourceUrl,
  });

  Future<pb.VoteStoryNodeResponse> vote(String nodeId, StoryVote vote);

  Future<void> report(String nodeId);
}

/// The per-install token the server hashes (per node) to count one vote per
/// device. Never sent anywhere else.
typedef DeviceTokenSource = Future<String> Function();

class ApiStoriesRepository implements StoriesRepository {
  ApiStoriesRepository(this._api, {DeviceTokenSource? deviceToken})
    : _deviceToken = deviceToken;

  final ApiClient _api;
  final DeviceTokenSource? _deviceToken;
  final Random _rng = Random.secure();
  String? _processToken;

  String _random(int n) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(n, (_) => chars[_rng.nextInt(chars.length)]).join();
  }

  String _idemKey(String prefix) => '${prefix}_${_random(24)}';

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
    return _processToken ??= _random(32);
  }

  @override
  Future<StoryDetail> getStory(String storyId) => guardApiCall(() async {
    final r = await _api.stories.getStory(pb.GetStoryRequest(storyId: storyId));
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
    required String summary,
    required String sourceUrl,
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
        idempotencyKey: _idemKey('story_add'),
      ),
    ),
  );

  @override
  Future<pb.VoteStoryNodeResponse> vote(String nodeId, StoryVote vote) =>
      guardApiCall(() async {
        return _api.stories.voteStoryNode(
          pb.VoteStoryNodeRequest(
            nodeId: nodeId,
            vote: vote,
            idempotencyKey: _idemKey('story_vote'),
            deviceToken: await _token(),
          ),
        );
      });

  @override
  Future<void> report(String nodeId) => guardApiCall(() async {
    await _api.stories.reportStoryNode(
      pb.ReportStoryNodeRequest(
        nodeId: nodeId,
        idempotencyKey: _idemKey('story_report'),
        deviceToken: await _token(),
      ),
    );
  });
}
