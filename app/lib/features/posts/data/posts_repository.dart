import 'dart:async';

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/rate_limit_hold.dart';
import '../../../core/storage/after_server.dart';
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ContentLabel, ReplyPolicy;
import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart' show StoryReason;
import '../../timeline/data/timeline_store.dart';
import '../../timeline/domain/feed_key.dart';
import '../../communities/domain/communities_feature_flag.dart'
    show kFeatureCommunities;
import '../../beacons/domain/beacons_feature_flag.dart'
    show kFeaturePostBeaconEmbed;
import '../../stories/domain/stories_feature_flag.dart' show kFeatureFullStory;
import '../domain/composer_attachment_rules.dart' show kFeaturePolls;
import '../domain/composer_draft.dart' show DraftPoll;
import '../domain/content_label.dart'
    show kFeatureContentLabels, kFeatureTransparentReplies;
import '../domain/posts_feature_flag.dart';
import '../domain/reply_audience.dart';

/// Talks to `PostService` (create, delete, get one post) and keeps the
/// cached feeds ([TimelineStore]) consistent with what it learns.
///
/// - Every call goes through [PostsFeatureGate.run]: with the posts flag off
///   no RPC is sent, and a CreatePost that needs a sub-feature known to be
///   off (`replies`, `quotes`, `media`) is not sent either.
/// - A post that is NOT_FOUND on open, or that the caller deletes, is removed
///   from every cached feed.
/// - A created post is put at the top of the caller's already-loaded feeds
///   (home and the author's own Posts/Replies tabs) so it shows at once.
class PostsRepository {
  PostsRepository({
    required ApiClient apiClient,
    required TimelineStore store,
    required PostsFeatureGate gate,
    RateLimitHold? rateLimitHold,
  }) : _apiClient = apiClient,
       _store = store,
       _gate = gate,
       _hold = rateLimitHold ?? RateLimitHold();

  final ApiClient _apiClient;
  final TimelineStore _store;
  final PostsFeatureGate _gate;

  /// This repository's RATE_LIMITED hold: reads send nothing while it runs.
  final RateLimitHold _hold;

  final StreamController<String> _removed = StreamController.broadcast();
  final StreamController<String> _replied = StreamController.broadcast();
  final StreamController<String> _deletedReplyParents =
      StreamController.broadcast();

  /// Ids of posts that left every cached feed (deleted by the caller, or
  /// NOT_FOUND on open). A screen that is still mounted under another one
  /// (Home under a profile or a post) hides them at once, with no refetch.
  Stream<String> get removedPosts => _removed.stream;

  /// Parent post ids that received a newly published reply in this session so
  /// every mounted card increments its reply count without a feed refresh.
  ///
  /// Nullable so unstubbed test mocks return `null` without boilerplate.
  Stream<String>? get repliedPostIds => _replied.stream;

  /// Parent post ids whose reply was deleted in this session so every mounted
  /// card decrements its reply count without waiting for a feed refresh.
  ///
  /// Nullable so unstubbed test mocks return `null` without boilerplate.
  Stream<String>? get deletedReplyParentIds => _deletedReplyParents.stream;

  /// Whether the posts sub-feature [name] (`replies`, `quotes`, `media`) is
  /// usable right now (the coarse flag is on and no FEATURE_DISABLED answer
  /// has hidden it). Lets the composer skip uploads a CreatePost would
  /// refuse.
  bool subFeatureEnabled(String name) => _gate.subFeatureEnabled(name);

  /// Lightweight cache-first batch fetch of live counters for up to 30 posts.
  /// Returns an empty list when [postIds] is empty or while rate-limited.
  Future<List<pb.PostCounters>> getPostCounters(List<String> postIds) async {
    if (postIds.isEmpty) return const [];
    if (_hold.check() != null) return const [];
    final unique = postIds
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(30)
        .toList();
    if (unique.isEmpty) return const [];
    final response = await _gate.run(
      () => _apiClient.posts.getPostCounters(
        pb.GetPostCountersRequest(postIds: unique),
      ),
    );
    return response.counters;
  }

  /// Creates a post. [idempotencyKey] must be reused when retrying the same
  /// post (the server replays the stored result). [replyPolicy] stays
  /// UNSPECIFIED (everyone) unless the user chose a narrower audience for a
  /// root post or quote; never set it on a reply. [poll] (root
  /// post only) is sent as given: the caller passes the normalised
  /// choices; the server answers VALIDATION `field=poll` or FEATURE_DISABLED
  /// `feature=polls` (the gate then hides polls for the session).
  Future<pb.PostView> createPost({
    required String idempotencyKey,
    required String text,
    String replyToPostId = '',
    String quoteOfPostId = '',
    List<String> mediaIds = const [],
    List<String> mediaAltTexts = const [],
    ReplyPolicy replyPolicy = ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
    ContentLabel contentLabel = ContentLabel.CONTENT_LABEL_UNSPECIFIED,
    DraftPoll? poll,
    String communityId = '',
    String beaconId = '',
    StoryReason fullStoryReason = StoryReason.STORY_REASON_UNSPECIFIED,
  }) async {
    final session = _store.session;
    final response = await _gate.run(
      () => _apiClient.posts.createPost(
        pb.CreatePostRequest(
          idempotencyKey: idempotencyKey,
          text: text,
          replyToPostId: replyToPostId,
          quoteOfPostId: quoteOfPostId,
          mediaIds: mediaIds,
          mediaAltTexts: mediaAltTexts,
          replyPolicy: replyPolicy,
          contentLabel: contentLabel,
          poll: poll == null
              ? null
              : pb.PollDraft(
                  choices: poll.choices,
                  durationMinutes: poll.durationMinutes,
                ),
          // Set only for a post into a community (root or quote; never with
          // a reply policy): the field stays unset otherwise.
          communityId: communityId.isEmpty ? null : communityId,
          // Set only for a post that shares one of the caller's plans
          // (`post_beacon_embed`): never with a reply, quote or poll.
          beaconId: beaconId.isEmpty ? null : beaconId,
          // Set only for a quote that is the full story of what it quotes.
          fullStoryReason:
              fullStoryReason == StoryReason.STORY_REASON_UNSPECIFIED
              ? null
              : fullStoryReason,
        ),
      ),
      requires: [
        if (replyToPostId.isNotEmpty) kPostsSubFeatureReplies,
        if (quoteOfPostId.isNotEmpty) kPostsSubFeatureQuotes,
        if (mediaIds.isNotEmpty) kPostsSubFeatureMedia,
        if (poll != null) kFeaturePolls,
        if (communityId.isNotEmpty) kFeatureCommunities,
        if (beaconId.isNotEmpty) kFeaturePostBeaconEmbed,
        if (fullStoryReason != StoryReason.STORY_REASON_UNSPECIFIED)
          kFeatureFullStory,
        // Only a chosen audience needs the flag; UNSPECIFIED never does.
        if (replyPolicy != ReplyPolicy.REPLY_POLICY_UNSPECIFIED)
          kFeatureReplyAudience,
        if (contentLabel != ContentLabel.CONTENT_LABEL_UNSPECIFIED)
          kFeatureContentLabels,
      ],
    );
    final view = response.post;
    // Replies never appear in Home or the Posts tab; skip until a replies
    // slice decides how to show them.
    if (view.post.replyToPostId.isNotEmpty) {
      if (!_replied.isClosed) _replied.add(view.post.replyToPostId);
      return view;
    }
    await _insertOwn(view, session);
    return view;
  }

  /// A new root post of the caller on top of the loaded feeds it belongs to.
  Future<void> _insertOwn(pb.PostView view, int session) {
    final authorId = view.post.author.userId;
    return storeAfterServer(
      () => _store.insertOwnPost(
        view,
        session: session,
        feeds: [
          const FeedKey.home(),
          if (authorId.isNotEmpty) ...[
            FeedKey.user(authorId),
            FeedKey.user(authorId, includeReplies: true),
          ],
          // A post into a community also tops that community's loaded feed,
          // so going back to its page shows it with no refetch.
          if (view.post.hasCommunity() && view.post.community.id.isNotEmpty)
            FeedKey.community(view.post.community.id),
        ],
      ),
    );
  }

  /// Schedules a new root post (`SchedulePost`). [idempotencyKey]
  /// must be reused for every retry of the same request (the server answers a
  /// lost response with the stored item) and replaced when the text, media,
  /// audience or [publishAt] changed. [publishAt] goes out as UTC; the server
  /// truncates it to the minute and the returned item carries the time it
  /// stored, which is the one to show. Nothing is inserted into any feed: the
  /// post exists only once the server publishes it.
  ///
  /// Never sends reply, quote or poll fields (the request has none). Like
  /// [createPost] it is not sent while a sub-feature it needs is known to be
  /// off (`scheduled_posts`, `media`, `reply_audience`).
  Future<pb.ScheduledPost> schedulePost({
    required String idempotencyKey,
    required String text,
    required DateTime publishAt,
    List<String> mediaIds = const [],
    List<String> mediaAltTexts = const [],
    ReplyPolicy replyPolicy = ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
    ContentLabel contentLabel = ContentLabel.CONTENT_LABEL_UNSPECIFIED,
  }) async {
    final response = await _gate.run(
      () => _apiClient.posts.schedulePost(
        pb.SchedulePostRequest(
          idempotencyKey: idempotencyKey,
          text: text,
          mediaIds: mediaIds,
          mediaAltTexts: mediaAltTexts,
          replyPolicy: replyPolicy,
          contentLabel: contentLabel,
          publishAt: Timestamp.fromDateTime(publishAt.toUtc()),
        ),
      ),
      requires: [
        kFeatureScheduledPosts,
        if (mediaIds.isNotEmpty) kPostsSubFeatureMedia,
        if (replyPolicy != ReplyPolicy.REPLY_POLICY_UNSPECIFIED)
          kFeatureReplyAudience,
        if (contentLabel != ContentLabel.CONTENT_LABEL_UNSPECIFIED)
          kFeatureContentLabels,
      ],
    );
    return response.scheduledPost;
  }

  /// Explicitly hides or unhides a reply in a conversation authored by the
  /// caller (`FEATURE_TRANSPARENT_REPLIES`).
  Future<bool> setReplyHidden({
    required String idempotencyKey,
    required String replyPostId,
    required bool hidden,
  }) async {
    final response = await _gate.run(
      () => _apiClient.posts.setReplyHidden(
        pb.SetReplyHiddenRequest(
          idempotencyKey: idempotencyKey,
          replyPostId: replyPostId,
          hidden: hidden,
        ),
      ),
      requires: const [kFeatureTransparentReplies],
    );
    return response.hiddenByAuthor;
  }

  /// One page of the caller's PENDING and FAILED scheduled posts, oldest
  /// publish time first (`ListScheduledPosts`: 1 + page Firestore reads).
  /// Pass the previous page's `next_page_token` for the next one. Needs only
  /// the posts flag: a caller outside the scheduling rollout can still list
  /// what they scheduled.
  Future<pb.ListScheduledPostsResponse> listScheduledPosts({
    String pageToken = '',
    int pageSize = 20,
  }) {
    return _guardedRead(
      () => _gate.run(
        () => _apiClient.posts.listScheduledPosts(
          pb.ListScheduledPostsRequest(
            pageSize: pageSize,
            pageToken: pageToken,
          ),
        ),
      ),
    );
  }

  /// Cancels a PENDING scheduled post, or dismisses a FAILED one
  /// (`CancelScheduledPost`). Returns the item's current state: PUBLISHED
  /// means it was too late to cancel (not an error). The server only
  /// format-validates [idempotencyKey]; pass a fresh one per tap. NOT_FOUND
  /// ([NotFoundException]) means the item is gone already (cleaned up after
  /// 7 days).
  Future<pb.ScheduledPost> cancelScheduledPost({
    required String scheduledId,
    required String idempotencyKey,
  }) async {
    final response = await _gate.run(
      () => _apiClient.posts.cancelScheduledPost(
        pb.CancelScheduledPostRequest(
          idempotencyKey: idempotencyKey,
          scheduledId: scheduledId,
        ),
      ),
    );
    return response.scheduledPost;
  }

  /// Publishes a PENDING scheduled post now (`PublishScheduledPostNow`).
  /// Returns the item's state: PUBLISHED (with its post id) on success, and
  /// PUBLISHED or CANCELLED as it already was when the sweep or another
  /// device got there first. Idempotent by state; pass a fresh key per tap.
  Future<pb.ScheduledPost> publishScheduledPostNow({
    required String scheduledId,
    required String idempotencyKey,
  }) async {
    final session = _store.session;
    final response = await _gate.run(
      () => _apiClient.posts.publishScheduledPostNow(
        pb.PublishScheduledPostNowRequest(
          idempotencyKey: idempotencyKey,
          scheduledId: scheduledId,
        ),
      ),
    );
    final item = response.scheduledPost;
    if (item.postId.isNotEmpty) unawaited(_showPublished(item.postId, session));
    return item;
  }

  /// The answer names the post only: it is read once for the loaded feeds.
  /// Without it the next refresh brings the post.
  Future<void> _showPublished(String postId, int session) async {
    try {
      final response = await _gate.run(
        () => _apiClient.posts.getPost(pb.GetPostRequest(postId: postId)),
      );
      await _insertOwn(response.post, session);
    } on Object {
      // See above.
    }
  }

  /// Edits a PENDING scheduled post (`UpdateScheduledPost`): only the fields
  /// given change ([text] by the CreatePost rules, [publishAt] as UTC,
  /// truncated to the minute by the server). Returns the item after the
  /// edit.
  Future<pb.ScheduledPost> updateScheduledPost({
    required String scheduledId,
    required String idempotencyKey,
    String? text,
    DateTime? publishAt,
  }) async {
    final response = await _gate.run(
      () => _apiClient.posts.updateScheduledPost(
        pb.UpdateScheduledPostRequest(
          idempotencyKey: idempotencyKey,
          scheduledId: scheduledId,
          text: text,
          publishAt: publishAt == null
              ? null
              : Timestamp.fromDateTime(publishAt.toUtc()),
        ),
      ),
    );
    return response.scheduledPost;
  }

  /// Sign-out or a switch of account: the next account must not inherit the
  /// previous one's hold.
  void clearSession() => _hold.clear();

  /// Runs a read RPC unless a RATE_LIMITED answer is still held (the held
  /// exception is thrown without sending), and records a new one.
  Future<T> _guardedRead<T>(Future<T> Function() send) async {
    final held = _hold.check();
    if (held != null) throw held;
    try {
      return await send();
    } on RateLimitedException catch (error) {
      _hold.record(error);
      rethrow;
    }
  }

  /// One post. NOT_FOUND (missing, deleted, or hidden by a block) prunes it
  /// from every cached feed and is rethrown as [NotFoundException].
  Future<pb.PostView> getPost(String postId) async {
    final session = _store.session;
    try {
      final response = await _guardedRead(
        () => _gate.run(
          () => _apiClient.posts.getPost(pb.GetPostRequest(postId: postId)),
        ),
      );
      try {
        await _store.patchMedia(
          postId: postId,
          media: response.post.post.media,
          session: session,
        );
      } on Object {
        // The cache is a convenience: the post was still read.
      }
      return response.post;
    } on NotFoundException {
      await storeAfterServer(() => _store.removePost(postId));
      _removed.add(postId);
      rethrow;
    }
  }

  /// One conversation page (`GetThread`, FEATURE_REPLIES): the focal post,
  /// its parent/root context (or tombstone flags) and a page of replies.
  /// Pass the previous response's `next_page_token` for the next page.
  ///
  /// With the `replies` sub-feature off no RPC is sent
  /// ([FeatureDisabledException], `feature: replies`). NOT_FOUND is the focal
  /// post itself being missing or hidden: pruned from every feed, rethrown.
  Future<pb.GetThreadResponse> getThread(
    String postId, {
    String pageToken = '',
    int pageSize = 0,
    pb.ReplySort sort = pb.ReplySort.REPLY_SORT_UNSPECIFIED,
  }) async {
    try {
      return await _guardedRead(
        () => _gate.run(
          () => _apiClient.posts.getThread(
            pb.GetThreadRequest(
              postId: postId,
              pageToken: pageToken,
              pageSize: pageSize,
              sort: sort,
            ),
          ),
          requires: const [kPostsSubFeatureReplies],
        ),
      );
    } on NotFoundException {
      await storeAfterServer(() => _store.removePost(postId));
      _removed.add(postId);
      rethrow;
    }
  }

  /// Paginated nested sub-replies under a single top-level external reply
  /// (`ListSubReplies`, FEATURE_REPLIES), ordered chronologically.
  Future<pb.ListSubRepliesResponse> listSubReplies({
    required String conversationId,
    required String topReplyId,
    String pageToken = '',
    int pageSize = 0,
  }) async {
    return _guardedRead(
      () => _gate.run(
        () => _apiClient.posts.listSubReplies(
          pb.ListSubRepliesRequest(
            conversationId: conversationId,
            topReplyId: topReplyId,
            pageToken: pageToken,
            pageSize: pageSize,
          ),
        ),
        requires: const [kPostsSubFeatureReplies],
      ),
    );
  }

  /// Deletes the caller's post. The server answers success for an unknown
  /// or foreign id too, so success always means "it is gone":
  /// the post leaves every cached feed.
  Future<void> deletePost({
    required String postId,
    required String idempotencyKey,
  }) async {
    await _gate.run(
      () => _apiClient.posts.deletePost(
        pb.DeletePostRequest(idempotencyKey: idempotencyKey, postId: postId),
      ),
    );
    await forgetPostLocally(postId);
  }

  /// Notifies open cards that a reply to [parentPostId] was deleted so their
  /// reply count decrements immediately without waiting for a feed refresh.
  void notifyReplyDeleted(String parentPostId) {
    if (parentPostId.isNotEmpty && !_deletedReplyParents.isClosed) {
      _deletedReplyParents.add(parentPostId);
    }
  }

  /// Drops [postId] from every cached feed and tells the open feeds, with no
  /// RPC. Used when the post is already gone on the server (delete confirmed,
  /// or the caller's REPOST was undone:).
  Future<void> forgetPostLocally(String postId) async {
    await storeAfterServer(() => _store.removePost(postId));
    _removed.add(postId);
  }
}
